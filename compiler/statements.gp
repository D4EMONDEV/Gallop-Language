// Les instructions : blocs, déclarations, affectations, boucles, match. Sait aussi où l'exécution s'arrête.
import ast;
import calls;
import changes;
import checker;
import conversions;
import externs;
import flow;
import generics;
import json_types;
import rows;
import source;
import type;
import typed;

private class Loop {
    var hasBreak: bool = false;
}

// Un cas dont le bloc donne la valeur, avec « give ».
private class Giving {
    let values: Value[];            // celles du match
    let start: int;                 // les variables déclarées avant lui
    let isBlock: bool;              // après « ?? », et non dans un match
    var after: Snapshot? = null;    // ce que l'on sait là où il donne sa valeur
    var isCrossing: bool = false;   // un « finally » s'exécute entre un « give » et la fin du cas
}

// Ce que traitent les cas déjà lus d'un match.
private class Covered {
    let isTest: bool;               // pour « is », qui n'examine qu'un cas
    let ranges: Interval[] = [];    // les nombres et les caractères, sous forme de suites
    let cases: bool[];              // une case par cas d'enum, ou deux pour false et true
    let types: Type[] = [];         // pour une interface, ou une classe dont d'autres héritent
    var isNull: bool = false;
    let values: Value[] = [];
}

private struct Interval {
    first: int;
    last: int;  // compris
}

// Vérifie le corps d'une méthode ou d'une fonction x => { ... }.
class Statements {
    let checker: Checker;
    let flow: Flow;
    let types: Types;
    var loop: Loop? = null;     // la boucle qui entoure l'instruction, dans ce corps
    var isLast: bool = false;   // on est dans un « finally »
    var isTesting: bool = false; // on est dans la condition d'une boucle, ou dans son pas
    private var giving: Giving? = null;     // le cas où l'on est, dans ce corps ; null dans un « finally », où « give » est interdit
    private var midst: Giving? = null;      // de même, mais aussi dans un « finally » : ce qui y change était peut-être déjà lu
    private var protecting: int = 0;        // le nombre de « finally » qui restent à exécuter dans ce cas

    constructor(checker: Checker) {
        flow = checker.flow;
        types = checker.types;
        this.checker = checker;
    }

    method error(span: Span, message: string) { checker.error(span, message); }
    method note(span: Span, message: string) { checker.program.here.module.source.note(span, message); }

    method(TypedBlock) check(block: Block) { return check(block, flow.scope.length); }

    // `start` : début de la portée où deux variables ne peuvent pas porter le même nom.
    method(TypedBlock) check(block: Block, start: int) {
        let result = TypedBlock { close: block.close };
        let outside = flow.scope.length;
        var isWarned = false;
        for (let s in block.statements) {
            if (result.ends && !isWarned) {
                checker.program.here.module.source.warning(s.span, "Ce code ne sera jamais exécuté.");
                isWarned = true;
            }
            let statement = check(s, start);
            if (statement.ends) { result.ends = true; }
            result.statements.push(statement);
        }
        flow.close(outside);
        return result;
    }

    method(TypedStmt) check(s: Stmt) { return check(s, flow.scope.length); }

    // t.addDays(3); ou nom.alignLeft(10); tout seul est toujours un oubli : ni une date ni un texte ne changent.
    method checkUnused(v: Value) {
        match (v.kind) {
            Call(receiver, target, _) => {
                if (receiver != null && isRange(receiver.type)) { error(v.span, "Cette ligne ne fait rien : une suite ne change pas."); }
                if (receiver == null || !isDate(receiver.type)) { return; }
                let name = target.decl.name.text;
                error(v.span, if (isDate(target.result)) "« ${name} » ne change pas la date, elle en donne une nouvelle.\nSolution : "
                    + "écris « t = t.${name}(...) »." else "Cette ligne ne fait rien : « ${name} » donne une valeur, et personne ne s'en sert.");
            }
            Builtin(receiver, name, _) => {
                if (isError(v.type)) { return; }        // déjà signalé
                if (isBitMethod(name)) { error(v.span, "« ${name} » ne change pas le nombre, elle en donne un autre.\nSolution : garde le résultat, « let x = n.${name}() »."); }
                match (name) {
                    "toBytes", "toText", "intAt", "littleIntAt", "doubleAt", "littleDoubleAt", "last", "flatten", "slice", "copy", "join", "split", "keys", "values", "get",
                    "sum", "contains", "indexOf", "lastIndexOf", "startsWith", "endsWith", "toInt", "toDouble", "toDate" =>
                        error(v.span, "« ${name} » donne une valeur, et ne change rien.\nSolution : garde le résultat, « let x = ... ».");
                    "sqrt", "exp", "log", "log10", "sin", "cos", "tan", "asin", "acos", "atan", "atan2", "abs", "round", "floor", "ceil", "pow", "min", "max", "wrap" =>
                        error(v.span, if (receiver != null) "« ${name} » donne une valeur, et ne change rien.\nSolution : garde le résultat, « let x = ... »."
                            else "« ${name} » ne change pas le nombre qu'on lui donne, elle en calcule un autre.\nSolution : garde le résultat, « x = ${name}(...) ».");
                    // Ce qu'on leur donne agit peut-être.
                    "map", "filter" => checker.program.here.module.source.warning(v.span, "« ${name} » ne change pas ${if (receiver!.type.shape is String) "le texte, elle en" else "le tableau, elle en"} "
                        + "donne un nouveau, et personne ne le garde.\nSolution : écris « let x = ... » ; pour faire quelque chose avec chacun, écris plutôt « for (let x in t) { ... } ».");
                    "any", "all", "find" => checker.program.here.module.source.warning(v.span, "« ${name} » donne une réponse, et personne ne la lit.\nSolution : garde-la, « let x = ... », "
                        + "ou écris « for (let x in t) { ... } » pour faire quelque chose avec chacun.");
                    else => {}
                }
                let isCut = name is "trim" or "substring";
                if (!isAligning(name) && !isReplacing(name) && !isCasing(name) && !isCut) { return; }
                let example = if (isReplacing(name) || name == "substring") "texte = texte.${name}(...)"
                    else if (isCasing(name) || isCut) "texte = texte.${name}()" else "println(nom.${name}(...))";
                error(v.span, "« ${name} » ne change pas le texte, elle en donne un nouveau.\nSolution : écris par exemple « "
                    + example + " ».");
            }
            else => {}
        }
    }

    method(TypedStmt) check(s: Stmt, start: int) {
        let span = s.span;
        match (s.kind) {
            Let(name, binding, type, value) => return done(span, checkLet(name, binding, type, value, start));
            Assign(target, op, value) => return done(span, checkAssign(span, target, op, value));
            Evaluate(value) => {
                if (value.kind is Call(receiver, name, args) && receiver == null && name.text == "super") {
                    return done(span, checkSuper(s, name, args));
                }
                let report = checker.program.here.module.source.report;
                let before = report.found;
                let v = checker.check(value);
                checker.checkGuessed(v);
                if ((!isCall(v) || v.kind is Builtin(_, name, _) && name == NEW_RANGE) && v.type != types.error && !(v.kind is OrLeave)) {
                    let hint = if (joinedParts(v) != null) "\nSolution : pour ajouter à la fin d'un tableau, écris « a.pushAll(b) »." else checker.callHint(v);
                    let isForgotten = hint == "" && giving != null;
                    error(v.span, "Cette ligne ne fait rien.${if (isForgotten) "\nSolution : pour que le cas donne cette valeur, écris « give ...; »." else hint}");
                }
                if (report.found == before) { checkUnused(v); }
                flow.assumeStayed(v);
                var ends = false;
                if (v.kind is Builtin(receiver, name, args)) {
                    ends = receiver == null && name == "exit"; // rien ne s'exécute après
                    // La suite du test ne se lance que si la condition est vraie.
                    if (name == "check" && args.length == 1) { flow.assume(args[0], true); }
                }
                return TypedStmt { span: span, kind: TypedStmtKind.Evaluate(v), ends: ends };
            }
            Nested(block) => {
                let body = check(block);
                return TypedStmt { span: span, kind: TypedStmtKind.Nested(body), ends: body.ends };
            }
            If(condition, body, otherwise) => return checkIf(span, condition, body, otherwise);
            While(condition, body) => return checkLoop(s, null, condition, null, body);
            For(first, condition, step, body) => return checkLoop(s, first, condition, step, body);
            ForEach(name, second, values, body) => return checkForEach(span, name, second, values, body);
            ForRange(name, range, body) => return checkForRange(span, name, range, body);
            Match(choice) => {
                let typed = checkMatch(choice);
                return TypedStmt { span: span, kind: TypedStmtKind.Match(typed), ends: typed.ends };
            }
            Return(value) => {
                if (checker.body == null) {
                    error(span, if (checker.isShort || flow.lambda != null) "« return » ne s'écrit que dans une fonction à accolades.\nSolution : écris « x => { ... } »."
                        else "« return » ne s'écrit que dans une méthode.");
                    return TypedStmt { span: span, kind: TypedStmtKind.Invalid, ends: true };
                }
                if (isLast) { error(span, "« return » est interdit dans « finally ».\nPourquoi : il ferait oublier l'erreur en cours."); }
                return TypedStmt { span: span, kind: TypedStmtKind.Return(checkReturn(span, value)), ends: true };
            }
            Give(value) => {
                let v = checker.checkValue(value);
                let g = giving ?? return wrongGive(span, v);
                g.values.push(v);
                if (let after = g.after) { flow.merge(after); }
                g.after = flow.save();
                if (protecting > 0) { g.isCrossing = true; }
                return TypedStmt { span: span, kind: TypedStmtKind.Give(v), ends: true };
            }
            Break => {
                let current = loop;
                if (current != null && !isTesting) { current.hasBreak = true; } else { reportJump(span, "break"); }
                return TypedStmt { span: span, kind: TypedStmtKind.Break, ends: true };
            }
            Continue => {
                if (loop == null || isTesting) { reportJump(span, "continue"); }
                return TypedStmt { span: span, kind: TypedStmtKind.Continue, ends: true };
            }
            Throw(value) => return TypedStmt { span: span, kind: TypedStmtKind.Throw(checkThrown(value)), ends: true };
            Try(body, handlers, last) => return checkTry(span, body, handlers, last);
        }
    }

