// Les instructions : blocs, déclarations, affectations, boucles, match. Sait aussi où l'exécution s'arrête.
import ast;
import checker;
import conversions;
import flow;
import source;
import type;
import typed;

private class Loop {
    var hasBreak: bool = false;
}

// Vérifie le corps d'une méthode ou d'une fonction x => { ... }.
class Statements {
    let checker: Checker;
    let flow: Flow;
    let types: Types;
    var loop: Loop? = null;     // la boucle qui entoure l'instruction, dans ce corps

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
                checker.program.here.module.source.warning(s.span, "ce code ne sera jamais exécuté");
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

    method(TypedStmt) check(s: Stmt, start: int) {
        let span = s.span;
        match (s.kind) {
            Let(name, binding, type, value) => return done(span, checkLet(name, binding, type, value, start));
            Assign(target, op, value) => return done(span, checkAssign(span, target, op, value));
            Evaluate(value) => {
                let v = checker.check(value);
                if (!isCall(v) && v.type != types.error) {
                    error(v.span, "cette expression n'a aucun effet${checker.callHint(v)}");
                }
                return done(span, TypedStmtKind.Evaluate(v));
            }
            Nested(block) => {
                let body = check(block);
                return TypedStmt { span: span, kind: TypedStmtKind.Nested(body), ends: body.ends };
            }
            If(condition, body, otherwise) => return checkIf(span, condition, body, otherwise);
            While(condition, body) => return checkLoop(s, null, condition, null, body);
            For(first, condition, step, body) => return checkLoop(s, first, condition, step, body);
            ForEach(name, second, values, body) => return checkForEach(span, name, second, values, body);
            Match(choice) => {
                let typed = checkMatch(choice);
                return TypedStmt { span: span, kind: TypedStmtKind.Match(typed), ends: typed.ends };
            }
            Return(value) => {
                return TypedStmt { span: span, kind: TypedStmtKind.Return(checkReturn(span, value)), ends: true };
            }
            Break => {
                let current = loop;
                if (current != null) { current.hasBreak = true; } else { error(span, "« break » hors d'une boucle"); }
                return TypedStmt { span: span, kind: TypedStmtKind.Break, ends: true };
            }
            Continue => {
                if (loop == null) { error(span, "« continue » hors d'une boucle"); }
                return TypedStmt { span: span, kind: TypedStmtKind.Continue, ends: true };
            }
        }
    }

    method(TypedStmt) done(span: Span, kind: TypedStmtKind) {
        return TypedStmt { span: span, kind: kind, ends: false };
    }

    // --- Déclarations ---

    method(TypedStmtKind) checkLet(name: Name, binding: Binding, written: TypeRef?, source: Expr?, start: int) {
        let isWeak = binding == Binding.WeakLet || binding == Binding.WeakVar;
        var type = if (written != null) checker.program.resolve(written, false) else null;
        var value: Value? = null;
        var isNonnull = false;
        let outer = checker.letName;
        checker.letName = name.text;
        if (source != null) {
            let v = checker.checkValue(source);
            value = v;
            isNonnull = !mayBeNull(v);
            if (type != null) { checker.coerceOrError(v, type, "variable « ${name.text} »"); }
            else { type = guessType(name, v, isWeak); }
        } else {
            error(name.span, "« ${name.text} » doit recevoir une valeur initiale");
        }
        checker.letName = outer;
        let known = if (type != null) type else types.error;
        checker.program.checkWeak(name.span, binding, known);
        let variable = flow.add(name, known, start);
        variable.isVar = binding == Binding.Var || binding == Binding.WeakVar;
        variable.isWeak = isWeak;
        variable.isNonnull = isNonnull && isNullable(known) && !isWeak;
        return TypedStmtKind.Let(variable, value);
    }