    // super(valeurs);   dans un constructeur
    method(TypedStmtKind) checkSuper(s: Stmt, name: Name, list: Expr[]) {
        let args = checker.checkAll(list);
        let owner = checker.program.home;
        let current = checker.current;
        let parent = owner?.parent;
        if (current == null || owner == null || !current.decl.isConstructor || flow.lambda != null) {
            error(name.span, "« super(...) » ne s'écrit que dans un constructeur.\nPourquoi : il appelle celui de la classe parente."
                + (if (parent != null) "\nSolution : pour appeler sa version d'une méthode, écris « super.nom(...) »." else ""));
        } else if (parent == null) {
            if (owner.decl.parent == null) { error(name.span, "« ${owner.name()} » n'hérite d'aucune classe : « super » ne désigne rien."); }
        } else if (!owner.needsSuper()) {
            error(name.span, "« ${parent.name()} » n'a pas de constructeur.\nSolution : donne directement leur valeur à ses champs.");
        } else if (!current.decl.body!.statements.contains(s)) {
            error(name.span, "« super(...) » s'exécute toujours, et une seule fois.\nSolution : écris-le directement dans le constructeur, en "
                + "dehors de tout autre bloc.");
            flow.callSuper();
        } else if (!flow.needsSuper) {
            error(name.span, "Le constructeur de « ${parent.name()} » est déjà appelé plus haut.");
        } else {
            let own = Name { text: parent.name(), span: name.span };
            let list = checker.visible(parent, parent.constructors, own);
            let v = Calls { checker: checker }.resolve(s.span, own, null, list, args, null);
            flow.callSuper();
            if (v.kind is Call(_, target, given)) { return TypedStmtKind.Super(target, given); }
        }
        return TypedStmtKind.Evaluate(checker.invalid(s.span, args));
    }

    method(TypedStmt) done(span: Span, kind: TypedStmtKind) {
        return TypedStmt { span: span, kind: kind, ends: false };
    }

    // --- Déclarations ---

    method(TypedStmtKind) checkLet(name: Name, binding: Binding, written: TypeRef?, source: Expr?, start: int) {
        let isWeak = binding is WeakLet or WeakVar;
        var type = if (written != null) checker.program.resolve(written, false) else null;
        var value: Value? = null;
        var isNonnull = false;
        let outer = checker.letName;
        checker.letName = name.text;
        if (source != null) {
            let v = checker.checkValue(source);
            value = v;
            isNonnull = !mayBeNull(v);
            if (type != null) { checker.coerceOrError(v, type, "la variable « ${name.text} »"); }
            else { type = guessType(name, v, isWeak); }
        } else {
            error(name.span, "« ${name.text} » n'a pas de valeur de départ.\nSolution : ajoute « = ... ».");
        }
        checker.letName = outer;
        let known = type ?? types.error;
        checker.program.checkWeak(name.span, binding, known);
        if (value != null) { flow.assumeStayed(value); }
        let variable = flow.add(name, known, start);
        variable.isVar = binding is Var or WeakVar;
        variable.isWeak = isWeak;
        if (!isWeak) { variable.use = checker.uses.at(checker.program, name, known, variable.isVar, !checker.isUnknown); }
        variable.isNonnull = isNonnull && isNullable(known) && !isWeak;
        return TypedStmtKind.Let(variable, value);
    }

    // Le type d'une variable déclarée sans type : celui de sa valeur.
    method(Type) guessType(name: Name, v: Value, isWeak: bool) {
        if (!checker.checkGuessed(v)) { return types.error; }
        let shared = if (v.type == types.untypedType) checker.sharedType(v) else null;
        if (shared != null) {
            error(v.span, "${checker.mixedText(v)}\nSolution : écris-le, « ${name.text}: ${typeName(shared)} = ... ».");
            return types.error;
        }
        let shown = if (v.type == types.untypedType) untypedValue(v) else v;
        let type = shown.type;
        if (type == types.nullType) {
            error(name.span, "Avec null seul, je n'arrive pas à deviner le type de « ${name.text} ».\nSolution : écris-le, "
                + "« ${name.text}: Type? = null ».");
            return types.error;
        }
        if (type == types.lambdaType) {
            error(shown.span, checker.whyPending(shown));
            return types.error;
        }
        if (type == types.untypedType) {
            error(name.span, "Je n'arrive pas à deviner le type des éléments de « ${name.text} ».\nSolution : écris-le, "
                + "« ${name.text}: type[] = ... », ou « type[clé] » pour un dictionnaire.");
            return types.error;
        }
        let result = if (isWeak && isObject(type)) types.nullable(type) else type;
        checker.coerce(v, result);
        return result;
    }

    // --- Affectations ---

    // « += » sur un tableau changerait-il celui que d'autres partagent ? On ne devine pas, on montre les deux écritures.
    method(string) whyNotAdded(target: Value, targetExpr: Expr, value: Value) {
        let type = target.type;
        let a = checker.sourceOf(targetExpr.span, "tableau");
        let b = checker.sourceOf(value.span, "autre");
        let start = "« += » ne s'applique pas à un « ${typeName(type)} ».\nSolution : ";
        if (!isMap(type) && !checker.isArray(value) && (sizeOf(type) != null || conversionCost(value, elementOf(type)) < 0)) {
            return "« += » ne s'applique pas à un « ${typeName(type)} » et un « ${typeName(value.type)} ».";
        }
        if (isMap(type)) { return start + (if (isMap(value.type)) "pour ajouter les clés d'un autre, écris « ${a}.setAll(${b}) »." else "écris « ${a}[clé] = valeur »."); }
        if (!checker.isArray(value)) { return start + "pour ajouter une valeur, écris « ${a}.push(${b}) »."; }
        if (sizeOf(type) != null) { return start + "sa longueur ne change pas, mais « ${a} + ${b} » donne un nouveau tableau."; }
        let isFixed = match (target.kind) {
            Local(variable) => !variable.isVar;
            Field(_, field) => !field.isVar();
            else => false;
        };
        return "« += » ne dit pas si le tableau est modifié.\nSolution : « ${a}.pushAll(${b}) » l'ajoute au même tableau, "
            + (if (isFixed) "et « ${a} + ${b} » en donne un nouveau." else "et « ${a} = ${a} + ${b} » en fait un nouveau.");
    }

    // Une valeur de départ, pour l'exemple d'un message.
    private method(string) startOf(type: Type) {
        return if (type == types.stringType) "\"\"" else if (isNumeric(type)) "0" else if (type == types.boolType) "false" else "départ";
    }

    // a?.b.c = valeur : si a n'est pas null, c'est une affectation ordinaire ; sinon, rien n'est calculé ni changé.
    method(TypedStmtKind) checkLinkedAssign(span: Span, target: Expr, op: Op?, source: Expr, link: Expr) {
        var assigned: TypedStmtKind? = null;
        let access = checker.openLink(span, link, v => {
            assigned = checkAssign(span, target, op, source);
            return newValue(span, types.voidType, ValueKind.Invalid);
        });
        let body = TypedBlock { close: span };
        body.statements.push(TypedStmt { span: span, kind: assigned ?? TypedStmtKind.Invalid, ends: false });
        if (access.kind is Access(known, value, _)) {
            return TypedStmtKind.If(newValue(link.span, types.boolType, ValueKind.Let(known, value)), body, null);
        }
        return TypedStmtKind.Invalid;
    }

    // (place ?? départ) += valeur : c'est place = (place ?? départ) + valeur, où ce qui mène à la place n'est calculé qu'une fois.
    method(TypedStmtKind) checkFrom(span: Span, target: Expr, place: Expr, op: Op?, source: Expr) {
        let start = flow.scope.length;
        let errors = checker.errorCount();
        let written = checker.sourceOf(place.span, "place");
        let wrong = (message: string) => { error(target.span, message); return TypedStmtKind.Invalid; };
        if (op == null) { return wrong("« = » range la valeur même s'il n'y a rien.\nSolution : écris « ${written} = ... »."); }
        if (checker.linkIn(place) != null) {
            return wrong("Si ce qui est devant « ?. » est null, le résultat n'aurait pas de place.\nSolution : teste-le d'abord, « if (let x = ...) { ... } ».");
        }
        if (target.span.start == place.span.start) {
            return wrong("Il manque des parenthèses.\nSolution : écris « (${checker.sourceOf(target.span, "place ?? 0")}) ${opText(op)}= ... ».");
        }
        let value = checker.checkValue(place);
        if (checker.errorCount() > errors || value.type == types.error || !checkWritable(value, place)) { return TypedStmtKind.Invalid; }
        let steps: TypedStmt[] = [];
        let same = keepSteps(place, steps);
        let sum = Expr { span: join(target.span, source.span), kind: ExprKind.Binary(op, startingFrom(target, same), source) };
        let assigned = checkAssign(span, same, null, sum);
        flow.close(start);
        if (steps.length == 0) { return assigned; }
        let block = TypedBlock { close: span };
        block.statements.pushAll(steps);
        block.statements.push(TypedStmt { span: span, kind: assigned, ends: false });
        return TypedStmtKind.Nested(block);
    }

    private method(Expr) startingFrom(target: Expr, place: Expr) {
        return if (target.kind is Binary(op, _, other)) Expr { span: target.span, kind: ExprKind.Binary(op, place, other) } else target;
    }

    // La même place, dont ce qui ne peut pas se calculer deux fois a reçu un nom : t[suivant()].n devient t[clé].n.
    private method(Expr) keepSteps(place: Expr, steps: TypedStmt[]) {
        return match (place.kind) {
            Variable, This, Super => place;
            Field(base, name) => Expr { span: place.span, kind: ExprKind.Field(keepSteps(base, steps), name) };
            Index(base, index) => {
                let first = keepSteps(base, steps);
                give Expr { span: place.span, kind: ExprKind.Index(first, if (isRepeatable(index)) index else named(index, steps)) };
            }
            else => named(place, steps);
        };
    }

    // Le calculer deux fois donne-t-il la même chose, sans rien faire d'autre ?
    private method(bool) isRepeatable(e: Expr) {
        return match (e.kind) {
            Variable, This, Super, Integer, Decimal, Boolean, Character, Text => true;
            Field(base, _) => isRepeatable(base);
            Unary(_, operand) => isRepeatable(operand);
            Binary(op, left, right) => op != Op.Otherwise && isRepeatable(left) && isRepeatable(right);
            else => false;
        };
    }

    private method(Expr) named(e: Expr, steps: TypedStmt[]) {
        let value = checker.checkValue(e);
        let name = Name { text: "·${flow.scope.length}", span: e.span };       // aucun programme ne peut écrire ce nom
        let variable = flow.add(name, value.type, flow.scope.length);
        variable.isKnown = true;
        steps.push(TypedStmt { span: e.span, kind: TypedStmtKind.Let(variable, value), ends: false });
        return Expr { span: e.span, kind: ExprKind.Variable(name.text) };
    }

    method(TypedStmtKind) checkAssign(span: Span, targetExpr: Expr, op: Op?, source: Expr) {
        if (targetExpr.kind is Binary(way, place, _) && way == Op.Otherwise && (op == null || op != Op.Otherwise)) {
            return checkFrom(span, targetExpr, place, op, source);
        }
        if (let link = checker.linkIn(targetExpr)) {
            return checkLinkedAssign(span, targetExpr, op, source, link);
        }
        if (op == null) { flow.initTarget = targetExpr; }
        let errors = checker.errorCount();
        let target = checker.checkValue(targetExpr);
        flow.initTarget = null;
        if (homeOf(target).kind is Local(given) && let use = given.use) { use.reads--; }      // y ranger une valeur n'est pas la lire
        let isOtherwise = op != null && op == Op.Otherwise; // « ??= » : range la valeur si la place contient null
        let isValid = !isOtherwise || checker.checkMayBeNull(target, "« ??= » ne sert à rien ici", errors);
        // « = » accepte tout le type déclaré, même si un test a prouvé que la variable n'est pas null ici.
        // « += » modifie au contraire la valeur non null.
        if (op == null) { flow.widen(target); }
        // Champ de l'objet en construction : this.champ = valeur, ou champ = valeur.
        let known = if (op == null && flow.inConstructor()) fieldOfThis(target) else null;
        let own = if (known != null && flow.isFromParent(known)) null else known;
        flow.storedValue = if (own != null) source else null;
        flow.storedField = own?.index ?? 0;
        let value = checker.checkValue(source);
        let result = TypedStmtKind.Assign(target, op, value);
        if (!isValid) { return result; }

        let stored = if (target.type != types.error) valueOfEntry(target) else null;
        if (stored != null) {
            if (op != null && !isOtherwise) {
                let text = opText(op);
                error(span, "Cette clé peut être absente : « ${text}= » ne sait pas d'où partir.\nSolution : écris "
                    + "« (${checker.sourceOf(targetExpr.span, "d[clé]")} ?? ${startOf(stored)}) ${text}= ... ».");
                return result;
            }
            target.type = stored; // lire donne T?, mais on range un T
        } else if (isOtherwise && isNullLiteral(value)) {
            error(value.span, "« ??= null » ne change rien.\nSolution : donne une autre valeur que null.");
            return result;
        }
        if (op != null && op == Op.Add && (isRow(target.type) || isMap(target.type))) {
            if (!isError(value.type)) { error(span, whyNotAdded(target, targetExpr, value)); }
            return result;
        }
        let isWritable = if (own != null && !own.isVar()) checkFieldInit(own, targetNameSpan(targetExpr))
            else checkWritable(target, targetExpr);
        if (own != null) {
            flow.isSet[own.index] = true;
            flow.mayBeSet[own.index] = true;
            flow.setFields.push(own.index);
        }
        let type = target.type;
        if (!isWritable || type == types.error) { return result; }
        let isNonnull = !mayBeNull(value);
        if (op != null && !isOtherwise) {
            let isValid = if (isError(type)) true
                else if (isBitwise(op)) type == types.intType || type == types.boolType && !isShift(op)
                else if (isNumeric(type)) op != Op.Modulo || type == types.intType
                else type == types.stringType && op == Op.Add;
            if (!isValid) {
                error(span, "« ${opText(op)}= » ne s'applique pas à un « ${typeName(type)} ».${if (isBitwise(op)) checker.bitsHint(op, target, value) else ""}");
                return result;
            }
            if ((op is Divide or Modulo) && type == types.intType) { checker.checkDivision(value); }
            if (isShift(op)) { checker.checkShift(op, value); }
            if (op == Op.Add && type == types.stringType && value.type == types.charType) { return result; } // += 'c'
        }
        checker.coerceOrError(value, type, "cette affectation");
        let lost = lostIn(flow, target);
        if (lost != null) { error(targetNameSpan(targetExpr), whyLost(lost, "")); }
        // Dans le bloc d'un cas, le reste de l'instruction a peut-être déjà lu cette variable.
        if (homeOf(target).kind is Local(changed) && let g = midst) {
            if (flow.scope.slice(0, min(g.start, flow.scope.length)).contains(changed)) {
                changed.isChanged = true;
                changed.midway.push(span.start);
            }
        }
        let variable = localOf(target);
        if (variable != null) {
            variable.assignCount++;
            if (variable.owner != flow.lambda) { variable.writtenByLambda = true; }
            if (op == null || isOtherwise) { variable.isNonnull = isNullable(type) && isNonnull && !variable.isWeak; }
        }
        return result;
    }

    // Dans un constructeur, un champ « let » sans valeur par défaut reçoit sa valeur une seule fois.
    method(bool) checkFieldInit(field: FieldSymbol, span: Span) {
        let name = field.decl.name.text;
        if (field.decl.value != null) {
            error(span, "Tu ne peux plus changer « ${name} » : il est déclaré avec « let » et a déjà une valeur par défaut.");
        } else if (loop != null || isTesting) {
            error(span, "Tu ne peux pas donner sa valeur à « ${name} » dans une boucle.\nPourquoi : il est déclaré avec « let », et n'en reçoit qu'une.");
        } else if (flow.mayBeSet[field.index]) {
            error(span, "« ${name} » a peut-être déjà reçu une valeur.\nPourquoi : il est déclaré avec « let », et n'en reçoit qu'une.");
        } else {
            return true;
        }
        return false;
    }