    // Le type d'une variable déclarée sans type : celui de sa valeur.
    method(Type) guessType(name: Name, v: Value, isWeak: bool) {
        let shown = if (v.type == types.untypedType) untypedValue(v) else v;
        let type = shown.type;
        if (type == types.nullType) {
            error(name.span, "impossible de deviner le type de « ${name.text} » à partir de null ; précisez-le : "
                + "${name.text}: Type? = null");
            return types.error;
        }
        if (type == types.lambdaType) {
            error(shown.span, checker.whyPending(shown));
            return types.error;
        }
        if (type == types.untypedType) {
            error(name.span, "impossible de deviner le type des éléments de « ${name.text} » ; précisez-le : "
                + "${name.text}: type[] = ..., ou type[clé] pour un dictionnaire");
            return types.error;
        }
        let result = if (isWeak && isClass(type)) types.nullable(type) else type;
        checker.coerce(v, result);
        return result;
    }

    // --- Affectations ---

    method(TypedStmtKind) checkAssign(span: Span, targetExpr: Expr, op: Op?, source: Expr) {
        if (op == null) { flow.initTarget = targetExpr; }
        let target = checker.checkValue(targetExpr);
        flow.initTarget = null;
        // « = » accepte tout le type déclaré, même si un test a prouvé que la variable n'est pas null ici.
        // « += » modifie au contraire la valeur non null.
        if (op == null) { flow.widen(target); }
        // Champ de l'objet en construction : this.champ = valeur, ou champ = valeur.
        let own = if (op == null && flow.inConstructor()) fieldOfThis(target) else null;
        flow.storedValue = if (own != null) source else null;
        flow.storedField = if (own != null) own.index else 0;
        let value = checker.checkValue(source);
        let result = TypedStmtKind.Assign(target, op, value);

        let stored = if (target.type != types.error) valueOfEntry(target) else null;
        if (stored != null) {
            if (op != null) {
                let text = opText(op);
                error(span, "« ${text}= » : cette clé peut être absente ; écrivez d[clé] = d.get(clé, valeur) ${text} "
                    + "...");
                return result;
            }
            target.type = stored; // lire donne T?, mais on range un T
        }
        let isWritable = if (own != null && !own.isVar()) checkFieldInit(own, targetNameSpan(targetExpr))
            else checkWritable(target, targetExpr);
        if (own != null) {
            flow.isSet[own.index] = true;
            flow.mayBeSet[own.index] = true;
        }
        let type = target.type;
        if (!isWritable || type == types.error) { return result; }
        let isNonnull = !mayBeNull(value);
        if (op != null) {
            let isValid = if (isNumeric(type)) op != Op.Modulo || type == types.intType
                else type == types.stringType && op == Op.Add;
            if (!isValid) {
                error(span, "« ${opText(op)}= » ne s'applique pas à « ${typeName(type)} »");
                return result;
            }
            if ((op == Op.Divide || op == Op.Modulo) && type == types.intType) { checker.checkDivision(value); }
            if (op == Op.Add && type == types.stringType && value.type == types.charType) { return result; } // += 'c'
        }
        checker.coerceOrError(value, type, "affectation");
        let variable = localOf(target);
        if (variable != null) {
            variable.assignCount++;
            if (variable.owner != flow.lambda) { variable.writtenByLambda = true; }
            if (op == null) { variable.isNonnull = isNullable(type) && isNonnull && !variable.isWeak; }
        }
        return result;
    }

    // Dans un constructeur, un champ « let » sans valeur par défaut reçoit sa valeur une seule fois.
    method(bool) checkFieldInit(field: FieldSymbol, span: Span) {
        let name = field.decl.name.text;
        if (field.decl.value != null) {
            error(span, "le champ « ${name} » a déjà une valeur par défaut et est déclaré avec « let »");
        } else if (loop != null) {
            error(span, "le champ « ${name} », déclaré avec « let », ne peut pas être affecté dans une boucle");
        } else if (flow.mayBeSet[field.index]) {
            error(span, "le champ « ${name} », déclaré avec « let », a peut-être déjà reçu une valeur");
        } else {
            return true;
        }
        return false;
    }