    // Vérifie que l'on a le droit d'écrire dans `target`, écrite `source` dans le programme.
    method(bool) checkWritable(target: Value, source: Expr) {
        match (target.kind) {
            Index(base, index) => { // comme un objet, le tableau est partagé
                if (sizeOf(base.type) != null) { // sauf s'il est fixe
                    if (isThis(base)) { return changeThis(target.span); }
                    return checkWritable(base, baseOf(source));
                }
                if (isList(base.type) && tableOf(base) != null) { return checkWritable(base, baseOf(source)); }     // une ligne d'une constante
                if (base.type != types.stringType) { return true; }
                error(target.span, "Tu ne peux pas changer un caractère d'un texte.\nSolution : fais un nouveau texte.");
            }
            Local(variable) => return checkVariableWritable(target.span, variable);
            Static => return true;
            Constant(symbol) => {
                error(target.span, if (symbol.owner != null) "Tu ne peux plus changer « ${symbol.label()} » : il est déclaré avec « let »."
                    else "Tu ne peux pas changer « ${symbol.name()} » : c'est une constante.");
                symbol.module.source.note(symbol.decl.name.span, if (symbol.owner != null) "Déclaré ici" else "Déclarée ici");
            }
            Field(base, field) => {
                let owner = underlying(base.type).symbol!;
                let name = field.decl.name;
                if (!field.isVar()) {
                    error(targetNameSpan(source), "Tu ne peux plus changer « ${name.text} » : il est déclaré avec « let ».\n"
                        + "Solution : déclare-le avec « var ».");
                    (field.owner ?? owner).module.source.note(name.span, "Déclaré ici");
                    return false;
                }
                if (owner.isClass()) { return true; } // l'objet est partagé, sa variable peut être « let »
                if (isThis(base)) { // une méthode qui modifie sa struct : ses appels seront vérifiés à la fin
                    return changeThis(target.span);
                }
                return checkWritable(base, baseOf(source));
            }
            else => {
                if (target.type == types.error) { return false; } // déjà signalé
                match (target.kind) {
                    Invalid => {}
                    This => error(target.span, "« this » ne se remplace pas."
                        + (if (isEnum(target.type)) "\nSolution : renvoie plutôt la nouvelle valeur."
                        else if (isInterface(target.type)) "" else if (target.type.symbol != null) "\nSolution : change ses champs."
                        else if (isList(target.type) || isMap(target.type) || sizeOf(target.type) != null) "\nSolution : change ses éléments."
                        else "\nSolution : renvoie plutôt la nouvelle valeur."));
                    Length => error(target.span, "Tu ne peux pas changer la longueur directement.\nSolution : ajoute ou retire des éléments.");
                    Access => error(target.span, "Entre parenthèses, « ?. » ne donne qu'une valeur.\nSolution : pour changer ce champ, retire-les.");
                    Unwrap => error(target.span, "« ! » donne ici une copie : la changer ne servirait à rien.\nSolution : range-la dans une « var », change-la, "
                        + "puis remets-la à sa place.");
                    Call, Builtin, Random, Apply => error(target.span, if (readerOf(target) != null)
                        "« ${readerOf(target)!.name()} » vient du C.\nSolution : pour la changer, écris une fonction en C."
                            else if (target.kind is Call(receiver, _, _) && receiver != null && isRange(receiver.type)) "Une suite ne change pas.\nSolution : « toArray() » en fait un tableau."
                            else if (isJson(target.type)) "Un Json lu avec « [ ] » ne se change pas ainsi.\nSolution : passe par ses champs, « "
                            + "doc.fields()[\"nom\"] = valeur », ou ses éléments, « doc.items()[0] = valeur »."
                            else "Tu changes ici une copie, qui disparaît aussitôt.\nSolution : range d'abord le résultat dans une « var ».");
                    else => error(target.span, "On ne peut pas donner une valeur à ceci.");
                }
            }
        }
        return false;
    }

    // La méthode en cours modifie la struct, ou le tableau de taille fixe, sur laquelle on l'appelle.
    method(bool) changeThis(at: Span) {
        let current = checker.current!;
        if (current.changedAt == null) { current.changedAt = at; }
        return true;
    }

    method(bool) checkVariableWritable(span: Span, variable: Variable) {
        if (variable.isVar) {
            if (let use = variable.use) { use.isChanged = true; }
            return true;
        }
        if (variable.isKnown) {
            error(span, "« ?. » donne ici une copie : la changer ne servirait à rien.\nSolution : range-la dans une « var », change-la, puis remets-la à sa place.");
            return false;
        }
        let name = variable.name;
        let home = checker.program.seenStatic(name);
        if (variable.isParam && home != null && home.findStatic(name) != null) {
            error(span, "« ${name} » désigne ici le paramètre.\nSolution : pour changer le champ, écris « ${home.name()}.${name} ».");
        } else if (variable.isParam && checker.ownField(name) != null) {
            error(span, "« ${name} » désigne ici le paramètre.\nSolution : pour changer le champ, écris « this.${name} ».");
        } else if (variable.isBinding) {
            error(span, "Tu ne peux pas changer « ${name} » : ce nom vient d'un cas.");
        } else if (variable.isParam) {
            error(span, "Tu ne peux pas changer le paramètre « ${name} ».\nSolution : copie-le dans une « var ».");
        } else if (let drawn = variable.drawn) {
            error(span, "Tu ne peux pas changer « ${name} » : ${if (let copy = drawn.copy) "c'est ${copy}" else "la boucle lui donne sa valeur à chaque tour"}.\n"
                + "Solution : ${drawn.advice(name, null)}.");
        } else if (variable.isCaught) {
            error(span, "Tu ne peux pas changer l'erreur attrapée « ${name} ».\nSolution : copie-la dans une « var ».");
        } else {
            error(span, "Tu ne peux plus changer « ${name} » : il est déclaré avec « let ».\nSolution : déclare-le avec « var ».");
        }
        note(variable.span, "Déclaré ici");
        return false;
    }

    // --- Choix ---

    method(TypedStmt) checkIf(span: Span, condition: Expr, body: Block, otherwise: Stmt?) {
        let start = flow.scope.length;
        let test = checker.checkCondition(condition);
        let before = flow.save();
        flow.assume(test, true);
        let first = check(body);
        flow.close(start);
        let after = flow.save();
        flow.restore(before);
        flow.assume(test, false);
        let second = if (otherwise != null) check(otherwise) else null;
        let ends = second != null && second.ends;
        if (ends) { flow.restore(after); }
        else if (!first.ends) { flow.merge(after); }
        return TypedStmt { span: span, kind: TypedStmtKind.If(test, first, second), ends: first.ends && ends };
    }

    // Un cas contient une valeur ou une instruction, selon l'usage du match.
    method(TypedChoice) checkMatch(choice: Choice) {
        let value = checker.checkKnown(choice.value);
        let result = TypedChoice { span: choice.span, value: value };
        let type = examined(value, "match");
        let covered = coveredBy(type, false);
        var hasElse = false;
        var after: Snapshot? = null;
        let variable = localOf(value);
        let subject = if (variable != null && isNullable(type) && !variable.isWeak) variable else null;
        let before = flow.save();
        for (let arm in choice.arms) {
            let start = flow.scope.length;
            let hadNull = covered.isNull;
            if (hasElse) { error(arm.span, "« else » doit être le dernier cas du « match »."); }
            if (arm.isElse) { hasElse = true; }
            let patterns: TypedPattern[] = [];
            for (let p in arm.patterns) {
                let bindings = if (p.kind is Case(_, _, bindings, _)) bindings else null;
                if (bindings != null && arm.patterns.length > 1) {
                    error(p.span, "Un cas qui nomme ses données doit être seul avant « => ».");
                }
                patterns.push(checkPattern(p, type, covered, start));
            }
            flow.restore(before);
            // Une variable T? n'est pas null dans un cas qui ne traite pas null.
            if (subject != null && (if (arm.isElse) covered.isNull else covered.isNull == hadNull)) {
                subject.isNonnull = true;
            }
            var body: TypedStmt? = null;
            var given: Value? = null;
            var mayGiveAgain = false;
            let armBody = arm.body;
            if (let armValue = arm.value) {
                given = checker.checkValue(armValue);
                result.values.push(given);
                result.ends = false;
                if (after != null) { flow.merge(after); }
                after = flow.save();
            } else if (armBody != null && choice.isValue) {
                let g = Giving { values: result.values, start: start, isBlock: choice.isBlock };
                body = checkGiving(armBody, g, before);
                mayGiveAgain = g.isCrossing;
                if (let state = g.after) {
                    flow.restore(state);
                    if (after != null) { flow.merge(after); }
                    after = flow.save();
                }
            } else if (armBody != null) {
                let isLet = armBody.kind is Let;
                if (isLet) {
                    error(armBody.span, "Une variable déclarée ici ne servirait à rien.\nSolution : entoure ce cas d'accolades.");
                } else {
                    let statement = check(armBody);
                    if (!statement.ends) {
                        result.ends = false;
                        if (after != null) { flow.merge(after); }
                        after = flow.save();
                    }
                    body = statement;
                }
            }
            result.arms.push(TypedArm {
                span: arm.span, isElse: arm.isElse, patterns: patterns, body: body, value: given, mayGiveAgain: mayGiveAgain
            });
            flow.close(start);
        }
        flow.restore(after ?? before);
        if (!isError(underlying(type))) { checkExhaustive(choice, type, covered, hasElse); }
        if (choice.arms.length == 0) { result.ends = false; }
        return result;
    }

    // « give » ailleurs que dans un tel bloc.
    private method(TypedStmt) wrongGive(span: Span, v: Value) {
        if (isLast) {
            error(span, "« give » ne peut pas sortir de « finally ».\nPourquoi : il ferait oublier l'erreur en cours.");
            return TypedStmt { span: span, kind: TypedStmtKind.Invalid, ends: true };
        }
        let help = "« give » ne sert qu'à donner la valeur d'un cas de « match ».\nSolution : écris « let x = match (y) { 1 => { ... give 3; } ... } »";
        if (let l = flow.lambda) {
            error(span, help + " ; une fonction « x => { ... } » renvoie la sienne avec « return ».");
            l.returns.push(v);
            return TypedStmt { span: span, kind: TypedStmtKind.Invalid, ends: true };
        }
        error(span, help + ".");
        return done(span, TypedStmtKind.Invalid);
    }

    // Le bloc d'un cas qui donne sa valeur avec « give ». `before` : ce que l'on savait avant le match.
    private method(TypedStmt) checkGiving(source: Stmt, g: Giving, before: Snapshot) {
        let outer = giving;
        let around = midst;
        let crossed = protecting;
        giving = g;
        midst = g;
        protecting = 0;
        let body = check(source);
        giving = outer;
        midst = around;
        protecting = crossed;
        if (!body.ends && source.kind is Nested(block)) {
            error(block.close, "Ce ${if (g.isBlock) "bloc" else "cas"} peut finir sans donner de valeur.\nSolution : termine ce chemin par « give valeur; ».");
        }
        if (g.isCrossing) {         // ce que fait le « finally » n'est pas encore compté
            flow.restore(g.after!);
            flow.forgetAssignedSince(before);
            for (let i in before.first..<flow.setFields.length) { flow.mayBeSet[flow.setFields[i]] = true; }
            g.after = flow.save();
        }
        return body;
    }

    // valeur is motif
    method(TypedPattern) checkTest(value: Value, pattern: Pattern, start: int) {
        let type = examined(value, "is");
        let covered = coveredBy(type, true);
        if (pattern.kind is OneOf(patterns)) {
            let typed: TypedPattern[] = [];
            for (let p in patterns) {
                if (p.kind is Case(_, _, bindings, _) && bindings != null) {
                    error(p.span, "Un cas qui nomme ses données doit être seul après « is ».");
                }
                typed.push(checkPattern(p, type, covered, start));
            }
            return TypedPattern { span: pattern.span, kind: TypedPatternKind.OneOf(typed) };
        }
        return checkPattern(pattern, type, covered, start);
    }

    // Le type de la valeur dont « match » ou « is » cherche le cas ; une erreur s'il n'a pas de cas.
    private method(Type) examined(value: Value, word: string) {
        let type = value.type;
        let base = underlying(type);
        let isValid = match (base.shape) {
            Enum, Interface, Int, Char, String, Bool, Error, Param => true;
            else => hasKinds(base);
        };
        if (isValid) { return type; }
        error(value.span, if (isAnyException(type)) "« ${word} » ne distingue pas les erreurs.\nSolution : écris un « catch » par type, "
            + "« catch (e: Type) { ... } »."
            else if (isClass(base)) "« ${word} » n'a rien à distinguer : aucune classe n'hérite de « ${typeName(base)} »."
            + (if (isNullable(type)) "\nSolution : pour savoir si la valeur existe, écris « != null », ou « if (let x = ...) »." else "")
            else "« ${word} » examine un enum, une interface, une classe, int, char, string ou bool, pas un « ${typeName(type)} ».");
        return types.error;
    }

    private method(Covered) coveredBy(type: Type, isTest: bool) {
        return Covered { isTest: isTest, cases: underlying(type).symbol?.cases.map(c => false) ?? [false, false] };
    }

    // Vérifie un motif, note ce qu'il couvre et déclare les noms qu'il donne.
    method(TypedPattern) checkPattern(p: Pattern, type: Type, covered: Covered, start: int) {
        let base = underlying(type);
        let isKnown = !isError(base);
        var result = TypedPattern { span: p.span, kind: TypedPatternKind.Invalid };
        let constant = if (isKnown) constantIn(p, base) else null;
        if (constant != null) {
            result.kind = checkValuePattern(p.span, constant, base, covered);
            return result;
        }
        match (p.kind) {
            Null => {
                result.kind = TypedPatternKind.Null;
                if (!isError(type) && !isNullable(type)) {
                    error(p.span, "Une valeur de type « ${typeName(type)} » n'est jamais null.");
                }
                if (covered.isNull) { reportRepeated(p.span); }
                covered.isNull = !isError(type);
            }
            Case(owner, name, bindings, chosen) => {
                let names = bindings ?? [];
                if (hasKinds(base)) {
                    let text = if (owner != null) "${owner}.${name}" else name;
                    let symbol = findClass(p.span, base, text, chosen, covered);
                    if (symbol != null && bindings != null && names.length != 1) {
                        error(p.span, "« ${name}(x) » donne un seul nom, celui de l'objet.");
                    }
                    let bound = bind(if (symbol != null) [symbol.type] else [], names, start);
                    if (symbol != null) {
                        result.kind = TypedPatternKind.Type(symbol, if (bound.length > 0) bound[0] else null);
                    }
                    return result;
                }
                let which = if (isKnown) findCase(p.span, base, owner, name) else null;
                if (which != null) {
                    let expected = which.fields.length;
                    if (bindings != null && expected == 0) {
                        error(p.span, "« ${name} » ne transporte pas de données.\nSolution : retire les parenthèses.");
                    } else if (bindings != null && bindings.length != expected) {
                        let count = bindings.length;
                        error(p.span, "« ${caseText(which)} » transporte ${expected} valeur${plural(expected)}, et tu donnes ${count} "
                            + "nom${plural(count)}.\nSolution : écris « _ » pour ignorer une valeur.");
                    }
                    cover(p.span, which.index, covered);
                }
                let bound = bind(which?.fields?.map(f => f.type) ?? [], names, start);
                if (which != null) { result.kind = TypedPatternKind.Case(which, bound); }
                return result;
            }
            Value(literal) => {
                let isConstant = match (literal.kind) {
                    Integer, Character, Text, Boolean => true;
                    else => false;
                };
                if (isKnown && !isConstant) {
                    error(p.span, "Il faut ici un cas d'enum, une valeur connue d'avance, null ou « else ».");
                } else if (isKnown) {
                    result.kind = checkValuePattern(p.span, checker.check(literal), base, covered);
                }
            }
            Range(range) => { if (isKnown) { result.kind = checkRangePattern(range, base, covered); } }
            OneOf => {}     // voir checkTest
        }
        return result;
    }

    // La constante que désigne ce motif, ou null : le nom d'un cas passe avant, et une variable n'en est pas une.
    method(Value?) constantIn(p: Pattern, type: Type) {
        let name = if (p.kind is Case(_, name, bindings, _) && bindings == null) name else null;
        let owner = if (p.kind is Case(owner, _, _, _)) owner else null;
        let symbol = type.symbol;
        if (name == null) { return null; }
        if (owner != null && checker.program.here.isImport(owner)) { return globalIn(p.span, "${owner}.${name}", type); }
        if (owner != null) { return memberIn(p.span, owner, name); }
        if (symbol != null && symbol.findCase(name) != null) { return null; }
        let own = if (flow.find(name) == null) checker.program.ownStatic(name) else null;
        if (own != null) { return if (own.isVar()) null else checker.checkName(null, name, p.span); }
        return if (checker.isGlobal(name)) globalIn(p.span, name, type) else null;
    }

    method(Value?) globalIn(span: Span, name: string, type: Type) {
        if (isObject(type) && checker.program.here.findType(name) != null) { return null; }
        return if (checker.program.here.findConstant(name) != null) checker.checkName(null, name, span) else null;
    }