    // Vérifie que l'on a le droit d'écrire dans `target`, écrite `source` dans le programme.
    method(bool) checkWritable(target: Value, source: Expr) {
        match (target.kind) {
            Index(base, index) => { // comme un objet, le tableau est partagé
                if (base.type != types.stringType) { return true; }
                error(target.span, "les chaînes ne sont pas modifiables ; construisez-en une nouvelle");
            }
            Local(variable) => return checkVariableWritable(target.span, variable);
            Field(base, field) => {
                let owner = underlying(base.type).symbol!;
                let name = field.decl.name;
                if (!field.isVar()) {
                    error(targetNameSpan(source), "le champ « ${name.text} » est déclaré avec « let » et n'est pas "
                        + "modifiable");
                    owner.module.source.note(name.span, "déclaré ici");
                    return false;
                }
                if (owner.isClass()) { return true; } // l'objet est partagé, sa variable peut être « let »
                return checkWritable(base, baseOf(source));
            }
            else => {
                if (target.type == types.error) { return false; } // déjà signalé
                match (target.kind) {
                    Invalid => {}
                    Length => error(target.span, "la longueur n'est pas modifiable directement");
                    Unwrap => error(target.span, "« ! » donne ici une copie ; rangez-la dans une « var », modifiez-la, "
                        + "puis réaffectez-la");
                    Call, Builtin, Apply => error(target.span, "affectation dans une copie temporaire ; stockez d'abord "
                        + "le résultat dans une « var »");
                    else => error(target.span, "on ne peut pas affecter une valeur à cette expression");
                }
            }
        }
        return false;
    }

    method(bool) checkVariableWritable(span: Span, variable: Variable) {
        if (variable.isVar) { return true; }
        let name = variable.name;
        let owner = flow.owner;
        if (variable.isParam && owner != null && owner.findField(name) != null) {
            error(span, "« ${name} » désigne ici le paramètre ; pour modifier le champ, écrivez this.${name}");
        } else if (variable.isBinding) {
            error(span, "« ${name} » vient d'un motif et n'est pas modifiable");
        } else if (variable.isParam) {
            error(span, "le paramètre « ${name} » n'est pas modifiable ; copiez-le dans une « var »");
        } else {
            error(span, "« ${name} » est déclarée avec « let » et n'est pas modifiable");
        }
        note(variable.span, "déclarée ici");
        return false;
    }

    // --- Choix ---

    method(TypedStmt) checkIf(span: Span, condition: Expr, body: Block, otherwise: Stmt?) {
        let test = checker.checkCondition(condition);
        let before = flow.save();
        flow.assume(test, true);
        let first = check(body);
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
        let value = checker.checkValue(choice.value);
        let result = TypedChoice { span: choice.span, value: value };
        var type = value.type;
        let isValid = match (underlying(type).shape) { Enum, Int, Char, String, Bool, Error => true; else => false; };
        if (!isValid) {
            error(value.span, "« match » examine un enum, int, char, string ou bool, pas « ${typeName(type)} »");
            type = types.error;
        }
        let symbol = underlying(type).symbol;
        // Une case par cas d'enum, ou deux pour false et true ; puis null.
        let covered = if (symbol != null) symbol.cases.map(c => false) else [false, false];
        var isNullCovered = false;
        var hasElse = false;
        var after: Snapshot? = null;
        let variable = localOf(value);
        let subject = if (variable != null && isNullable(type) && !variable.isWeak) variable else null;
        let before = flow.save();
        for (let arm in choice.arms) {
            let start = flow.scope.length;
            let hadNull = isNullCovered;
            if (hasElse) { error(arm.span, "« else » doit être le dernier cas du « match »"); }
            if (arm.isElse) { hasElse = true; }
            let patterns: TypedPattern[] = [];
            for (let p in arm.patterns) {
                let isNull = match (p.kind) { Null => true; else => false; };
                patterns.push(checkPattern(choice, arm, p, type, covered, isNullCovered, start));
                if (isNull && type != types.error) { isNullCovered = true; }
            }
            flow.restore(before);
            // Une variable T? n'est pas null dans un cas qui ne traite pas null.
            if (subject != null && (if (arm.isElse) isNullCovered else isNullCovered == hadNull)) {
                subject.isNonnull = true;
            }
            var body: TypedStmt? = null;
            let armValue = arm.value;
            let armBody = arm.body;
            if (armValue != null) {
                result.values.push(checker.checkValue(armValue));
                result.ends = false;
            } else if (armBody != null) {
                let isLet = match (armBody.kind) { Let => true; else => false; };
                if (isLet) {
                    error(armBody.span, "une variable déclarée ici ne servirait à rien ; entourez le cas d'accolades");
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
            result.arms.push(TypedArm { span: arm.span, isElse: arm.isElse, patterns: patterns, body: body });
            flow.close(start);
        }
        flow.restore(if (after != null) after else before);
        if (type != types.error) { checkExhaustive(choice, type, covered, isNullCovered, hasElse); }
        if (choice.arms.length == 0) { result.ends = false; }
        return result;
    }

    // Vérifie un motif, note ce qu'il couvre et déclare les noms qu'il donne.
    method(TypedPattern) checkPattern(choice: Choice, arm: Arm, p: Pattern, type: Type, covered: bool[],
            isNullCovered: bool, start: int) {
        let isKnown = type != types.error;
        let base = underlying(type);
        var result = TypedPattern { span: p.span, kind: TypedPatternKind.Invalid };
        var isRepeated = false;
        match (p.kind) {
            Null => {
                result.kind = TypedPatternKind.Null;
                if (isKnown && !isNullable(type)) {
                    error(p.span, "une valeur de type « ${typeName(type)} » n'est jamais null");
                }
                isRepeated = isNullCovered;
            }
            Case(owner, name, bindings) => {
                let which = if (isKnown) findCase(p.span, base, owner, name) else null;
                if (which != null) {
                    let expected = which.fields.length;
                    if (bindings != null && expected == 0) {
                        error(p.span, "« ${name} » ne transporte pas de données");
                    } else if (bindings != null && bindings.length != expected) {
                        let count = bindings.length;
                        error(p.span, "« ${caseText(which)} » transporte ${expected} valeur${plural(expected)}, ${count} "
                            + "nom${plural(count)} donné${plural(count)} ; « _ » ignore une valeur");
                    }
                    let index = base.symbol!.cases.indexOf(which)!;
                    isRepeated = covered[index];
                    covered[index] = true;
                }
                if (isRepeated) { error(p.span, "ce cas est déjà traité plus haut"); }
                let names = if (bindings != null) bindings else [];
                if (bindings != null && arm.patterns.length > 1) {
                    error(p.span, "un cas qui nomme ses données doit être seul avant « => »");
                }
                let bound = bind(which, names, start);
                if (which != null) { result.kind = TypedPatternKind.Case(which, bound); }
                return result;
            }
            Value(literal) => {
                let isConstant = match (literal.kind) {
                    Integer, Character, Text, Boolean => true;
                    else => false;
                };
                if (isKnown && !isConstant) {
                    error(p.span, "un motif doit être un cas d'enum, une valeur constante, null ou « else »");
                } else if (isKnown) {
                    let v = checker.check(literal);
                    result.kind = TypedPatternKind.Value(v);
                    if (v.type != base) {
                        error(p.span, "ce motif est de type « ${typeName(v.type)} », mais la valeur examinée est de "
                            + "type « ${typeName(base)} »");
                    } else {
                        match (literal.kind) {
                            Boolean(value) => {
                                let index = if (value) 1 else 0;
                                isRepeated = covered[index];
                                covered[index] = true;
                            }
                            else => {}
                        }
                    }
                }
                if (!isRepeated) { isRepeated = isLiteralRepeated(choice, p, literal); }
            }
        }
        if (isRepeated) { error(p.span, "ce cas est déjà traité plus haut"); }
        return result;
    }

    // Le cas d'enum désigné par un motif, ou null après un message.
    method(CaseSymbol?) findCase(span: Span, type: Type, owner: string?, name: string) {
        let symbol = type.symbol;
        if (symbol == null) {
            error(span, "un motif sur « ${typeName(type)} » doit être une valeur constante, pas un nom");
            return null;
        }
        let which = if (owner == null || owner == symbol.name()) symbol.findCase(name) else null;
        if (which == null) {
            let text = if (owner != null) "${owner}.${name}" else name;
            error(span, "l'enum « ${symbol.name()} » n'a pas de cas « ${text} »");
        }
        return which;
    }

    // Déclare les noms donnés aux données d'un cas.
    method(BoundName[]) bind(which: CaseSymbol?, names: Name[], start: int) {
        let result: BoundName[] = [];
        for (var i = 0; i < names.length; i++) {
            var variable: Variable? = null;
            if (names[i].text != "_") {
                let isKnown = which != null && i < which.fields.length;
                let added = flow.add(names[i], if (isKnown) which!.fields[i].type else types.error, start);
                added.isBinding = true;
                variable = added;
            }
            result.push(BoundName { span: names[i].span, variable: variable });
        }
        return result;
    }

    // Cette constante est-elle déjà écrite plus haut dans le match ?
    method(bool) isLiteralRepeated(choice: Choice, p: Pattern, literal: Expr) {
        for (let arm in choice.arms) {
            for (let other in arm.patterns) {
                if (other.span.start == p.span.start) { return false; } // on est arrivé à ce motif
                match (other.kind) {
                    Value(value) => { if (sameLiteral(value, literal)) { return true; } }
                    else => {}
                }
            }
        }
        return false;
    }

    // Tous les cas doivent être traités : c'est ce qui permet au générateur de traduire le dernier cas par un simple
    // « sinon ».
    method checkExhaustive(choice: Choice, type: Type, covered: bool[], isNullCovered: bool, hasElse: bool) {
        let symbol = underlying(type).symbol;
        let isOpen = symbol == null && underlying(type) != types.boolType; // trop de valeurs pour les énumérer
        let missing: string[] = [];
        if (isNullable(type) && !isNullCovered) { missing.push("null"); }
        for (var i = 0; i < covered.length && !isOpen; i++) {
            if (covered[i]) { continue; }
            missing.push(if (symbol != null) symbol.cases[i].name.text else if (i == 1) "true" else "false");
        }
        if (hasElse) {
            let last = choice.arms[choice.arms.length - 1];
            if (missing.length == 0 && !isOpen && last.isElse) {
                checker.program.here.module.source.warning(last.span,
                    "« else » est inutile : tous les cas sont déjà traités");
            }
        } else if (isOpen) {
            error(choice.span, "un « match » sur « ${typeName(type)} » doit se terminer par « else »");
        } else if (missing.length > 0) {
            error(choice.span, "ce « match » ne traite pas : ${missing.join(", ")}");
        }
    }

    // --- Boucles ---

    // while (condition) { } et for (début; condition; pas) { }
    method(TypedStmt) checkLoop(s: Stmt, first: Stmt?, condition: Expr?, step: Stmt?, body: Block) {
        let start = flow.scope.length;
        let firstRead = flow.narrowed.length;
        let begin = if (first != null) check(first, start) else null;
        if (step != null) { flow.forgetAssigned(step); }
        flow.forgetAssigned(body);
        let entry = flow.save();
        let test = if (condition != null) checker.checkCondition(condition) else null;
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
            let isLet = match (step.kind) { Let => true; else => false; };
            if (isLet) { error(step.span, "le pas d'un « for » ne peut pas déclarer de variable"); }
            else { next = check(step); }
        }
        flow.restore(entry);
        flow.checkNarrowedInLoop(firstRead, start);
        if (test != null && !current.hasBreak) { flow.assume(test, false); }
        flow.close(start);
        let isWhile = match (s.kind) { While => true; else => false; };
        return TypedStmt {
            span: s.span,
            kind: if (isWhile) TypedStmtKind.While(test!, block) else TypedStmtKind.For(begin, test, next, block),
            ends: isAlwaysTrue(test) && !current.hasBreak
        };
    }

    method(TypedStmt) checkForEach(span: Span, name: Name, second: Name?, source: Expr, body: Block) {
        let start = flow.scope.length;
        let values = checker.checkValue(source);
        let type = values.type;
        let isMap = match (type.shape) { Map => true; else => false; };
        let element = match (type.shape) {
            Map(value, key) => key;
            List(element) => element;
            String => types.charType;
            else => types.error;
        };
        let paired = match (type.shape) { Map(value, key) => value; else => types.error; };
        if (element == types.error && type != types.error) {
            error(values.span, "« for ... in » parcourt un tableau, un dictionnaire ou une chaîne, pas une valeur de "
                + "type « ${typeName(type)} »");
        } else if (second != null && !isMap && type != types.error) {
            error(second.span, "seul un dictionnaire se parcourt avec deux variables, pas « ${typeName(type)} »");
        }
        flow.forgetAssigned(body);
        let entry = flow.save();
        let firstRead = flow.narrowed.length;
        let variable = flow.add(name, element, start);
        let other = if (second != null) flow.add(second, paired, start) else null;
        let outer = loop;
        loop = Loop { };
        let block = check(body);
        loop = outer;
        flow.close(start);
        flow.restore(entry);
        flow.checkNarrowedInLoop(firstRead, start);
        return done(span, TypedStmtKind.ForEach(variable, other, values, block));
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
            if (source != null) { error(source.span, "un constructeur ne renvoie pas de valeur"); }
            checker.checkConstructorExit(span);
            return null;
        }
        if (source == null) {
            if (m.result != types.voidType && m.result != types.error) {
                error(span, "« ${name} » doit renvoyer une valeur de type « ${typeName(m.result)} »");
            }
            return null;
        }
        let v = checker.checkValue(source);
        if (m.result == types.voidType) {
            error(v.span, "« ${name} » ne déclare aucun type de retour ; écrivez method(TYPE) ${name}(...)");
        } else {
            checker.coerceOrError(v, m.result, "valeur renvoyée");
        }
        return v;
    }
}