    // De même pour un motif Type.NOM.
    method(Value?) memberIn(span: Span, owner: string, name: string) {
        let symbol = checker.program.here.findType(owner);
        let field = symbol?.findStatic(name);
        if (symbol == null || field == null || field.isVar()) { return null; }
        if (checker.program.isAmbiguous(owner, span, true)) { return checker.invalid(span); }
        return checker.readStatic(symbol, field, Name { text: name, span: span }, span);
    }

    method(TypedPatternKind) checkValuePattern(span: Span, v: Value, type: Type, covered: Covered) {
        if (v.type == types.error) { return TypedPatternKind.Invalid; }
        if (v.type != type) {
            error(span, "Ce cas est de type « ${typeName(v.type)} », mais la valeur examinée est de type "
                + "« ${typeName(type)} ».");
            return TypedPatternKind.Invalid;
        }
        if (isText(type) && readerOf(v) != null) {
            error(span, "Un texte du C ne sert pas de cas.\nSolution : compare-le avec « == ».");
            return TypedPatternKind.Invalid;
        }
        match (literalOf(v).kind) {
            Case(which, _) => { // une constante qui contient un cas d'enum
                cover(span, which.index, covered);
                return TypedPatternKind.Case(which, []);
            }
            Boolean(value) => cover(span, if (value) 1 else 0, covered);
            Integer, Character => {
                let code = codeOf(v)!;
                coverRange(span, Interval { first: code, last: code }, type, covered);
            }
            else => {
                if (covered.values.any(other => sameConstant(other, v))) { reportRepeated(span); }
                covered.values.push(v);
            }
        }
        return TypedPatternKind.Value(v);
    }

    // 10..15, 'a'..'z' ou MIN..<MAX
    method(TypedPatternKind) checkRangePattern(range: Range, type: Type, covered: Covered) {
        if (type != types.intType && type != types.charType) {
            error(range.span, "Une suite contient des « int » ou des « char », et tu examines un « ${typeName(type)} ».");
            return TypedPatternKind.Invalid;
        }
        let first = boundOf(range.first, type);
        let end = boundOf(range.last, type);
        if (first == null || end == null) { return TypedPatternKind.Invalid; }
        if (first > end || range.isExclusive && first == end) {
            error(range.span, "Cette suite ne contient rien : son début dépasse sa fin.");
            return TypedPatternKind.Invalid;
        }
        let last = if (range.isExclusive) end - 1 else end;
        coverRange(range.span, Interval { first: first, last: last }, type, covered);
        return TypedPatternKind.Range(first, last);
    }

    // La borne d'un motif, ou null après un message.
    method(int?) boundOf(e: Expr, type: Type) {
        let v = checker.checkValue(e);
        if (v.type == types.error) { return null; }
        if (v.type != type) {
            error(v.span, "Cette borne est de type « ${typeName(v.type)} », mais la valeur examinée est de type "
                + "« ${typeName(type)} ».");
            return null;
        }
        let code = codeOf(v);
        let reader = readerOf(v);
        if (reader != null) {
            error(v.span, whyForeign(reader.name(), "la borne d'un motif"));
        } else if (code == null) {
            error(v.span, "Cette borne doit être connue d'avance.\nSolution : utilise un nombre, un caractère ou une constante.");
        }
        return code;
    }

    // Note ces valeurs comme traitées ; aucune ne doit déjà l'être.
    method coverRange(span: Span, range: Interval, type: Type, covered: Covered) {
        var repeated: int? = null;
        for (let other in covered.ranges) {
            if (range.first > other.last || other.first > range.last) { continue; }
            if (range.first >= other.first && range.last <= other.last) { reportRepeated(span); return; }
            let start = if (range.first > other.first) range.first else other.first;
            if (repeated == null || start < repeated) { repeated = start; }
        }
        if (repeated != null) {
            error(span, "« ${if (type == types.charType) "'${char(repeated)}'" else "${repeated}"} » est déjà traité plus haut.");
        }
        covered.ranges.push(range);
    }

    method cover(span: Span, index: int, covered: Covered) {
        if (covered.cases[index]) { reportRepeated(span); }
        covered.cases[index] = true;
    }

    method reportRepeated(span: Span) { error(span, "Ce cas est déjà traité plus haut."); }

    // Le cas d'enum désigné par un motif, ou null après un message.
    method(CaseSymbol?) findCase(span: Span, type: Type, owner: string?, name: string) {
        let symbol = type.symbol;
        let text = if (owner != null) "${owner}.${name}" else name;
        if (symbol == null) {
            error(span, "Ici, un cas est une valeur de type « ${typeName(type)} » ou une constante, et « ${text} » n'en est pas une."
                + (if (owner == null && checker.isGlobal(name)) checker.program.suggestStatic(name) else ""));
            return null;
        }
        let isOwn = owner == null || owner == symbol.name() || checker.program.here.findType(owner)?.decl == symbol.decl;
        let which = if (isOwn) symbol.findCase(name) else null;
        if (which == null) {
            error(span, "L'enum « ${symbol.name()} » n'a pas de cas « ${text} ».");
        }
        return which;
    }

    // La classe que désigne un motif, quand la valeur examinée est d'un type d'interface, ou d'une classe dont d'autres
    // héritent ; null après un message. Ce peut être aussi une autre interface : l'objet l'implémente-t-il ?
    // `chosen` : les types écrits après son nom, s'il est générique.
    method(TypeSymbol?) findClass(span: Span, type: Type, name: string, chosen: TypeRef[]?, covered: Covered) {
        let program = checker.program;
        let bound = program.boundType(name);
        var symbol = if (bound != null) bound.symbol else program.here.findType(name);
        if (symbol == null) {
            error(span, "Pour un « ${typeName(type)} », un cas est le nom d'une classe, et « ${name} » n'en est pas une."
                + program.suggestImport(name));
            return null;
        }
        if (bound == null && program.isAmbiguous(name, span, true)) { return null; }
        if (bound == null) { symbol = program.resolveName(name, chosen ?? [], span).symbol; }
        if (symbol == null) { return null; }
        if (program.request != null) { return symbol; } // un cas inutile pour ce T peut servir pour un autre
        if (symbol.type == type || isA(type, symbol.type)) {
            error(span, "Cette valeur est toujours de type « ${typeName(symbol.type)} ».${if (covered.isTest) "" else "\nSolution : écris « else »."}");
            return null;
        }
        if (!symbol.type.isAbstract && !type.isAbstract && !canBe(type, symbol)) {
            error(span, whyNever(type, symbol, name));
            return null;
        }
        if (covered.types.any(t => t == symbol.type || isA(symbol.type, t))) { reportRepeated(span); }
        covered.types.push(symbol.type);
        return symbol;
    }

    // Un objet vu comme ce type peut-il être aussi celui de ce motif ? Une classe qui hérite de l'un peut implémenter l'autre.
    method(bool) canBe(type: Type, symbol: TypeSymbol) {
        let isEither = symbol.isInterface() && isInterface(type);
        if (isEither || isA(symbol.type, type)) { return true; }
        let owner = type.symbol!;
        if (!symbol.isClass() && !symbol.isInterface() || symbol.isClass() && owner.isClass()) { return false; }
        // Les versions d'une classe générique ne sont pas encore toutes connues.
        return checker.program.symbols.any(s => s.isClass() && sameTemplate(s.type, symbol) != null
            && sameTemplate(s.type, owner) != null);
    }