// Le champ désigné par this.champ ou champ, ou null.
private method(FieldSymbol?) fieldOfThis(v: Value) {
    return match (v.kind) {
        Field(base, field) => if (match (base.kind) { This => true; else => false; }) field else null;
        else => null;
    };
}

// Le type des valeurs d'un dictionnaire, si v est l'une de ses entrées : d[k].
private method(Type?) valueOfEntry(v: Value) {
    return match (v.kind) {
        Index(base, index) => match (base.type.shape) { Map(value, key) => value; else => null; };
        else => null;
    };
}

// Pour un champ : l'endroit où son nom est écrit, et l'expression qui donne son objet.
private method(Span) targetNameSpan(e: Expr) {
    return match (e.kind) { Field(base, name) => name.span; else => e.span; };
}

private method(Expr) baseOf(e: Expr) { return match (e.kind) { Field(base, name) => base; else => e; }; }

private method(bool) isAlwaysTrue(condition: Value?) {
    if (condition == null) { return true; }
    return match (condition.kind) { Boolean(value) => value; else => false; };
}

private method(bool) sameLiteral(a: Expr, b: Expr) {
    return match (a.kind) {
        Integer(x) => match (b.kind) { Integer(y) => x == y; else => false; };
        Character(x) => match (b.kind) { Character(y) => x == y; else => false; };
        Text(x) => match (b.kind) { Text(y) => x == y; else => false; };
        else => false;
    };
}