    method(string) whyNever(type: Type, symbol: TypeSymbol, name: string) {
        let start = "Ce cas n'arrive jamais : ";
        if (symbol.isInterface() || symbol.isClass() && symbol.hasHeirs && isInterface(type)) {
            return "${start}aucune classe n'est à la fois « ${typeName(type)} » et « ${typeName(symbol.type)} ».";
        }
        return if (symbol.isClass()) "${start}« ${typeName(symbol.type)} » ${if (isInterface(type)) "n'implémente pas"
            else "n'hérite pas de"} « ${typeName(type)} »."
            else "Pour un « ${typeName(type)} », un cas est le nom d'une classe, et « ${name} » n'en est pas une.";
    }

    // Déclare les noms donnés aux données d'un cas, qui sont de ces types.
    method(BoundName[]) bind(known: Type[], names: Name[], start: int) {
        let result: BoundName[] = [];
        for (let i, name in names) {
            var variable: Variable? = null;
            if (name.text != "_") {
                let added = flow.add(name, if (i < known.length) known[i] else types.error, start);
                added.isBinding = true;
                variable = added;
            }
            result.push(BoundName { span: name.span, variable: variable });
        }
        return result;
    }

    // Tous les cas doivent être traités : c'est ce qui permet au générateur de traduire le dernier cas par un simple
    // « sinon ».
    method checkExhaustive(choice: Choice, type: Type, covered: Covered, hasElse: bool) {
        let symbol = underlying(type).symbol;
        // Trop de valeurs pour les énumérer ; et une autre classe peut toujours s'ajouter à celles que l'on connaît.
        let isOpen = symbol == null && underlying(type) != types.boolType || isObject(underlying(type));
        let missing: string[] = [];
        if (isNullable(type) && !covered.isNull) { missing.push("null"); }
        for (var i = 0; i < covered.cases.length && !isOpen; i++) {
            if (covered.cases[i]) { continue; }
            missing.push(if (symbol != null) symbol.cases[i].name.text else if (i == 1) "true" else "false");
        }
        if (hasElse) {
            let last = choice.arms.last();
            if (missing.length == 0 && !isOpen && last.isElse) {
                checker.program.here.module.source.warning(last.span,
                    "« else » ne sert à rien : tous les cas sont déjà traités.");
            }
        } else if (isOpen) {
            checker.lacking.push(Lacking { module: checker.program.here.module, choice: choice, patterns: ["else"] });
            error(choice.span, "Un « match » sur un « ${typeName(type)} » doit se terminer par « else ».");
        } else if (missing.length > 0) {
            let patterns = missing.map(name => patternFor(name, symbol));
            checker.lacking.push(Lacking { module: checker.program.here.module, choice: choice, patterns: patterns });
            error(choice.span, "Ce « match » oublie : ${missing.join(", ")}.\nSolution : ajoute ces cas, ou « else ».");
        }
    }

    // Rond(rayon) : le motif de ce cas, qui nomme ses données comme lui.
    method(string) patternFor(name: string, symbol: TypeSymbol?) {
        let fields = symbol?.findCase(name)?.fields ?? [];
        return if (fields.length > 0) "${name}(${fields.map(f => f.decl.name.text).join(", ")})" else name;
    }

    // --- Boucles ---

    // while (condition) { } et for (début; condition; pas) { }
    method(TypedStmt) checkLoop(s: Stmt, first: Stmt?, condition: Expr?, step: Stmt?, body: Block) {
        let start = flow.scope.length;
        let firstRead = flow.narrowed.length;
        let begin = if (first != null) check(first, start) else null;
        for (let block in s.inner) { flow.forgetAssigned(block); }
        if (step != null) { flow.forgetAssigned(step); }
        flow.forgetAssigned(body);
        let entry = flow.save();
        let named = flow.scope.length;
        let wasTesting = isTesting;
        isTesting = true;
        let test = if (condition != null) checker.checkCondition(condition) else null;
        isTesting = false;
        if (test != null) { flow.assume(test, true); }
        let inside = flow.save();
        let outer = loop;
        let current = Loop { };
        loop = current;
        let block = check(body);
        loop = outer;
        var next: TypedStmt? = null;
        if (step != null) {
            flow.restore(inside);
            flow.forgetAssignedSince(inside);
            flow.close(named);      // ce que nomme la condition ne sert que dans le corps
            let isLet = step.kind is Let;
            if (isLet) { error(step.span, "Le pas d'un « for » ne peut pas déclarer de variable."); }
            else {
                isTesting = true;
                next = check(step);
            }
        }
        isTesting = wasTesting;
        flow.restore(entry);
        flow.checkNarrowedInLoop(firstRead, start);
        if (test != null && !current.hasBreak) { flow.assume(test, false); }
        flow.close(start);
        let isWhile = s.kind is While;
        return TypedStmt {
            span: s.span,
            kind: if (isWhile) TypedStmtKind.While(test!, block) else TypedStmtKind.For(begin, test, next, block),
            ends: isAlwaysTrue(test) && !current.hasBreak
        };
    }

    method(TypedStmt) checkForEach(span: Span, name: Name, second: Name?, source: Expr, body: Block) {
        let start = flow.scope.length;
        let values = checker.checkKnown(source);
        let type = values.type;
        if (isChannel(type)) { return checkForMessages(span, name, second, values, body); }
        if (isRange(type)) { return checkForSteps(span, name, second, values, body); }
        let element = match (type.shape) {
            Map(value, _) => value;
            List(element) => element;
            Fixed(element, _) => element;
            String => types.charType;
            else => types.error;
        };
        let key = if (element == types.error) types.error
            else if (type.shape is Map(_, key)) key else types.intType; // la clé, ou l'indice
        if (element == types.error && !isError(type)) {
            error(values.span, "« for ... in » parcourt un tableau, un dictionnaire, un texte ou une suite, pas un "
                + "« ${typeName(type)} »." + (if (type == types.intType) "\nSolution : pour compter, écris « 0..<n »."
                else if (isJson(type)) "\nSolution : parcours « items() », les éléments d'un tableau, ou « fields() », les champs d'un objet." else ""));
        }
        flow.forgetAssigned(body);
        let entry = flow.save();
        let firstRead = flow.narrowed.length;
        let variable = flow.add(name, if (second != null || isMap(type)) key else element, start);
        let other = if (second != null) flow.add(second, element, start) else null;
        (other ?? variable).drawn = drawnFrom(type, name, second, source);
        if (other != null) { variable.drawn = Drawn { copy: if (isMap(type)) "une copie de la clé" else null }; }
        return done(span, TypedStmtKind.ForEach(variable, other, values, checkEach(body, start, entry, firstRead)));
    }

    // Celle qui montre l'élément, dans ce parcours d'un tableau, d'un dictionnaire ou d'un texte.
    private method(Drawn) drawnFrom(type: Type, name: Name, second: Name?, source: Expr) {
        if (type == types.stringType) { return Drawn { copy: "une copie de la lettre" }; }
        if (second == null && isMap(type)) { return Drawn { copy: "une copie de la clé" }; }
        let copy = "une copie de l'élément";
        let path = wordsOf(source) ?? return Drawn { copy: copy };
        if (second != null) { return Drawn { copy: copy, place: "${path}[${name.text}]", isInMap: isMap(type) }; }
        let rank = ["i", "j", "k"].find(n => !flow.scope.any(v => v.name == n)) ?? "rang";
        return Drawn { copy: copy, header: "for (let ${rank}, ${name.text} in ${path})", place: "${path}[${rank}]" };
    }

    // for (let x in r) { ... } devient :
    //     { let suite = r; for (let x in suite.from..suite.to by suite.stride) { ... } }
    method(TypedStmt) checkForSteps(span: Span, name: Name, second: Name?, values: Value, body: Block) {
        let at = values.span;
        if (second != null) { error(second.span, "Une suite se parcourt avec une seule variable."); }
        let whole = Variable { name: "suite", span: at, type: values.type, owner: flow.lambda };
        let field = (base: Value, name: string) => {
            let f = base.type.symbol!.findField(name)!;
            return newValue(at, f.type, ValueKind.Field(base, f));
        };
        let element = stepOf(values.type, types);
        let read = newValue(at, whole.type, ValueKind.Local(whole));
        let codes = if (element == types.charType) field(read, "codes") else read;
        let range = TypedRange {
            span: at, first: field(codes, "from"), last: field(codes, "to"), isExclusive: false, step: field(codes, "stride"), type: element, isValid: true
        };
        flow.forgetAssigned(body);
        let entry = flow.save();
        let firstRead = flow.narrowed.length;
        let start = flow.scope.length;
        let variable = flow.add(name, element, start);
        variable.drawn = Drawn { copy: null };
        let block = checkEach(body, start, entry, firstRead);
        let around = TypedBlock { close: block.close };
        around.statements.push(done(at, TypedStmtKind.Let(whole, values)));
        around.statements.push(done(span, TypedStmtKind.ForRange(variable, range, block)));
        return done(span, TypedStmtKind.Nested(around));
    }

    // for (let m in canal) { ... } devient :
    //     { let canal = ...; let lot = []; while (canal.next(lot)) { let m = lot[0]; ... } }
    method(TypedStmt) checkForMessages(span: Span, name: Name, second: Name?, values: Value, body: Block) {
        let at = values.span;
        let element = values.type.symbol!.args[0];
        if (second != null) { error(second.span, "Les messages d'un canal n'ont pas de numéro.\nSolution : compte-les avec une variable."); }
        let channel = Variable { name: "canal", span: at, type: values.type, owner: flow.lambda };
        let batch = Variable { name: "lot", span: at, type: types.list(element), owner: flow.lambda };
        let read = (x: Variable) => newValue(at, x.type, ValueKind.Local(x));
        let test = Calls { checker: checker }.resolve(at, Name { text: "next", span: at }, read(channel),
            values.type.symbol!.methods, [read(batch)], null);

        flow.forgetAssigned(body);
        let entry = flow.save();
        let firstRead = flow.narrowed.length;
        let start = flow.scope.length;
        let message = flow.add(name, element, start);
        message.drawn = Drawn { copy: "une copie du message" };
        let block = checkEach(body, start, entry, firstRead);
        let whole = TypedBlock { close: block.close, ends: block.ends };
        whole.statements.push(done(name.span, TypedStmtKind.Let(message, newValue(at, element, ValueKind.Index(read(batch), newValue(at, types.intType, ValueKind.Integer(0)))))));
        whole.statements.pushAll(block.statements);
        let around = TypedBlock { close: block.close };
        around.statements.push(done(at, TypedStmtKind.Let(channel, values)));
        around.statements.push(done(at, TypedStmtKind.Let(batch, newValue(at, batch.type, ValueKind.List([])))));
        around.statements.push(done(span, TypedStmtKind.For(null, test, null, whole)));
        return done(span, TypedStmtKind.Nested(around));
    }

    // Le corps d'un parcours, dont les variables viennent d'être déclarées.
    method(TypedBlock) checkEach(body: Block, start: int, entry: Snapshot, firstRead: int) {
        let outer = loop;
        let wasTesting = isTesting;
        loop = Loop { };
        isTesting = false;
        let block = check(body);
        loop = outer;
        isTesting = wasTesting;
        flow.close(start);
        flow.restore(entry);
        flow.checkNarrowedInLoop(firstRead, start);
        return block;
    }

    // for (let i in 0..100 by 5)
    method(TypedStmt) checkForRange(span: Span, name: Name, range: Range, body: Block) {
        let start = flow.scope.length;
        let typed = checker.checkRange(range);
        // Souvent, on voulait reculer.
        let hint = checker.whyEmpty(typed, "pour reculer, ajoute « by -1 »");
        if (hint != null) {
            checker.program.here.module.source.warning(range.span, "Cette boucle ne fait aucun tour.${hint}");
        }
        flow.forgetAssigned(body);
        let entry = flow.save();
        let firstRead = flow.narrowed.length;
        let variable = flow.add(name, typed.type, start);
        variable.drawn = Drawn { copy: null };
        return done(span, TypedStmtKind.ForRange(variable, typed, checkEach(body, start, entry, firstRead)));
    }

    method reportJump(span: Span, word: string) {
        error(span, if (isTesting) "« ${word} » ne s'écrit pas dans l'en-tête d'une boucle.\nSolution : écris ce test dans son corps."
            else if (isLast) "« ${word} » ne peut pas sortir de « finally ».\nPourquoi : il ferait oublier l'erreur en cours."
            else "« ${word} » ne s'écrit que dans une boucle.");
    }

    // --- Erreurs ---

    method(Value) checkThrown(source: Expr) {
        let v = checker.checkKnown(source);
        let type = v.type;
        checker.program.hasThrow = true;
        if (isError(underlying(type)) || isAnyException(type) || isException(type)) { return v; }
        let symbol = type.symbol;
        if (isException(underlying(type)) || isAnyException(underlying(type))) {
            error(v.span, "Cette erreur est peut-être null.\nSolution : teste-la avant de la lancer.");
        } else if (symbol != null && symbol.decl.kind == DeclKind.Struct) {
            error(v.span, "« ${symbol.name()} » est une struct, pas une exception.\nSolution : pour la lancer, déclare-la avec « exception ».");
            symbol.module.source.note(symbol.decl.name.span, "Déclarée ici");
        } else {
            error(v.span, "« throw » lance une exception, pas un « ${typeName(type)} ».\nSolution : déclares-en une, "
                + "« exception Erreur { message: string; } ».");
        }
        return v;
    }

    // Le corps d'un « try » peut s'arrêter n'importe où : chaque « catch » ne sait donc rien de ce qui y est affecté. Un
    // « finally » n'en sait pas plus, mais il est exécuté sur tous les chemins.
    method(TypedStmt) checkTry(span: Span, body: Block, handlers: Handler[], last: Block?) {
        let before = flow.save();
        if (last != null) { protecting++; }
        let main = check(body);
        var after = if (main.ends) null else flow.save();
        var ends = main.ends;
        let typed: TypedHandler[] = [];
        for (let h in handlers) {
            flow.interrupt(before);
            let start = flow.scope.length;
            let variable = flow.add(h.name, checkCaught(h, typed), start);
            variable.isCaught = true;
            let block = check(h.body);
            flow.close(start);
            if (!block.ends) {
                ends = false;
                if (after != null) { flow.merge(after); }
                after = flow.save();
            }
            typed.push(TypedHandler { variable: variable, body: block });
        }
        var end: TypedBlock? = null;
        if (last != null) {
            protecting--;
            let outer = loop;
            let wasLast = isLast;
            let given = giving;
            loop = null;
            giving = null;
            isLast = true;
            flow.interrupt(before);
            let start = flow.save();
            let block = check(last);
            let effects = flow.save();
            loop = outer;
            giving = given;
            isLast = wasLast;
            flow.restore(after ?? before);
            flow.apply(start, effects);
            if (block.ends) { ends = true; }
            end = block;
        } else {
            flow.restore(after ?? before);
        }
        return TypedStmt { span: span, kind: TypedStmtKind.Try(main, typed, end), ends: ends };
    }

    // Le type d'erreur qu'attrape ce « catch ». `others` : ceux qui le précèdent.
    method(Type) checkCaught(h: Handler, others: TypedHandler[]) {
        let program = checker.program;
        let written = h.type;
        let isVersion = program.request != null;    // un « catch » inutile pour ce T peut servir pour un autre
        if (others.any(o => isAnyException(o.variable.type))) {
            error(h.span, "« catch (e) » attrape toutes les erreurs : il doit être le dernier.");
        }
        if (written == null) {
            if (program.here.findType(h.name.text) != null) {
                error(h.name.span, "« ${h.name.text} » serait ici le nom de l'erreur, quel que soit son type.\nSolution : écris "
                    + "« catch (e: ${h.name.text}) ».");
            }
            return types.anyException;
        }
        let type = program.resolve(written, false);
        if (isError(type)) { return type; }
        if (isNullable(type) && isException(underlying(type))) {
            error(written.span, "Une erreur attrapée n'est jamais null.\nSolution : écris « ${typeName(underlying(type))} ».");
            return underlying(type);
        }
        if (!isException(type)) {
            error(written.span, "« catch » attrape une exception, et « ${typeName(type)} » n'en est pas une.");
            return types.error;
        }
        if (!isVersion && others.any(o => o.variable.type == type)) {
            error(written.span, "« ${typeName(type)} » est déjà attrapée plus haut.");
        }
        return type;
    }

    // --- Retour ---

    method(Value?) checkReturn(span: Span, source: Expr?) {
        let l = flow.lambda;
        let m = checker.current;
        if (l != null) { // le type renvoyé est décidé à la fin, voir settleReturns
            let v = if (source != null) checker.checkValue(source) else null;
            if (v != null) { l.returns.push(v); } else { l.mayFall = true; }
            return v;
        }
        if (m == null) { return null; }
        let name = m.decl.name.text;
        if (m.decl.isConstructor) {
            if (source != null) { error(source.span, "Un constructeur ne renvoie pas de valeur.\nSolution : écris « return; »."); }
            checker.checkConstructorExit(span);
            return null;
        }
        if (m.decl.isDestructor() && source != null) {
            error(source.span, "Un destructeur ne renvoie pas de valeur.\nSolution : écris « return; ».");
            return null;
        }
        if (source == null) {
            if (m.result != types.voidType && m.result != types.error) {
                error(span, "« ${name} » doit renvoyer un « ${typeName(m.result)} ».\nSolution : écris « return valeur; ».");
            }
            return null;
        }
        let v = checker.checkValue(source);
        if (m.decl.isTest) {
            error(v.span, "Un test ne renvoie pas de valeur.\nSolution : pour vérifier une condition, écris « check(...) ».");
        } else if (m.result == types.voidType) {
            error(v.span, "« ${name} » ne dit pas qu'elle renvoie une valeur.\nSolution : écris « method(TYPE) ${name}(...) ».");
        } else {
            checker.coerceOrError(v, m.result, "la valeur renvoyée");
        }
        return v;
    }
}

// Un canal entre des tâches : voir runtime/tasks.gp.
private method(bool) isChannel(type: Type) {
    let symbol = type.symbol;
    return symbol != null && symbol.module.isLibrary && symbol.name() == "Channel";
}

// Le champ désigné par this.champ ou champ, ou null.
private method(FieldSymbol?) fieldOfThis(v: Value) {
    return if (v.kind is Field(base, field) && isThis(base)) field else null;
}

// Le type des valeurs d'un dictionnaire, si v est l'une de ses entrées : d[k].
private method(Type?) valueOfEntry(v: Value) {
    return if (v.kind is Index(base, index) && base.type.shape is Map(value, key)) value else null;
}

// Pour un champ : l'endroit où son nom est écrit, et l'expression qui donne son objet.
private method(Span) targetNameSpan(e: Expr) {
    return if (e.kind is Field(base, name)) name.span else e.span;
}

private method(Expr) baseOf(e: Expr) {
    return match (e.kind) { Field(base, _) => base; Index(base, _) => base; else => e; };
}

private method(bool) isAlwaysTrue(condition: Value?) {
    if (condition == null) { return true; }
    return condition.kind is Boolean(value) && value;
}
