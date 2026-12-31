// Les appels : surcharges, constructeurs, et méthodes intégrées de println à liste.map(x => ...).
import added;
import ast;
import carried;
import changes;
import checker;
import conversions;
import declarations;
import externs;
import generics;
import habits;
import json_types;
import rows;
import source;
import type;
import typed;

// Ces méthodes n'existent que dans ce que le langage fournit, qui les explique : runtime/tasks.gp et runtime/json.gp.
private let RAW: string[9] = ["gp_give", "gp_take", "gp_send", "gp_receive", "gp_next", "gp_read_json", "gp_write_json", "gp_json_message", "gp_panic"];

class Calls {
    let checker: Checker;
    var usesTypes: bool = false;    // les types écrits après le nom, comme dans premier<int>(t), ont servi

    method error(span: Span, message: string) { checker.error(span, message); }

    method(Value) check(span: Span, receiver: Expr?, name: Name, list: Expr[]) {
        let isWrap = receiver == null && name.text == WRAP && !checker.program.here.defines(WRAP);
        if (isWrap) { checker.wraps++; }
        let v = checkAny(span, receiver, name, list);
        if (isWrap) { checker.wraps--; }
        if (name.types != null && !usesTypes && v.type != checker.types.error) { refuseTypes(name); }
        return v;
    }

    method refuseTypes(name: Name) { error(name.span, "« ${name.text} » n'attend aucun type entre « < » et « > »."); }

    method(Value) checkAny(span: Span, receiver: Expr?, name: Name, list: Expr[]) {
        if (receiver == null) { checker.observe(name.span, checker.types.error); }
        if (receiver == null && name.text == "super") {
            error(name.span, "« super(...) » ne donne pas de valeur.\nSolution : écris-le seul sur sa ligne, dans un constructeur.");
            return checker.invalid(span, checker.checkAll(list));
        }
        let isSuper = receiver != null && receiver.kind is Super;
        if (isSuper) { return callSuper(span, receiver!.span, name, checker.checkAll(list)); }
        let owner = if (receiver != null) checker.typeNamed(receiver) else null;
        if (owner != null) { return callMember(span, receiver!, owner, name, checker.checkAll(list)); }
        let from = if (receiver != null) checker.importIn(receiver) else null;
        if (from != null) { // cartes.trace(1)
            let full = Name { text: "${from}.${name.text}", span: join(receiver!.span, name.span), types: name.types };
            return callOn(span, null, full, list);
        }
        return callOn(span, if (receiver != null) checker.checkKnown(receiver) else null, name, list);
    }

    // super.nom(valeurs) : la méthode de la classe parente, même si celle-ci la remplace.
    method(Value) callSuper(span: Span, at: Span, name: Name, args: Value[]) {
        let owner = checker.flow.owner;
        if (checker.flow.self != null && checker.program.home == null) {
            error(at, "« super » ne s'écrit que dans la classe elle-même.\nSolution : une méthode que tu lui ajoutes appelle « ${name.text}(...) ».");
            return checker.invalid(span, args);
        }
        if (owner == null) {
            checker.reportNoObject(at, "super");
            return checker.invalid(span, args);
        }
        checker.readThis(at);
        checker.flow.checkComplete(at);
        let parent = owner.parent;
        if (parent == null) {
            if (owner.decl.parent == null) { error(at, "« ${owner.name()} » n'hérite d'aucune classe : « super » ne désigne rien."); }
            return checker.invalid(span, args);
        }
        if (parent.hasStatic(name.text)) {
            checker.reportStatic(parent, name);
            return checker.invalid(span, args);
        }
        if (!parent.hasMethod(name.text)) {
            if (!checker.isHiddenAbove(parent, name)) { error(name.span, "« ${parent.name()} » n'a pas de méthode « ${name.text} »."); }
            return checker.invalid(span, args);
        }
        let receiver = newValue(at, parent.type, ValueKind.Super);
        let v = resolve(span, name, receiver, checker.visible(parent, parent.callable(), name), args, null);
        if (v.kind is Call(_, target, _) && target.decl.isAbstract) {
            error(name.span, "« ${signature(target)} » est « abstract » dans « ${target.owner!.name()} » : "
                + "il n'y a rien à appeler.");
        }
        return v;
    }

    // Le même appel, une fois son objet analysé.
    method(Value) callOn(span: Span, receiver: Value?, name: Name, list: Expr[]) {
        let callee = functionValue(receiver, name);
        if (callee != null) { return apply(span, callee, checker.checkAll(list)); }
        var object = if (receiver == null && checker.isOwnBuiltin(name.text, list.length)) checker.readThis(name.span) else receiver;
        if (object != null && isRange(underlying(object.type)) && readsRow(name.text)) {     // suite.map(x => ...) lit un tableau de ses valeurs
            if (!checker.checkOwner(object)) { return checker.invalid(span, checker.checkAll(list)); }
            object = arrayOf(object);
        }
        if (object == null && name.text == "random") { return checkRandom(span, name, list); }
        // La fonction donnée à liste.map(x => ...) ne s'analyse qu'avec le type des éléments : voir checkEach.
        let isEach = object != null && takesFunction(object.type, name.text);
        let isTask = object == null && name.text == "start" && isProvided(name.text, list.length);
        let args: Value[] = [];
        for (let e in list) {
            let l = if (isEach || isTask) newLambda(e) else null;
            if (l != null) { l.isTask = isTask || name.text == "parallelMap"; }
            let range = if (object != null && isRow(underlying(object.type)) && takesRange(name.text)) rangeOf(e) else null;
            args.push(if (range != null) checkSteps(range) else if (l == null) checker.checkValue(e) else if (isTask) checker.checkLambda(l)
                else newValue(e.span, checker.types.lambdaType, ValueKind.Lambda(l)));
        }
        return call(span, name, object, args);
    }

    // Type.nom(valeurs) : un cas d'enum ou un membre « static ».
    method(Value) callMember(span: Span, base: Expr, owner: TypeSymbol, name: Name, args: Value[]) {
        let isOpen = checker.isOpen(base, owner);
        if (checker.isUnclear(base)) { return checker.invalid(span); }
        if (owner.isEnum() && !owner.hasStatic(name.text)) { return checker.checkCase(span, owner, name, args, isOpen); }
        if (!checker.isMember(base.span, owner, name)) { return checker.invalid(span); }
        let field = owner.findStatic(name.text);
        if (field != null) { return apply(span, checker.readStatic(owner, field, name, name.span), args); }
        return resolve(span, name, null, checker.visible(owner, owner.methods, name), args, if (isOpen) owner else null);
    }

    // f(x) ou objet.action(x), où f est une variable et action un champ : ce sont des fonctions rangées dans des
    // valeurs, pas des méthodes. Renvoie l'expression qui les donne, ou null.
    method(Value?) functionValue(object: Value?, name: Name) {
        let flow = checker.flow;
        if (object != null) {
            let symbol = underlying(object.type).symbol;
            let field = if (symbol != null && !symbol.hasMethod(name.text)) symbol.findField(name.text) else null;
            if (field == null || !isFunction(field.type)) { return null; }
            var type = checker.types.error;
            if (!checker.sees(symbol!, field)) {
                checker.reportField(symbol!, field, name.span);
            } else if (checker.checkOwner(object)) {
                type = field.type;
            }
            return newValue(join(object.span, name.span), type, ValueKind.Field(object, field));
        }
        let variable = flow.find(name.text);
        let field = if (variable == null) checker.ownField(name.text) else null;
        let own = checker.program.ownStatic(name.text);
        let type = variable?.type ?? field?.type ?? own?.type;
        return if (type != null && isFunction(type)) checker.checkName(null, name.text, name.span) else null;
    }

    // Appel d'une fonction rangée dans une valeur.
    method(Value) apply(span: Span, callee: Value, args: Value[]) {
        let type = underlying(callee.type);
        match (type.shape) {
            Error, Param => return checker.invalid(span);
            Function(params, result) => {
                if (!checker.checkNotNull(callee)) { return checker.invalid(span); }
                if (args.length != params.length) {
                    error(span, "Cette fonction de type « ${typeName(type)} » "
                        + "${awaits(params.length)}, et ${youGive(args.length)}.");
                } else {
                    for (let i, arg in args) {
                        checker.coerceOrError(arg, params[i],
                            if (args.length > 1) "l'argument ${i + 1} de la fonction" else "l'argument de la fonction");
                    }
                }
                return newValue(span, result, ValueKind.Apply(callee, args));
            }
            Lambda => error(callee.span, checker.whyPending(callee));
            else => error(callee.span, "Cette valeur de type « ${typeName(type)} » n'est pas une fonction : on ne peut pas "
                + "l'appeler.");
        }
        return checker.invalid(span);
    }

    // Appel d'une méthode, une fois son objet et ses arguments analysés.
    method(Value) call(span: Span, name: Name, receiver: Value?, args: Value[]) {
        let types = checker.types;
        let flow = checker.flow;
        let program = checker.program;
        if (receiver != null) {
            var type = underlying(receiver.type);
            let extra = Added { program: program };
            if (!isError(type) && !extra.hasOwn(type, name.text)) {
                let added = extra.find(type, name.text);
                let hint = if (added.length == 0) extra.hint(type, name.text) else "";
                if (hint != "") {
                    error(name.span, "« ${typeName(type)} » n'a pas de méthode « ${name.text} ».${hint}");
                    return checker.invalid(span);
                }
                if (added.length > 0) {
                    return if (checker.checkOwner(receiver)) resolve(span, name, receiver, added, args, null) else checker.invalid(span);
                }
            }
            if (isAligning(name.text) && isPlain(type)) { // score.alignRight(5) aligne le texte de ce nombre
                if (!checker.checkOwner(receiver)) { return checker.invalid(span); }
                checker.makeString(receiver);
                type = receiver.type;
            }
            if (type == types.intType && isBitMethod(name.text)) {
                return if (checker.checkOwner(receiver)) callBits(span, receiver, name, args) else checker.invalid(span);
            }
            if (type == types.charType && isCasing(name.text)) {
                if (!checker.checkOwner(receiver)) { return checker.invalid(span); }
                checkCount(name, [], args);
                return newValue(span, type, ValueKind.Builtin(receiver, name.text, args));
            }
            match (type.shape) {
                Error, Param => {
                    return checker.invalid(span, args + [receiver]);
                }
                String, List, Fixed, Map => {
                    if (!checker.checkOwner(receiver)) { return checker.invalid(span); }
                    let result = newValue(span, types.error, ValueKind.Builtin(receiver, name.text, args));
                    match (type.shape) {
                        List(element) => callList(result, receiver, type, element, name, args);
                        Fixed(element, _) => callList(result, receiver, type, element, name, args);
                        Map(value, key) => callMap(result, type, name, args);
                        else => callString(result, receiver, name, args);
                    }
                    return result;
                }
                else => {}
            }
            let symbol = type.symbol;
            let above = if (symbol == null || symbol.hasMethod(name.text) && !symbol.hasStatic(name.text)) null
                else program.staticOwner(symbol, name.text);
            if (above != null) {
                checker.reportStatic(above, name);
                return checker.invalid(span);
            }
            if (symbol == null || !symbol.hasMethod(name.text)) {
                if (checker.isHiddenAbove(symbol, name)) { return checker.invalid(span); }
                let owner = symbol?.name() ?? typeName(type);
                if (isAnyException(type) && textHint(type, name) == "") {
                    error(name.span, reasonAnyException("appeler « ${name.text} »"));
                    return checker.invalid(span);
                }
                error(name.span, "« ${owner} » n'a pas de méthode « ${name.text} »."
                    + "${if (isRange(type)) rangeHint(name.text) else classHint(symbol, name.text)}${textHint(type, name)}");
                return checker.invalid(span);
            }
            if (!checker.checkOwner(receiver)) { return checker.invalid(span); }
            if (isRange(type) && name.text == "last" && args.length == 0) { return callRange(span, receiver, "lastAt", []); }
            return resolve(span, name, receiver, checker.visible(symbol, symbol.callable(), name), args, null);
        }
        let above = program.seenStatic(name.text);
        let owner = flow.owner;
        // Dans une classe qui a sa propre méthode open(), open("page.html") reste celle de Gallop.
        if (!isOutside(name.text, args.length)) {
            if (above != null && above.hasStaticMethod(name.text)) {
                let own = checker.visible(above, above.methods, name);
                return if (whyHidden(name, own, args)) checker.invalid(span) else resolve(span, name, null, own, args, null);
            }
            if (checker.needsObject(name.text, name.span, true)) { return checker.invalid(span); }
            let own = checker.ownMethods(name.text);
            if (own.length > 0) {
                flow.checkComplete(name.span);
                return if (whyHidden(name, own, args)) checker.invalid(span) else resolve(span, name, checker.readThis(name.span), own, args, null);
            }
        }
        if (program.here.module.isLibrary && RAW.contains(name.text)) { return checkRaw(span, name, args); }
        if (name.text == "start" && isProvided(name.text, args.length)) { return startTask(span, name, args); }
        if (isBuiltinName(name.text)) { return callBuiltin(span, name, args); }
        if (program.isAmbiguous(name.text, name.span, true)) { return checker.invalid(span); }
        if (program.here.hasMethod(name.text)) {
            let short = Name { text: shortName(name.text), span: name.span, types: name.types };
            return resolve(span, short, null, program.here.methodsCalled(name.text), args, null);
        }
        let params = if (program.here.defines(name.text)) null else mathParams(name.text);
        if (params != null) { return callMath(span, name, params, args); }
        if (isLent(name.text) && !program.here.defines(name.text)) { return callBuiltin(span, name, args); }
        if (name.text == "date" && !program.here.defines(name.text)) { return checkDate(span, name, args); }
        if (name.text == "check" && !program.here.defines(name.text)) { return checkTest(span, name, args); }

        let bound = program.boundType(name.text);
        if (bound != null && checker.types.error != bound && isError(bound)) { return checker.invalid(span); }
        let type = if (bound != null) bound.symbol else program.here.findType(name.text);
        let variable = flow.find(name.text);
        if (program.here.findConstant(name.text) != null && variable == null) {
            error(name.span, "« ${name.text} » est une constante, pas une méthode.");
        } else if (type != null) {
            if (type.constructors.length > 0) { return create(span, name, type, bound == null, args); }
            error(name.span, if (type.isEnum()) "« ${name.text} » est un enum.\nSolution : écris « ${name.text}.Cas »."
                else if (type.isInterface()) "« ${name.text} » est une interface : elle ne crée pas d'objet.\nSolution : crée un objet d'une classe qui l'implémente."
                else if (type.isForeign()) whyMadeInC(name.text)
                else "« ${name.text} » n'a pas de constructeur.\nSolution : écris ${if (type.module.isLibrary && type.name() == "DateTime") DATE_USAGE else "« ${objectExample(name.text, type)} »"}.");
        } else if (above != null && variable == null) {
            error(name.span, "« ${name.text} » est un champ, pas une méthode.\nSolution : retire les parenthèses.");
        } else if (variable != null) {
            let hint = if (name.types != null) "\nSolution : pour comparer, ajoute des parenthèses, « (a < b) »." else "";
            if (variable.type != checker.types.error) {
                error(name.span, "« ${name.text} » est une variable, pas une méthode.${hint}");
            }
        } else if (checker.isOwnValue(name.text)) {
            error(name.span, "« ${name.text} » n'existe pas encore dans sa propre valeur.${checker.recursionHint()}");
        } else if (!checker.isHiddenHere(name)) {
            var hint = classHint(owner, name.text);
            if (hint == "") { hint = program.suggestCase(name.text); }
            if (hint == "") { hint = mathHint(name.text); }
            if (hint == "") { hint = checkHint(name.text); }
            if (hint == "") { hint = taskHint(name.text); }
            if (hint == "") { hint = Added { program: program }.callHint(name.text); }
            if (hint == "") { hint = callHabit(name.text); }
            error(name.span, "Je ne connais pas la méthode « ${name.text} ».${hint}");
        }
        return checker.invalid(span);
    }

    // P { x: ..., y: ... } : ce qu'il faut lui donner.
    private method(string) objectExample(name: string, type: TypeSymbol) {
        let needed = type.fields.filter(f => f.decl.value == null && !(f.type.shape is Nullable)).map(f => "${f.decl.name.text}: ...");
        let some = if (needed.length > 3) needed.slice(0, 3) + ["..."] else needed;
        return if (some.length == 0) "${name} { }" else "${name} { ${some.join(", ")} }";
    }

    // Pile(10) ou Pile<int>(10). `isNamed` : ce nom est celui du type, et non un T qui le désigne.
    method(Value) create(span: Span, name: Name, type: TypeSymbol, isNamed: bool, args: Value[]) {
        let refs = name.types;
        usesTypes = true;
        let chosen = if (refs != null) checker.program.resolveName(name.text, refs, name.span).symbol else type;
        if (chosen == null || checker.isUnfinished(chosen, name)) { return checker.invalid(span); }
        if (type.name() == "Task" && type.module.isLibrary && !checker.program.here.module.isLibrary) {
            error(name.span, "Je ne connais pas cette façon de lancer une tâche.\nSolution : écris « start(() => ...) ».");
            return checker.invalid(span);
        }
        let own = Name { text: type.name(), span: name.span };
        let open = if (isNamed && refs == null && type.isTemplate()) type else null;
        return resolve(span, own, null, checker.visible(chosen, chosen.constructors, own), args, open);
    }

    // Fin de message pour une méthode absente d'une interface ou d'une classe, mais présente dans une classe plus précise.
    method(string) classHint(symbol: TypeSymbol?, name: string) {
        if (symbol == null) { return ""; }
        let hint = if (symbol.module.isLibrary) memberHint(symbol.name(), name) else "";
        if (hint != "") { return hint; }
        if (!symbol.hasKinds()) { return ""; }
        let owner = checker.program.symbols.find(s => s != symbol && s.isKindOf(symbol) && s.hasMethod(name)) ?? return "";
        return "\nSolution : pour appeler celle de « ${owner.name()} », retrouve d'abord cette classe, « ${checker.isExample(owner.name())} ».";
    }

    // Quand un programme appelle « toString » ou « alignLeft » sur une valeur dont le type ne l'écrit pas.
    method(string) textHint(type: Type, name: Name) {
        if (type == checker.types.charType) {
            return if (name.text == "toBytes") "\nSolution : écris « \"\${...}\".toBytes() »." else casingHint(name.text);
        }
        if (type == checker.types.intType) {
            let known = bitsName(name.text);
            if (known != "") { return "\nSolution : utilise « ${known}() »."; }
        }
        if (isAligning(name.text) && isPrintable(type)) { return "\nSolution : écris « \"\${...}\".${name.text}(...) »."; }
        return if (name.text == "toString" && isPrintable(type)) "\nSolution : utilise « string(...) »." else "";
    }

    // --- Surcharges ---

    // `open` : le type générique dont il faut aussi deviner les types, comme dans Pile(10) ou Pile.vide().
    method(Value) resolve(span: Span, name: Name, receiver: Value?, list: MethodSymbol[], args: Value[], open: TypeSymbol?) {
        let program = checker.program;
        let extra = Added { program: program };
        var named = program.signAll(list.filter(m => m.name() == name.text));
        if (named.length == 0) { return checker.invalid(span); } // toutes « private » : déjà signalé
        if (name.types != null) {
            let partial = partialVersions(named, name, args);
            if (partial.length > 0) { return resolveOpen(span, name, receiver, partial, args, open); }
            named = versionsOf(named, name);
            if (named.length == 0) { return checker.invalid(span); }
            let given = if (receiver != null) underlying(receiver.type) else null;
            let fitting = named.filter(m => m.host == null || extra.fits(m.host!, given!));
            if (fitting.length == 0) {
                error(name.span, "Avec ces types, « ${name.text} » s'ajoute à « ${typeName(named[0].host!)} », pas à « ${typeName(given!)} ».");
                return checker.invalid(span);
            }
            named = fitting;
        }
        // Une méthode ordinaire passe devant une générique, si elle convient.
        let fixed = named.filter(m => open == null && !m.isTemplate());
        if (fixed.length < named.length) {
            if (args.any(a => a.type == checker.types.error)) { return checker.invalid(span); }
            if (!fixed.any(m => accepts(m, args))) { return resolveOpen(span, name, receiver, named, args, open); }
            named = fixed;
        }
        let accepted = extra.nearest(named.filter(m => accepts(m, args)));
        if (args.any(a => a.type == checker.types.error)) { return checker.invalid(span); } // déjà signalé

        if (named.length == 1 && accepted.length == 0) { // une seule candidate : message précis
            let only = named[0];
            if (only.params.length != args.length) {
                error(name.span, "« ${signature(only)} » ${awaits(only.params.length)}, "
                    + "et ${youGive(args.length)}.");
            } else {
                for (let i, arg in args) {
                    checker.coerceOrError(arg, only.params[i],
                        "l'argument « ${only.decl.params[i].name.text} » de « ${name.text} »");
                }
            }
            return newValue(span, only.result, ValueKind.Call(receiver, only, args));
        }

        let best = accepted.find(a => accepted.all(b => b == a || isBetter(a, b, args)));
        if (best != null) {
            for (let i, arg in args) { checker.coerce(arg, best.params[i]); }
            if (receiver != null && best.host != null) { checker.coerce(receiver, best.host!); }
            if (best.decl.header != null) { checkGiven(span, best, args); }
            if (receiver != null && !isObject(underlying(receiver.type))) {
                checker.changes.calls.push(StructCall {
                    name: name, here: program.here, caller: checker.current, receiver: receiver, target: best,
                    lost: lostIn(checker.flow, receiver)
                });
            }
            checker.asked.push(Demand { span: span, target: best });
            return newValue(span, best.result, ValueKind.Call(receiver, best, args));
        }
        for (let i in 0..<accepted.length) { // la même méthode dans deux fichiers
            for (let j in 0..<i) {
                let a = accepted[j];
                let b = accepted[i];
                if (a.module != b.module && sameParams(a, b) && a.host == b.host) {
                    if (a.host != null) { extra.reportTwice(a, b, name.span); return checker.invalid(span); }
                    program.reportAmbiguous(signature(a), name.span, a.module, a.decl.name.span, b.module,
                        b.decl.name.span, [a.module, b.module]);
                    return checker.invalid(span);
                }
            }
        }
        reportCandidates(name, args, accepted, named);
        return checker.invalid(span);
    }

    // Une fonction donnée au C n'y est qu'une adresse, sans place pour les variables qu'elle utiliserait.
    method checkGiven(span: Span, target: MethodSymbol, args: Value[]) {
        for (let i, arg in args) {
            let given = bareOf(arg);
            if (!isFunction(target.params[i]) || isNull(given)) { continue; }
            let l = lambdaOf(given);
            let what = "« ${target.decl.params[i].name.text} » de « ${target.name()} »";
            if (arg.span.start == span.start) { // let f = range; devient x => range(x)
                error(span, "« ${target.name()} » attend une fonction, que le C appellera.\nSolution : appelle-la directement, avec le nom "
                    + "d'une méthode ou « x => ... ».");
            } else if (l == null) {
                error(arg.span, "Le C appelle ${what}, et il lui faut une fonction connue d'avance.\nSolution : écris ici le nom d'une méthode, "
                    + "ou « x => ... ».");
            } else if (l.captures.length > 0 || l.usesThis) {
                let used = if (l.usesThis) "l'objet courant" else if (l.captures[0] == l.bound) "un objet"
                    else "« ${l.captures[0].name} »";
                error(arg.span, "Le C appelle ${what}, et il ne peut pas garder ${used}.\nSolution : passe par un champ "
                    + "« static var » d'une classe.");
            }
        }
    }

    // Aucune surcharge ne convient, ou plusieurs.
    method reportCandidates(name: Name, args: Value[], accepted: MethodSymbol[], named: MethodSymbol[]) {
        let given = args.map(a => checker.literalText(a)).join(", ");
        error(name.span, if (accepted.length > 0)
            "Plusieurs méthodes « ${name.text} » acceptent (${given}), et je ne sais pas laquelle choisir."
                else "Aucune méthode « ${name.text} » n'accepte (${given}).");
        for (let m in if (accepted.length > 0) accepted else named) {
            m.module.source.note(m.decl.name.span, "Possible : ${signature(m)}");
        }
    }

    // query<Score>(sql, 10), pour query<T, V> : les méthodes dont seuls les premiers types sont écrits. Aucune si tous le sont dans une autre
    // qui prend autant d'arguments.
    private method(MethodSymbol[]) partialVersions(named: MethodSymbol[], name: Name, args: Value[]) {
        let count = name.types!.length;
        let possible = named.filter(m => m.isTemplate() && m.args.length >= count);
        let fitting = possible.filter(m => m.params.length == args.length);
        let longer = (if (fitting.length > 0) fitting else possible).filter(m => m.args.length > count);
        return if (fitting.any(m => m.args.length == count) || fitting.length == 0 && longer.length < possible.length) [] else longer;
    }

    // premier<int>(t) : les versions de ces méthodes pour les types écrits après le nom ; aucune après un message.
    method(MethodSymbol[]) versionsOf(named: MethodSymbol[], name: Name) {
        let program = checker.program;
        let generics = Generics { program: program };
        let types = name.types!.map(t => program.resolve(t, false));
        usesTypes = true;
        if (types.contains(program.types.error)) { return []; }
        let found = named.filter(m => m.isTemplate() && m.args.length == types.length);
        if (found.length == 0) { generics.checkCount(name.text, named[0].decl.typeParams, types.length, name.span); }
        let versions: MethodSymbol[] = [];
        for (let m in found) {
            let version = generics.version(m, types, name.span);
            if (version != null) { versions.push(version); }
        }
        return versions;
    }

    // L'appel d'une méthode dont il faut deviner les types.
    method(Value) resolveOpen(span: Span, name: Name, receiver: Value?, named: MethodSymbol[], args: Value[], open: TypeSymbol?) {
        let fitting = named.filter(m => m.params.length == args.length);
        if (named.length == 1 && fitting.length == 0) {
            error(name.span, "« ${signature(named[0])} » ${awaits(named[0].params.length)}, "
                + "et ${youGive(args.length)}.");
            return checker.invalid(span);
        }
        let accepted = if (fitting.length > 1) Added { program: checker.program }.nearest(fitting.filter(m => accepts(m, args))) else fitting;
        if (accepted.length != 1) {
            reportCandidates(name, args, accepted, named);
            return checker.invalid(span);
        }
        let m = accepted[0];
        let params = (open?.args ?? []) + (if (m.isTemplate()) m.args else []);
        let written: Type?[] = [null; params.length];
        if (let types = name.types && m.isTemplate()) {
            usesTypes = true;
            for (let i, t in types) { written[(open?.args?.length ?? 0) + i] = checker.program.resolve(t, false); }
            if (written.contains(checker.types.error)) { return checker.invalid(span); }
        }
        return checker.guess(span, Guess {
            program: checker.program, name: name, owner: open, creation: Creation.Call(receiver, m), params: params,
            written: written, wanted: m.params, values: args, result: m.result
        });
    }

    method(bool) accepts(m: MethodSymbol, args: Value[]) {
        if (m.params.length != args.length) { return false; }
        for (let i, arg in args) { if (conversionCost(arg, m.params[i]) < 0) { return false; } }
        return true;
    }

    // Vrai si `a` convient au moins aussi bien pour chaque argument, et mieux pour au moins un.
    method(bool) isBetter(a: MethodSymbol, b: MethodSymbol, args: Value[]) {
        var isStrict = false;
        for (let i, arg in args) {
            let first = conversionCost(arg, a.params[i]);
            let second = conversionCost(arg, b.params[i]);
            if (first > second) { return false; }
            if (first < second) { isStrict = true; }
        }
        return isStrict;
    }

    // --- Méthodes intégrées : affichage, saisie, fichiers et système ---

    method(Value) callBuiltin(span: Span, name: Name, args: Value[]) {
        let types = checker.types;
        let result = newValue(span, types.error, ValueKind.Builtin(null, name.text, args));
        let isPart = name.text == "readBytes" && args.length > 1;
        let params = if (isPart) BYTES_PART.copy() else systemParams(name.text);
        if (params != null) {
            result.type = match (name.text) {
                "readBytes" => types.nullable(types.list(types.intType));
                "fileSize" => types.nullable(types.intType);
                "fileDate" => types.nullable(checker.program.provided("DateTime").type);
                "readFile", "readInput", "getEnv", "createTempFolder", "fullPath" => types.nullable(types.stringType);
                "readLines", "listFolder", "listAllFiles" => types.nullable(types.list(types.stringType));
                "runProgram" => types.nullable(types.intType);
                "seedRandom", "sleep", "exit" => types.voidType;
                "inside" => types.stringType;
                "clock" => types.doubleType;
                "now" => checker.program.provided("DateTime").type;
                else => types.boolType;
            };
            if (isPart && args.length != params.length) {
                error(name.span, "« readBytes » attend un chemin, puis au besoin un début et un nombre d'octets.\nSolution : écris « readBytes(\"film.mp4\", 0, 12) ».");
                return result;
            }
            if (!checkCount(name, params, args)) { return result; }
            for (let i in 0..<params.length) {
                let type = match (params[i]) {
                    "arguments" => types.list(types.stringType);
                    "nombre", "octets", "code", "début" => types.intType;
                    "tableau" => types.list(types.intType);
                    "secondes" => types.doubleType;
                    "date" => checker.program.provided("DateTime").type;
                    else => types.stringType;
                };
                checker.coerceOrError(args[i], type, "${argumentText(params[i])} de « ${name.text} »");
            }
            if (name.text == "setFileDate" && isDate(args[1].type)) {       // le moteur reçoit des secondes
                let symbol = checker.program.provided("DateTime");
                args[1] = resolve(args[1].span, Name { text: "order", span: name.span }, args[1], symbol.methods, [], null);
            }
            if (name.text == "inside" && args[0].type == types.stringType) { // ce fichier est pris dès maintenant
                let wanted = match (args[0].kind) {
                    Text(value) => wantedFile(value, checker.program.here.module);
                    else => InsideFile { problem: "« inside » attend un texte écrit entre guillemets, sans « \${...} ».\nPourquoi : je prends ce fichier dès que je construis "
                        + "le programme." };
                };
                if (wanted.problem != "") { error(args[0].span, wanted.problem); return result; }
                let texts = [wanted.path, wanted.name].map(t => newValue(args[0].span, types.stringType, ValueKind.Text(t)));
                result.kind = ValueKind.Builtin(null, name.text, texts);
            }
            if (name.text == "sleep" && checker.program.hasTasks()) { // une pause, que cancel() peut interrompre
                result.kind = resolve(span, Name { text: "pause", span: name.span }, null, provided("pause"), args, null).kind;
            }
            return result;
        }
        let isRead = name.text == "readLine"; // le message affiché avant la saisie est facultatif
        result.type = if (isRead) types.nullable(types.stringType) else types.voidType;
        if (isRead && args.length > 1) {
            error(name.span, "« readLine » attend au plus un message, et ${youGive(args.length)}.");
        } else if (args.length > 1 || (args.length == 0 && name.text.endsWith("printf"))) {
            error(name.span, "« ${name.text} » attend une seule valeur, et ${youGive(args.length)}.\nSolution : pour en afficher plusieurs, écris "
                + "« \"\${a} \${b}\" ».");
        } else if (args.length == 1 && checker.checkPrintable(args[0])) {
            checker.makeString(args[0]);
        }
        return result;
    }

    method(bool) checkCount(name: Name, params: string[], args: Value[]) {
        if (args.length == params.length) { return true; }
        error(name.span, "« ${name.text} » ${awaits(params.length)}, et ${youGive(args.length)}.\nSolution : écris « ${name.text}(${params.join(", ")}) ».");
        return false;
    }

    // Les fonctions de calcul. abs, min, max et pow gardent les int ; les autres calculent avec des double.
    method(Value) callMath(span: Span, name: Name, params: string[], args: Value[]) {
        let types = checker.types;
        let result = newValue(span, types.error, ValueKind.Builtin(null, name.text, args));
        let isChoice = name.text is "min" or "max";
        if (isChoice && args.length == 1 && isList(underlying(args[0].type))) {
            error(name.span, "« ${name.text} » compare deux nombres.\nSolution : pour un tableau, écris « tableau.${name.text}() ».");
            return result;
        }
        if (isChoice && args.length > 2) {
            let list = args.map(a => checker.sourceOf(a.span, "...")).join(", ");
            error(name.span, "« ${name.text} » compare deux nombres, et ${youGive(args.length)}.\nSolution : écris « [${list}].${name.text}()! », qui cherche dans un tableau.");
            return result;
        }
        if (!checkCount(name, params, args)) { return result; }
        var isValid = true;
        for (let a in args) { if (!checkNumber(name.text, a)) { isValid = false; } }
        if (!isValid) { return result; }

        let isInt = args.all(a => a.type == types.intType);
        match (name.text) {
            "abs" => result.type = args[0].type;
            WRAP => {
                result.type = types.intType;
                if (!isInt) {
                    error(args[0].span, "« wrap » laisse un calcul sur des « int » aller trop loin, et celui-ci donne un « ${typeName(args[0].type)} ».\nSolution : retire « wrap ».");
                }
            }
            "min", "max" => {
                checker.unifyNumeric(args[0], args[1]);
                result.type = args[0].type;
            }
            "round", "floor", "ceil" => {
                if (isInt) {
                    let isDivision = args[0].kind is Binary(op, _, _) && op == Op.Divide;
                    error(args[0].span, "« ${name.text} » arrondit un nombre à virgule, et ce nombre est déjà un « int »."
                        + (if (isDivision) "\nPourquoi : « / » entre deux int coupe la virgule.\nSolution : écris « double(a) / b »." else ""));
                    return result;
                }
                checker.coerce(args[0], types.doubleType);
                result.type = types.intType;
            }
            else => {
                result.type = if (isInt && name.text == "pow") types.intType else types.doubleType;
                for (let a in args) { checker.coerce(a, result.type); }
                if (isInt && name.text == "pow" && (constantOf(args[1]) ?? 0) < 0) {
                    error(args[1].span, "Avec deux int, « pow » donne un int : l'exposant ne peut pas être négatif.\nSolution : pour un résultat à virgule, "
                        + "écris « pow(2.0, -1) ».");
                }
            }
        }
        return result;
    }

    method(bool) checkNumber(name: string, v: Value) {
        if (isError(v.type) || !checker.checkNotNull(v)) { return false; }
        if (!isNumeric(v.type)) { error(v.span, "« ${name} » attend un nombre, et tu donnes un « ${typeName(v.type)} »."); }
        return isNumeric(v.type);
    }

    // Dans t.pushAll(1..5), la suite devient un tableau de ses valeurs.
    method(Value) checkSteps(range: Range) {
        let types = checker.types;
        let typed = checker.checkRange(range);
        if (!typed.isValid) { return checker.invalid(range.span); }
        let hint = checker.whyEmpty(typed, "pour reculer, ajoute « by -1 »");
        if (hint != null) { checker.program.here.module.source.warning(range.span, "Cette suite ne contient rien.${hint}"); }
        let step = typed.step ?? newValue(range.span, types.intType, ValueKind.Integer(1));
        let isExclusive = newValue(range.span, types.boolType, ValueKind.Boolean(typed.isExclusive));
        return newValue(range.span, types.list(typed.type), ValueKind.Builtin(null, RANGE, [typed.first, typed.last, step, isExclusive]));
    }

    // --- Suites rangées dans une valeur ---
    // Voir runtime/ranges.gp.

    // let r = 0..9;
    method(Value) makeRange(range: Range) {
        let types = checker.types;
        let typed = checker.checkRange(range);
        if (!typed.isValid) { return checker.invalid(range.span); }
        let hint = checker.whyEmpty(typed, "pour reculer, ajoute « by -1 »");
        if (hint != null) { checker.program.here.module.source.warning(range.span, "Cette suite ne contient rien.${hint}"); }
        let step = typed.step ?? newValue(range.span, types.intType, ValueKind.Integer(1));
        let isExclusive = newValue(range.span, types.boolType, ValueKind.Boolean(typed.isExclusive));
        let name = "${typeName(typed.type)}..";
        let symbol = checker.program.symbols.find(s => s.module.isLibrary && s.name() == name);
        if (symbol == null) { return checker.refuse(range.span, "Cette fonction n'attend pas une suite."); }     // le fichier des suites n'a pas servi
        // Une constante se calcule avant que les méthodes soient connues : m_builtins.gp trouvera celle-ci.
        return newValue(range.span, symbol.type, ValueKind.Builtin(null, NEW_RANGE, [typed.first, typed.last, step, isExclusive, placeOf(step.span)]));
    }

    // L'endroit que montre un programme qui s'arrête ici.
    private method(Value) placeOf(span: Span) { return newValue(span, checker.types.stringType, ValueKind.Builtin(null, PLACE, [])); }

    // Une méthode que seul le compilateur appelle, et à qui il dit où il en est.
    method(Value) callRange(span: Span, range: Value, name: string, args: Value[]) {
        let target = range.type.symbol!.methods.find(m => m.name() == name)!;
        return newValue(span, target.result, ValueKind.Call(range, target, args + [placeOf(span)]));
    }

    // Le tableau des valeurs de cette suite.
    method(Value) arrayOf(range: Value) {
        let target = range.type.symbol!.methods.find(m => m.name() == "toArray")!;
        return newValue(range.span, target.result, ValueKind.Call(newValue(range.span, range.type, range.kind), target, []));
    }

    private method(string) rangeHint(name: string) {
        return match (name) {
            "first", "get" => "\nSolution : la première valeur d'une suite r est « r[0] », et la dernière « r.last() ».";
            "copy", "toList", "toValues", "values", "collect", "array" => "\nSolution : utilise « toArray() ».";
            "includes", "has", "isIn" => "\nSolution : utilise « contains(valeur) ».";
            else => if (listMethod(name) != null) "\nPourquoi : une suite ne change pas.\nSolution : « toArray() » en fait un tableau." else "";
        };
    }

    // Ce que pushAll et insertAll ajoutent : un tableau, une suite ou, pour un char[], un texte.
    method checkAdded(v: Value, element: Type, name: string) {
        let types = checker.types;
        if (isError(v.type) || isError(element)) { return; }
        if (isRange(v.type)) {
            let all = arrayOf(v);
            v.kind = all.kind;
            v.type = all.type;
        }
        if (v.type == types.stringType && element == types.charType) {
            let text = newValue(v.span, v.type, v.kind);
            v.kind = ValueKind.Builtin(text, LETTERS, []);
            v.type = types.list(element);
            return;
        }
        if (checker.fitList(v, element)) { return; }
        if (conversionCost(v, element) >= 0) {
            error(v.span, "« ${name} » ajoute tout un tableau.\nSolution : pour une seule valeur, écris « ${if (name == "pushAll") "push(valeur)" else "insert(position, valeur)"} ».");
        } else if (isMap(v.type)) {
            error(v.span, "« ${name} » ajoute un tableau, pas un dictionnaire.\nSolution : donne ses clés, avec « keys() », ou ses valeurs, avec « values() ».");
        } else { checker.coerceOrError(v, types.list(element), "l'argument de « ${name} »"); }
    }

    // push(b), où b est tout un tableau de ces éléments : c'était pushAll(b).
    method checkOne(v: Value, element: Type, name: string, what: string) {
        let isWhole = !isError(v.type) && !isError(element) && isRow(v.type) && conversionCost(v, element) < 0
            && copyCost(v, checker.types.list(element)) >= 0;
        if (isWhole) {
            error(v.span, "« ${name} » ajoute une seule valeur.\nSolution : pour tout un tableau, écris "
                + (if (name == "push") "« pushAll(tableau) »." else "« insertAll(position, tableau) »."));
        } else { checker.coerceOrError(v, element, what); }
    }

    // random(1..6) donne un élément de la suite, random() un nombre à virgule.
    method(Value) checkRandom(span: Span, name: Name, list: Expr[]) {
        if (list.length == 0) { return newValue(span, checker.types.doubleType, ValueKind.Random(null)); }
        let range = if (list.length == 1) rangeOf(list[0]) else null;
        if (range == null && list.length == 1) {
            let v = checker.checkValue(list[0]);
            if (isError(v.type)) { return checker.invalid(span); }
            if (isRange(underlying(v.type))) { return if (checker.checkNotNull(v)) callRange(span, v, "drawn", []) else checker.invalid(span); }
        }
        if (range == null) {
            return checker.refuse(name.span, "« random » attend une suite, ou rien du tout.\nSolution : écris « random(1..6) », ou « random() » pour un "
                + "nombre à virgule entre 0 et 1.");
        }
        if (isDecimal(range.first) || isDecimal(range.last)) {
            return checker.refuse(range.span, "« random » tire dans une suite de nombres entiers.\nSolution : pour un nombre à virgule, écris "
                + "« début + random() * (fin - début) ».");
        }
        let typed = checker.checkRange(range);
        if (!typed.isValid) { return checker.invalid(span); }
        let hint = checker.whyEmpty(typed, "le plus petit s'écrit en premier");
        if (hint != null) { error(range.span, "« random » n'a rien à tirer dans une suite vide.${hint}"); }
        return newValue(span, typed.type, ValueKind.Random(typed));
    }

    // --- Tests ---

    // check(condition) arrête le test si la condition est fausse.
    method(Value) checkTest(span: Span, name: Name, args: Value[]) {
        let types = checker.types;
        let m = checker.current;
        if (m == null || !m.decl.isTest) {
            error(name.span, "« check » ne sert que dans un test.\nSolution : écris « ${TEST_USAGE} ».");
        } else if (args.length != 1) {
            error(name.span, "« check » attend une seule condition, et ${youGive(args.length)}.\nSolution : pour comparer deux "
                + "valeurs, écris « check(a == b) ».");
        } else {
            checker.coerceOrError(args[0], types.boolType, "la condition de « check »");
        }
        return newValue(span, types.voidType, ValueKind.Builtin(null, name.text, args));
    }

    // Le nom de « check » dans d'autres langages.
    method(string) checkHint(name: string) {
        return if (name.startsWith("assert") || name.startsWith("expect")) "\nSolution : dans un test, écris « check(a == b) »." else "";
    }

    // --- Dates ---

    // date(2026, 12, 25), avec l'heure ensuite si l'on veut. Une date impossible, si elle est connue, est une erreur.
    method(Value) checkDate(span: Span, name: Name, args: Value[]) {
        let result = newValue(span, checker.program.provided("DateTime").type, ValueKind.Builtin(null, name.text, args));
        if (!(args.length is 3 or 5 or 6)) {
            error(name.span, "« date » attend une année, un mois et un jour, puis au besoin l'heure.\nSolution : écris ${DATE_USAGE}.");
            return result;
        }
        for (let i, a in args) {
            if (!checker.coerceOrError(a, checker.types.intType, "${DATE_PARTS[i]} de « date »")) { return result; }
        }
        for (let i, a in args) {
            let n = constantOf(a);
            let month = constantOf(args[1]) ?? 1;
            let last = if (i == 2) lengthOfMonth(constantOf(args[0]), month) else DATE_LAST[i];
            let first = if (i < 3) 1 else 0;
            if (n != null && (n < first || n > last)) {
                error(a.span, "Cette date n'existe pas : ${DATE_PARTS[i]} ${n} n'est pas entre ${first} et ${last}.");
                return result;
            }
        }
        return result;
    }

    // Une date se compare et se classe par le nombre de secondes qui la sépare d'un même moment.
    method(Value) orderOf(date: Value) {
        return resolve(date.span, Name { text: "order", span: date.span }, date, date.type.symbol!.methods, [], null);
    }

    // --- Tâches ---
    // Voir runtime/tasks.gp.

    method(MethodSymbol[]) provided(name: string) {
        return checker.program.methods.filter(m => m.module.isLibrary && m.name() == name);
    }

    // start(() => ...), dans une classe dont la méthode start attend un int : on voulait sans doute celle de Gallop. De même pour celle d'un autre fichier.
    private method(bool) whyHidden(name: Name, own: MethodSymbol[], args: Value[]) {
        let program = checker.program;
        if (args.length == 0 || own.length == 0 || own.any(m => m.isTemplate()) || args.any(a => a.type == checker.types.error)) { return false; }
        program.signAll(own);
        if (own.any(m => accepts(m, args))) { return false; }
        var why = "cache celle de Gallop, qui a le même nom.\nSolution : pour te servir des deux, renomme la tienne.";
        if (!isGallops(name.text, args.length)) {
            let hidden = program.signAll(outside(name.text, args.length)).find(m => m.isTemplate() || accepts(m, args)) ?? return false;
            let full = program.here.qualified(hidden.module, name.text);
            why = "cache celle de ${if (hidden.module == program.here.module) "ce fichier" else hidden.module.file}, qui a le même nom.\nSolution : "
                + (if (full == "") "pour te servir des deux, renomme l'une d'elles." else "écris « ${full} ».");
        }
        let place = if (own[0].owner?.isClass() ?? false) " de ta classe" else "";
        error(name.span, "La méthode « ${signature(own[0])} »${place} n'attend pas ${if (args.length == 1) "ce que tu lui donnes" else "ces arguments"}.\n"
            + "Pourquoi : ta méthode « ${name.text} » ${why}");
        return true;
    }

    // Celles de ce nom que l'on voit d'ici sans être dans une classe, et qui attendent autant d'arguments.
    private method(MethodSymbol[]) outside(name: string, count: int) {
        return checker.program.here.methods.filter(m => m.name() == name && m.decl.params.length == count);
    }

    // La classe où l'on est a des méthodes de ce nom, mais aucune n'attend `count` arguments, et une autre, de Gallop ou du projet, si.
    private method(bool) isOutside(name: string, count: int) {
        let type = checker.program.home ?? checker.program.guest;
        let own = checker.program.seenStatic(name);
        let mine = ((type?.callable() ?? []) + (own?.methods ?? [])).filter(m => m.name() == name) + checker.ownMethods(name);
        return mine.length > 0 && !mine.any(m => m.decl.params.length == count) && (isGallops(name, count) || outside(name, count).length > 0);
    }

    // Ce nom, appelé ici avec `count` arguments, est-il celui que le langage fournit ? Le programme peut avoir une méthode du même nom.
    method(bool) isProvided(name: string, count: int) {
        if (!isOutside(name, count) && (checker.program.seenStatic(name) != null || checker.ownMethods(name).length > 0)) { return false; }
        return checker.program.here.methods.any(m => m.module.isLibrary && m.name() == name);
    }

    // Gallop a-t-il une fonction de ce nom, que l'on peut appeler avec ce nombre d'arguments ? Une classe qui a sa propre méthode start() lance encore une
    // tâche par start(() => ...), et une autre, qui a min(), calcule encore min(a, b).
    private method(bool) isGallops(name: string, count: int) {
        if (isBuiltinName(name)) { return true; }
        if (name == "start") { return count == 1 && checker.program.here.methods.any(m => m.module.isLibrary && m.name() == name); }
        return !checker.program.here.defines(name) && mathParams(name)?.length == count;
    }

    // start(() => ...) donne un Task<T> si cette fonction renvoie un T, et un Task si elle ne renvoie rien.
    method(Value) startTask(span: Span, name: Name, args: Value[]) {
        let types = checker.types;
        if (args.any(a => a.type == types.error)) { return checker.invalid(span); }
        let usage = "start(() => ...)";
        if (args.length != 1) {
            error(name.span, "« start » attend une seule fonction, et ${youGive(args.length)}.\nSolution : écris « ${usage} ».");
            return checker.invalid(span);
        }
        let f = args[0];
        let l = lambdaOf(f);
        if (l != null && l.target != null && f.type == types.lambdaType) { // parmi ses surcharges, celle qui n'attend rien
            if (l.candidates.any(m => m.params.length == 0)) { checker.fillTarget(f, l, [], null); }
            if (f.type == types.error) { return checker.invalid(span); }
        }
        let result = if (f.type.shape is Function(params, result) && params.length == 0) result else null;
        if (result == null) {
            let isOpen = l != null && l.target == null && l.params.length == 0;
            if (checker.checkNotNull(f)) {
                error(f.span, if (isOpen) checker.whyPending(f) else if (!isFunction(f.type) && f.type != types.lambdaType)
                    "« start » attend une fonction, et tu donnes un « ${typeName(f.type)} ».\nSolution : écris « ${usage} » pour que ce calcul se fasse dans la tâche."
                        else "La fonction donnée à « start » n'attend aucun argument.\nSolution : donne-les toi-même, « start(() => travail(x)) ».");
            }
            return checker.invalid(span);
        }
        if (l != null) { checkSent(l); }
        let version = if (isVoid(result)) "startVoid" else "start";
        return resolve(span, Name { text: version, span: name.span }, null, provided(version), args, null);
    }

    // Ce que garde cette fonction peut-il passer dans une tâche ?
    method checkSent(l: Lambda) {
        for (let x in l.captures) {
            let type = underlying(x.type);
            let symbol = type.symbol;
            let isWindow = symbol != null && symbol.line().any(s => s.module.isLibrary && s.name() == "Window");
            if (!isWindow && !holdsAddress(type)) { continue; }
            error(l.span, "Une tâche ne peut pas se servir de « ${x.name} ».\nPourquoi : " + (if (isWindow)
                "une fenêtre ne se dessine que dans le programme principal.\nSolution : envoie-lui ce qu'il faut montrer, par exemple dans un Channel."
                else if (type.symbol == null || type.symbol!.isForeign()) "« ${typeName(type)} » vient du C, et reste à la tâche qui l'a créé."
                else "« ${typeName(type)} » contient un objet du C, qui reste à la tâche qui l'a créé."));
        }
    }

    // photos.parallelMap(p => reduis(p))
    method mapTogether(call: Value, receiver: Value, type: Type, element: Type, name: Name, args: Value[]) {
        let list = if (sizeOf(type) == null) receiver
            else newValue(receiver.span, checker.types.list(element), ValueKind.Builtin(receiver, "copy", []));
        let result = checkWork(args[0], element, name.text);
        if (result == checker.types.error) { return; }
        let l = lambdaOf(args[0]);
        let v = resolve(call.span, name, null, provided(name.text), [list, args[0]], null);
        call.type = v.type;
        call.kind = v.kind;
        call.guess = v.guess;
        if (l != null) { checkSent(l); }
    }

    // La fonction donnée à parallelMap. Renvoie le type de ce qu'elle calcule.
    method(Type) checkWork(f: Value, element: Type, name: string) {
        let types = checker.types;
        let usage = "${name}(x => valeur)";
        if (f.type == types.error) { return f.type; }
        let l = lambdaOf(f);
        if (l != null && l.target != null) {
            if (f.type == types.lambdaType) { checker.fillTarget(f, l, [element], null); }
        } else if (l != null) {
            if (l.params.length != 1) {
                error(f.span, "La fonction donnée à « ${name} » reçoit un seul élément.\nSolution : écris « ${usage} ».");
                return types.error;
            }
            let written = l.params[0].type;
            let given = if (written != null) checker.program.resolve(written, false) else element;
            if (given != element) {
                if (given != types.error) {
                    error(l.params[0].name.span, "Les éléments de ce tableau sont de type « ${typeName(element)} », pas « ${typeName(given)} ».");
                }
                return types.error;
            }
            checker.flow.remember(l);
            let type = checker.checkBody(l, [element], null);
            if (type == null) { error(f.span, "Je n'arrive pas à deviner le type que renvoie cette fonction."); }
            if (type == null || type == types.error) { return types.error; }
            f.type = types.function([element], type);
        }
        if (f.type == types.error) { return f.type; }
        let shape = underlying(f.type).shape;
        let result = if (shape is Function(params, result) && params.length == 1 && params[0] == element) result else null;
        if (result == null) {
            error(f.span, if (isFunction(underlying(f.type))) "« ${name} » attend une fonction qui reçoit un « ${typeName(element)} », et tu donnes un « ${typeName(f.type)} »."
                else "« ${name} » attend une fonction à appeler pour chaque élément.\nSolution : écris « ${usage} ».");
            return types.error;
        }
        if (!checker.checkNotNull(f)) { return types.error; }
        if (isVoid(result)) { error(f.span, "Cette fonction ne renvoie rien, et « ${name} » attend une valeur par élément.\nSolution : écris « ${usage} »."); }
        else if (checker.isPending(result)) { error(f.span, "Je n'arrive pas à deviner le type des éléments que donne « ${name} »."); }
        return if (isVoid(result) || checker.isPending(result)) types.error else result;
    }

    // gp_give(objet) et les autres méthodes de RAW, dans ce que le langage fournit.
    method(Value) checkRaw(span: Span, name: Name, args: Value[]) {
        let program = checker.program;
        let types = checker.types;
        let chosen = name.types;
        usesTypes = true;
        let type = if (chosen != null) program.resolve(chosen[0], false) else match (name.text) {
            "gp_write_json" => types.nullable(types.stringType);
            "gp_json_message" => types.stringType;
            "gp_panic" => types.voidType;
            "gp_send", "gp_next" => types.boolType;
            else => program.provided("GpObject").type;
        };
        if (name.text == "gp_read_json") { checkJson(elementOf(type), true); }
        if (name.text == "gp_write_json") { checkJson(args[0].type, false); }
        return newValue(span, type, ValueKind.Builtin(null, name.text, args));
    }

    // Le JSON sait-il représenter ce type ? Sinon, le message montre l'appel de fromJson ou de toJson qui l'a choisi.
    method checkJson(type: Type, isRead: bool) {
        let program = checker.program;
        let why = whyNotJson(type, isRead, program.symbols, []);
        var place = program.request;
        while (place != null && place.module.isLibrary && place.from != null) { place = place.from; }
        if (why == null || place == null) { return; }
        place.module.source.error(place.span, "« ${if (isRead) "fromJson" else "toJson"} » ne sait pas ${if (isRead) "lire" else "écrire"} "
            + "« ${typeName(subjectOf(type))} »${if (why == "") "" else ", dont " + why}.");
    }

    // --- Tableaux ---

    method callList(call: Value, receiver: Value, type: Type, element: Type, name: Name, args: Value[]) {
        let types = checker.types;
        let m = listMethod(name.text);
        if (m == null) {
            let isWhole = args.length > 0 && checker.isArray(args.last());
            let hint = match (name.text) {
                "add", "append", "addLast", "push_back" => if (isWhole) "\nSolution : utilise « pushAll(tableau) »." else "\nSolution : utilise « push(valeur) ».";
                "addAll", "appendAll", "addRange", "extend", "pushRange" => "\nSolution : utilise « pushAll(tableau) ».";
                "concat", "plus" => "\nSolution : écris « a + b » pour un nouveau tableau, ou « a.pushAll(b) » pour l'ajouter au même.";
                "insertAt", "addAt" => "\nSolution : utilise « insert(position, valeur) ».";
                "insertRange", "splice" => "\nSolution : utilise « insertAll(position, tableau) ».";
                "flat", "flatMap", "chain" => "\nSolution : utilise « flatten() ».";
                "remove" => "\nSolution : utilise « removeAt(position) ».";
                "random" => "\nSolution : utilise « pick() ».";
                "decode", "asText", "toUtf8" => if (element == types.intType) "\nSolution : utilise « toText() »." else "";
                "peek", "back", "tail", "getLast", "lastOrNull" => "\nSolution : utilise « last() ».";
                "first", "front", "head", "getFirst" => "\nSolution : écris « [0] ».";
                "readDouble", "getDouble", "toDouble", "floatAt" => if (element == types.intType) "\nSolution : utilise « doubleAt(place, octets) »." else "";
                "readInt", "getInt", "toInt" => if (element == types.intType) "\nSolution : utilise « intAt(place, octets) »." else "";
                else => textHint(type, name);
            };
            error(name.span, "« ${typeName(type)} » n'a pas de méthode « ${name.text} ».${if (hint == "") memberHabit(name.text) else hint}");
            return;
        }
        if (isByteMethod(name.text) && element != types.intType) {
            if (isError(element)) { return; }
            error(name.span, "« ${name.text} » s'applique à des octets, donc à un « int[] », pas à un « ${typeName(type)} ».");
            return;
        }
        if (args.length < m.min || args.length > m.max) {
            let expected = if (m.min != m.max) "1 ou 2 arguments" else count(m.max, "argument");
            error(name.span, "« ${name.text} » attend ${expected}, et ${youGive(args.length)}."
                + "${if (m.usage != "") "\nSolution : écris « ${m.usage} »." else ""}");
            return;
        }
        let what = "l'argument de « ${name.text} »";
        let size = sizeOf(type);
        let isInPlace = match (name.text) { "sort", "sortDown", "sortBy", "sortDownBy", "reverse", "shuffle" => true; else => false; };
        if (size != null && m.isResizing) {
            error(name.span, "« ${name.text} » change la longueur, mais un « ${typeName(type)} » a toujours "
                + "${count(size, "élément")}.\nSolution : utilise un tableau extensible, écrit avec « [] ».");
            return;
        }
        if (size != null && isInPlace) {
            checker.changes.calls.push(StructCall {
                name: name, here: checker.program.here, caller: checker.current, receiver: receiver, target: null,
                lost: lostIn(checker.flow, receiver)
            });
        }
        if (size == null && (m.isResizing || isInPlace) && let table = tableOf(receiver)) {
            error(name.span, "« ${name.text} » modifie le tableau, mais « ${table.label()} » est une constante.");
            table.module.source.note(table.decl.name.span, "Déclarée ici");
            return;
        }
        if (name.text == "parallelMap") {
            mapTogether(call, receiver, type, element, name, args);
            return;
        }
        if (m.takesFunction) {
            callEach(call, type, element, m, args);
            return;
        }
        match (name.text) {
            "push" => {
                call.type = types.voidType;
                checkOne(args[0], element, "push", what);
            }
            "pushAll", "insertAll" => {
                call.type = types.voidType;
                if (args.length > 1) { checker.coerceOrError(args[0], types.intType, "la position de « insertAll »"); }
                checkAdded(args.last(), element, name.text);
            }
            "flatten" => {
                if (isRow(element)) { call.type = types.list(elementOf(element)); }
                else if (!isError(element)) {
                    error(name.span, "« flatten » réunit des tableaux, et les éléments de ce « ${typeName(type)} » n'en sont pas"
                        + (if (element == types.stringType) ".\nSolution : pour assembler des textes, écris « join(\"\") »." else if (isRow(underlying(element))) " tous : certains peuvent être null." else "."));
                }
            }
            "pop", "pick", "last" => call.type = element;
            "sum", "min", "max" => {
                if (isNumeric(element) || isError(element)) {
                    call.type = if (name.text == "sum") element else types.nullable(element);
                } else {
                    error(name.span, "« ${name.text} » ${if (name.text == "sum") "additionne" else "compare"} des nombres, pas "
                        + "des « ${typeName(element)} ».\nSolution : obtiens-les d'abord avec « map(x => ...) ».");
                }
            }
            "copy" => call.type = types.list(element);
            "reverse", "shuffle", "clear" => call.type = types.voidType;
            "toText" => call.type = types.nullable(types.stringType);
            "intAt", "littleIntAt", "pushInt", "pushLittleInt" => {
                let isPush = name.text.startsWith("push");
                call.type = if (isPush) types.voidType else types.intType;
                checker.coerceOrError(args[0], types.intType, "${if (isPush) "le nombre" else "la place"} de « ${name.text} »");
                checker.coerceOrError(args[1], types.intType, "le nombre d'octets de « ${name.text} »");
                let width = constantOf(args[1]);
                if (width != null && (width < 1 || width > 8)) { error(args[1].span, "Un nombre occupe de 1 à 8 octets, pas ${width}."); }
            }
            "doubleAt", "littleDoubleAt", "pushDouble", "pushLittleDouble" => {
                let isPush = name.text.startsWith("push");
                call.type = if (isPush) types.voidType else types.doubleType;
                checker.coerceOrError(args[0], if (isPush) types.doubleType else types.intType,
                    "${if (isPush) "le nombre" else "la place"} de « ${name.text} »");
                checker.coerceOrError(args[1], types.intType, "le nombre d'octets de « ${name.text} »");
                let width = constantOf(args[1]);
                if (width != null && width != 4 && width != 8) { error(args[1].span, "Un « double » occupe 4 ou 8 octets, pas ${width}."); }
            }
            "insert" => {
                call.type = types.voidType;
                checker.coerceOrError(args[0], types.intType, "la position de « insert »");
                checkOne(args[1], element, "insert", "la valeur de « insert »");
            }
            "removeAt", "slice" => {
                call.type = if (name.text == "slice") types.list(element) else element;
                for (let a in args) { checker.coerceOrError(a, types.intType, what); }
            }
            "indexOf", "lastIndexOf", "contains" => {
                call.type = if (name.text == "contains") types.boolType else types.nullable(types.intType);
                let isValueNullable = isNullable(element) && !isObject(underlying(element));
                let obstacle = if (isValueNullable) "" else obstacleIn(element, Use.Compare, []);
                if (obstacle == null) {
                    checker.coerceOrError(args[0], element, what);
                } else {
                    error(name.span, "« ${name.text} » ne sait pas comparer des « ${typeName(element)} »"
                        + "${if (obstacle == "") "" else " : " + obstacle}.\nSolution : utilise « find » ou « any » avec une condition, « x => ... ».");
                }
            }
            "join" => {
                call.type = types.stringType;
                if (element != types.stringType && !isError(element)) {
                    let hint = if (isPrintable(element)) "\nSolution : convertis-les d'abord avec « map(x => string(x)) »." else "";
                    error(name.span, "« join » assemble des textes, pas des « ${typeName(element)} ».${hint}");
                }
                if (args[0].type == types.charType) { checker.makeString(args[0]); }
                checker.coerceOrError(args[0], types.stringType, "le séparateur de « join »");
            }
            else => { // sort ou sortDown
                call.type = types.voidType;
                if (isDate(element)) { // comme sortBy, avec orderOf comme critère
                    let x = Variable { name: "x", span: name.span, type: element, isParam: true, owner: checker.flow.lambda };
                    let each = Lambda { span: name.span, source: null, variables: [x] };
                    each.value = orderOf(checker.flow.read(x, name.span));
                    let criterion = newValue(name.span, types.intType, ValueKind.Lambda(each));
                    call.kind = ValueKind.Builtin(receiver, name.text + "By", [criterion]);
                } else if (!isSortable(element)) {
                    error(name.span, "« ${name.text} » ne sait pas classer des « ${typeName(element)} ».\nSolution : donne un critère, "
                        + "« ${name.text}By(x => ...) ».");
                }
            }
        }
    }

    // filter, map... : les méthodes qui appellent une fonction pour chaque élément.
    method callEach(call: Value, type: Type, element: Type, m: ListMethod, args: Value[]) {
        let types = checker.types;
        let isFree = m.name is "sortBy" or "sortDownBy" or "map"; // les autres attendent une condition
        let result = checkEach(args, element, if (isFree) null else types.boolType, m, isText(type));
        if (result == types.error) { return; }
        let value = lambdaOf(args[0])!.value!;
        match (m.name) {
            "sortBy", "sortDownBy" => {
                call.type = types.voidType;
                if (isDate(result)) {
                    lambdaOf(args[0])!.value = orderOf(value);
                    args[0].type = types.intType;
                } else if (!isSortable(result)) {
                    error(value.span, "Un critère de tri est un nombre, un caractère, un texte ou une date, et tu donnes un "
                        + "« ${typeName(result)} ».");
                }
            }
            "map" => {
                if (checker.isPending(result)) {
                    error(value.span, "Je n'arrive pas à deviner le type des éléments que donne « map ».");
                } else {
                    call.type = mapped(type, result, value.span);
                }
            }
            else => {
                call.type = match (m.name) {
                    "filter" => if (isText(type)) type else types.list(element);
                    "find" => types.nullable(element);
                    else => types.boolType;
                };
                checker.coerceOrError(value, types.boolType, "la condition de « ${m.name} »");
            }
        }
    }

    // map garde la taille d'un tableau de taille fixe.
    method(Type) mapped(type: Type, result: Type, at: Span) {
        let types = checker.types;
        let size = sizeOf(type) ?? return types.list(result);
        let fixed = types.fixed(result, size);
        let written = WrittenType { type: fixed, span: at, source: checker.program.here.module.source };
        return if (checker.program.checkSize(written)) fixed else types.error;
    }

    // Prépare la fonction donnée à filter, map... sous la forme x => expression, que le générateur écrit directement
    // dans une boucle, sans appel. Une fonction rangée ailleurs, ou écrite entre accolades, devient x => f(x), où
    // `bound` est f, évaluée une seule fois. `result` : type attendu, ou null. Renvoie le type de l'expression.
    method(Type) checkEach(args: Value[], element: Type, result: Type?, m: ListMethod, isOnText: bool) {
        let types = checker.types;
        let flow = checker.flow;
        let f = args[0];
        let l = lambdaOf(f);
        if (l != null && l.target == null) {
            if (l.params.length != 1) {
                error(f.span, "La fonction donnée à « ${m.name} » reçoit un seul élément.\nSolution : écris « ${m.usage} ».");
                return types.error;
            }
            let param = l.params[0];
            let written = param.type;
            let given = if (written != null) checker.program.resolve(written, false) else element;
            if (given == types.error) { return given; }
            if (given != element) {
                error(param.name.span, "${if (isOnText) "Les caractères d'un texte" else "Les éléments de ce tableau"} sont "
                    + "de type « ${typeName(element)} », pas « ${typeName(given)} ».");
                return types.error;
            }
            let body = l.body;
            if (body != null) {
                let start = flow.scope.length;
                let firstRead = flow.narrowed.length;
                let x = flow.add(param.name, element, start);
                x.isParam = true;
                l.variables.push(x);
                let around = checker.body;
                checker.body = null;
                checker.isShort = true;
                let value = checker.checkValue(body);
                checker.isShort = false;
                checker.body = around;
                l.value = value;
                flow.close(start);
                flow.checkNarrowedInLoop(firstRead, start); // l'expression est évaluée dans une boucle
                f.type = value.type;
                return f.type;
            }
            flow.remember(l);
            let type = checker.checkBody(l, [element], result);
            if (type == null) { error(f.span, "Je n'arrive pas à deviner le type que renvoie cette fonction."); }
            if (type == null || type == types.error) { return types.error; }
            f.type = types.function([element], type);
        }
        if (f.type == types.error) { return f.type; }

        let x = Variable { name: "x", span: f.span, type: element, isParam: true, owner: flow.lambda };
        let each = Lambda { span: f.span, source: null, variables: [x] };
        var value = f;
        if (l != null && l.target != null) {
            each.bound = l.bound;
            each.boundValue = l.boundValue;
            l.variables = [x];
            value = checker.callTarget(l);
        } else {
            let type = underlying(f.type);
            let takesElement = if (type.shape is Function(params, result)) params.length == 1 && params[0] == element else null;
            if (takesElement == null) {
                error(f.span, "« ${m.name} » attend une fonction à appeler pour chaque élément.\nSolution : écris « ${m.usage} ».");
                return types.error;
            }
            if (!takesElement) {
                error(f.span, "« ${m.name} » attend une fonction qui reçoit un « ${typeName(element)} », et tu donnes un "
                    + "« ${typeName(f.type)} ».");
                return types.error;
            }
            if (!checker.checkNotNull(f)) { return types.error; }
            let bound = Variable { name: "f", span: f.span, type: type, owner: flow.lambda };
            each.bound = bound;
            each.boundValue = f;
            value = apply(f.span, flow.read(bound, f.span), [flow.read(x, f.span)]);
        }
        checker.expectValue(value);
        each.value = value;
        args[0] = newValue(f.span, value.type, ValueKind.Lambda(each));
        return value.type;
    }

    // --- Dictionnaires ---

    method callMap(call: Value, type: Type, name: Name, args: Value[]) {
        let types = checker.types;
        let expected = mapMethodArgs(name.text);
        if (expected < 0) {
            let hint = match (name.text) {
                "push", "put", "add", "set", "insert" => "\nSolution : pour ajouter une valeur, écris « dictionnaire[clé] = valeur ».";
                "pushAll", "putAll", "addAll", "merge", "update", "extend" => "\nSolution : utilise « setAll(autre) ».";
                else => textHint(type, name);
            };
            error(name.span, "« ${typeName(type)} » n'a pas de méthode « ${name.text} ».${if (hint == "") memberHabit(name.text) else hint}");
            return;
        }
        if (type.shape is Map(value, key)) {
            call.type = match (name.text) {
                "get" => value;
                "keys" => types.list(key);
                "values" => types.list(value);
                "copy" => type;
                "clear", "setAll" => types.voidType;
                else => types.boolType;
            };
            if (args.length != expected) {
                let hint = if (name.text == "get") "\nSolution : écris « get(clé, valeur si absente) »." else "";
                error(name.span, "« ${name.text} » ${awaits(expected)}, "
                    + "et ${youGive(args.length)}.${hint}");
                return;
            }
            if (name.text == "setAll") { checker.coerceOrError(args[0], type, "l'argument de « setAll »"); }
            else if (expected > 0) { checker.coerceOrError(args[0], key, "la clé de « ${name.text} »"); }
            if (expected > 1) { checker.coerceOrError(args[1], value, "la valeur par défaut de « get »"); }
        }
    }

    // --- Chaînes ---

    method callString(call: Value, receiver: Value, name: Name, args: Value[]) {
        let types = checker.types;
        let m = stringMethod(name.text);
        if (m == null) {
            let hint = match (name.text) {
                "padLeft", "padStart" => "\nSolution : utilise « alignRight(largeur) ».";
                "padRight", "padEnd" => "\nSolution : utilise « alignLeft(largeur) ».";
                "center" => "\nSolution : utilise « alignCenter(largeur) ».";
                "replaceAll" => "\nSolution : utilise « replace(avant, après) », qui remplace partout.";
                "getBytes", "bytes", "encode" => "\nSolution : utilise « toBytes() ».";
                "fromHex", "parseHex", "hexToInt" => "\nSolution : utilise « toInt(16) ».";
                "chars", "toCharArray", "map", "forEach" => "\nSolution : un texte se parcourt directement, « for (let c in texte) » ou « texte.all(c => ...) ».";
                "slice" => "\nSolution : écris « substring(${if (args.length == 0) "début, fin" else args.map(a => checker.sourceOf(a.span, "...")).join(", ")}) ».";
                else => casingHint(name.text);
            };
            error(name.span, "« string » n'a pas de méthode « ${name.text} ».${if (hint == "") memberHabit(name.text) else hint}");
            return;
        }
        if (isAligning(name.text)) {
            checkAlign(call, name, args);
            return;
        }
        if (m.takesFunction) {
            let each = listMethod(name.text)!;
            if (args.length == 1) { callEach(call, receiver.type, types.charType, each, args); }
            else { error(name.span, "« ${name.text} » attend 1 argument, et ${youGive(args.length)}.\nSolution : écris « ${each.usage} »."); }
            return;
        }
        if (name.text == "toDate" && args.length == 0) {
            let symbol = checker.program.provided("DateTime");
            let parsed = resolve(call.span, Name { text: "parse", span: name.span }, null, symbol.methods, [receiver], null);
            call.type = parsed.type;
            call.kind = parsed.kind;
            return;
        }
        call.type = match (name.text) {
            "substring", "trim", "toUpper", "toLower", "replace", "replaceFirst" => types.stringType;
            "indexOf", "lastIndexOf", "toInt" => types.nullable(types.intType);
            "toDouble" => types.nullable(types.doubleType);
            "split" => types.list(types.stringType);
            "toBytes" => types.list(types.intType);
            "last" => types.charType;
            else => types.boolType;
        };
        if (args.length < m.min || args.length > m.max) {
            let expected = if (name.text == "toInt") "au plus une base, comme dans toInt(16)"
                else if (m.min != m.max) "1 ou 2 arguments" else count(m.max, "argument");
            let usage = if (isReplacing(name.text)) "\nSolution : écris « ${name.text}(avant, après) »." else "";
            error(name.span, "« ${name.text} » attend ${expected}, et ${youGive(args.length)}.${usage}");
            return;
        }
        for (let a in args) {
            if (m.takesText && a.type == types.charType) { checker.makeString(a); }
            checker.coerceOrError(a, if (m.takesText) types.stringType else types.intType,
                if (name.text == "toInt") "la base de « toInt »" else "l'argument de « ${name.text} »");
        }
        let base = if (name.text == "toInt" && args.length == 1) constantOf(args[0]) else null;
        if (base != null && (base < 2 || base > 36)) { error(args[0].span, "« toInt » attend une base de 2 à 36, pas ${base}."); }
    }

    // n.toBinary(), n.toHex(6), n.countBits() et n.lowestBit()
    method(Value) callBits(span: Span, receiver: Value, name: Name, args: Value[]) {
        let types = checker.types;
        let type = if (isBitText(name.text)) types.stringType
            else if (name.text == "lowestBit") types.nullable(types.intType) else types.intType;
        if (!isBitText(name.text)) { checkCount(name, [], args); }
        else if (args.length > 1) {
            error(name.span, "« ${name.text} » attend au plus un nombre de chiffres, et ${youGive(args.length)}.\nSolution : écris « ${name.text}(8) ».");
        } else if (args.length == 1) { checker.coerceOrError(args[0], types.intType, "le nombre de chiffres de « ${name.text} »"); }
        return newValue(span, type, ValueKind.Builtin(receiver, name.text, args));
    }

    method checkAlign(call: Value, name: Name, args: Value[]) {
        let types = checker.types;
        call.type = types.stringType;
        if (args.length != 1 && args.length != 2) {
            error(name.span, "« ${name.text} » attend une largeur, puis au besoin le caractère qui complète.\nSolution : écris "
                + "« ${name.text}(10) » ou « ${name.text}(10, '.') ».");
            return;
        }
        checker.coerceOrError(args[0], types.intType, "la largeur de « ${name.text} »");
        if (args.length == 1) { return; }
        if (args[1].type == types.stringType) {
            error(args[1].span, "« ${name.text} » complète avec un seul caractère, entre apostrophes.\nSolution : écris "
                + "« ${name.text}(10, '.') ».");
        } else {
            checker.coerceOrError(args[1], types.charType, "le caractère qui complète, dans « ${name.text} »");
        }
    }
}

// nom.alignLeft(10) et les autres : la même valeur, complétée jusqu'à cette largeur.
method(bool) isAligning(name: string) { return name is "alignLeft" or "alignRight" or "alignCenter"; }

// Les bits d'un int, en base 2 ou 16, puis ce que l'on peut demander d'autre sur eux.
method(bool) isBitText(name: string) { return name is "toBinary" or "toHex"; }
method(bool) isBitMethod(name: string) { return isBitText(name) || name is "countBits" or "lowestBit"; }

// Leur nom, pour qui les connaît d'un autre langage.
private method(string) bitsName(name: string) {
    return match (name) {
        "toBinaryString", "toBin", "bin", "binary" => "toBinary";
        "toHexString", "toHexadecimal", "hex" => "toHex";
        "bitCount", "popcount", "popCount", "count_ones", "countOnes" => "countBits";
        "trailingZeros", "trailing_zeros", "numberOfTrailingZeros", "firstBit" => "lowestBit";
        else => "";
    };
}

// Ce que l'on fait d'un int[] dont chaque élément est un octet, de 0 à 255.
method(bool) isByteMethod(name: string) {
    return match (name) { "intAt", "littleIntAt", "pushInt", "pushLittleInt", "toText" => true; else => isDecimalBytes(name); };
}

private method(bool) isDecimalBytes(name: string) {
    return match (name) { "doubleAt", "littleDoubleAt", "pushDouble", "pushLittleDouble" => true; else => false; };
}

// "Zoé".toUpper() et 'é'.toUpper()
method(bool) isCasing(name: string) { return name is "toUpper" or "toLower"; }

// Fin de message pour un nom venu d'un autre langage.
private method(string) casingHint(name: string) {
    return match (name) {
        "upper", "uppercase", "toUpperCase", "toUppercase" => "\nSolution : utilise « toUpper() ».";
        "lower", "lowercase", "toLowerCase", "toLowercase" => "\nSolution : utilise « toLower() ».";
        else => "";
    };
}

method(bool) isReplacing(name: string) { return name is "replace" or "replaceFirst"; }

// Les types, en plus de string, dont les valeurs s'alignent sans être d'abord changées en texte.
// Les arguments de date(...), et la plus grande valeur de chacun.
private let DATE_PARTS: string[6] = ["l'année", "le mois", "le jour", "l'heure", "la minute", "la seconde"];
private let DATE_LAST: int[6] = [9999, 12, 31, 23, 59, 59];

private method(int) lengthOfMonth(year: int?, month: int) {
    return match (month) {
        2 => if (year == null || year % 4 == 0 && year % 100 != 0 || year % 400 == 0) 29 else 28;
        4, 6, 9, 11 => 30;
        else => 31;
    };
}

// Une méthode des tableaux qui n'en change aucun, et qui sert donc aussi aux suites. Elles ont les leurs : contains et last.
method(bool) readsRow(name: string) {
    return match (name) {
        "map", "parallelMap", "filter", "find", "any", "all", "sum", "min", "max", "pick", "indexOf", "lastIndexOf", "slice" => true;
        else => false;
    };
}

class ListMethod {
    let name: string;
    let min: int;               // nombre d'arguments
    let max: int;
    let usage: string;          // rappelé si les arguments ne conviennent pas ; vide si évident
    let takesFunction: bool;    // x => ..., appelée pour chaque élément
    let isResizing: bool;       // change la longueur du tableau
}

method(ListMethod?) listMethod(name: string) {
    return match (name) {
        "pop", "last", "clear", "copy", "reverse", "shuffle", "pick", "sum", "min", "max", "flatten" => listMethod(name, 0, 0, "", false);
        "sort", "sortDown" => listMethod(name, 0, 0, "${name}By(x => ...)", false);
        "push" => listMethod(name, 1, 1, "push(valeur)", false);
        "insert" => listMethod(name, 2, 2, "insert(position, valeur)", false);
        "pushAll" => listMethod(name, 1, 1, "pushAll(tableau)", false);
        "insertAll" => listMethod(name, 2, 2, "insertAll(position, tableau)", false);
        "removeAt" => listMethod(name, 1, 1, "removeAt(position)", false);
        "slice" => listMethod(name, 1, 2, "slice(début, fin exclue)", false);
        "indexOf", "lastIndexOf", "contains" => listMethod(name, 1, 1, "${name}(valeur)", false);
        "join" => listMethod(name, 1, 1, "join(séparateur)", false);
        "sortBy", "sortDownBy" => listMethod(name, 1, 1, "${name}(x => critère)", true);
        "map", "parallelMap" => listMethod(name, 1, 1, "${name}(x => valeur)", true);
        "find", "filter", "any", "all" => listMethod(name, 1, 1, "${name}(x => condition)", true);
        "toText" => listMethod(name, 0, 0, "", false);
        "intAt", "littleIntAt" => listMethod(name, 2, 2, "${name}(place, octets)", false);
        "pushInt", "pushLittleInt" => listMethod(name, 2, 2, "${name}(nombre, octets)", false);
        "doubleAt", "littleDoubleAt" => listMethod(name, 2, 2, "${name}(place, octets)", false);
        "pushDouble", "pushLittleDouble" => listMethod(name, 2, 2, "${name}(nombre, octets)", false);
        else => null;
    };
}

private method(ListMethod) listMethod(name: string, min: int, max: int, usage: string, takesFunction: bool) {
    let isResizing = match (name) {
        "push", "pushAll", "pop", "insert", "insertAll", "removeAt", "clear", "pushInt", "pushLittleInt", "pushDouble", "pushLittleDouble" => true;
        else => false;
    };
    return ListMethod {
        name: name, min: min, max: max, usage: usage, takesFunction: takesFunction, isResizing: isResizing
    };
}

private method(bool) isDecimal(e: Expr) {
    return match (e.kind) { Decimal => true; Unary(_, operand) => isDecimal(operand); else => false; };
}

private method(Range?) rangeOf(e: Expr) { return if (e.kind is Range(range)) range else null; }

struct StringMethod {
    min: int;                   // nombre d'arguments
    max: int;
    takesText: bool;            // ce sont des string ou des char ; sinon des int
    takesFunction: bool = false;    // x => ..., appelée pour chaque caractère
}

method(StringMethod?) stringMethod(name: string) {
    return match (name) {
        "indexOf", "lastIndexOf", "contains", "startsWith", "endsWith", "split" => StringMethod { min: 1, max: 1, takesText: true };
        "replace", "replaceFirst" => StringMethod { min: 2, max: 2, takesText: true };
        "substring" => StringMethod { min: 1, max: 2, takesText: false };
        "trim", "toUpper", "toLower", "toDouble", "toDate", "toBytes", "last" => StringMethod { min: 0, max: 0, takesText: false };
        "toInt" => StringMethod { min: 0, max: 1, takesText: false };
        "alignLeft", "alignRight", "alignCenter" => StringMethod { min: 1, max: 2, takesText: false };
        "find", "filter", "any", "all" => StringMethod { min: 1, max: 1, takesText: false, takesFunction: true };
        else => null;
    };
}

// Nombre d'arguments d'une méthode des dictionnaires ; -1 si elle n'existe pas.
method(int) mapMethodArgs(name: string) {
    return match (name) {
        "keys", "values", "copy", "clear" => 0;
        "contains", "remove", "setAll" => 1;
        "get" => 2;
        else => -1;
    };
}

private method(bool) takesFunction(receiver: Type, name: string) {
    return match (underlying(receiver).shape) {
        List, Fixed => listMethod(name)?.takesFunction ?? false;
        String => stringMethod(name)?.takesFunction ?? false;
        else => false;
    };
}

private method(bool) isSortable(type: Type) {
    return isNumeric(type) || isError(type) || match (type.shape) { Char, String => true; else => false; };
}

// Combien d'arguments veut une méthode, dans un message.
private method(string) awaits(wanted: int) { return if (wanted == 0) "n'attend aucun argument" else "attend ${count(wanted, "argument")}"; }

// Combien d'arguments a reçu un appel, dans un message.
method(string) youGive(count: int) { return if (count == 0) "tu n'en donnes pas" else "tu en donnes ${count}"; }

// 1 argument, 2 arguments
private method(string) count(number: int, word: string) { return "${number} ${word}${plural(number)}"; }

// Fin de message pour ce qui lance ou attend une tâche dans d'autres langages.
private method(string) taskHint(name: string) {
    return match (name.toLower()) {
        "spawn", "async", "go", "thread", "launch", "run", "promise", "runasync" => "\nSolution : une tâche se lance avec « start(() => ...) ».";
        "await", "join" => "\nSolution : pour attendre une tâche, écris « let t = start(() => ...); », puis « t.wait() ».";
        "mutex", "lock", "atomic", "synchronized" => "\nPourquoi : une tâche travaille sur sa propre copie, et n'a donc rien à verrouiller.";
        else => "";
    };
}

// De même pour un membre d'un Task, d'un Channel ou d'un Json.
private method(string) memberHint(owner: string, name: string) {
    if (owner == "Json") {
        let found = match (name) {
            "toInteger", "asInt", "getInt", "toNumber", "number" => "toInt";
            "toFloat", "asDouble", "getDouble" => "toDouble";
            "asBool", "getBool", "toBoolean" => "toBool";
            "asString", "getString", "toText", "asText", "value" => "text";
            "list", "array", "toList", "toArray", "elements" => "items";
            "object", "map", "toMap", "keys", "entries" => "fields";
            "isAbsent", "exists", "isEmpty" => "isNull";
            else => "";
        };
        return if (found == "") "" else "\nSolution : utilise « ${found}() ».";
    }
    let known = match (name) {
        "join", "await", "then" => "wait";
        "get", "result", "value" => if (owner == "Channel") "receive" else "wait";
        "stop", "kill", "abort", "interrupt" => "cancel";
        "done", "isFinished", "finished", "isComplete" => "isDone";
        "push", "add", "put", "write", "post" => "send";
        "read", "recv", "pop", "take" => "receive";
        else => "";
    };
    let isMember = match (known) {
        "wait", "cancel", "isDone" => owner is "Task" or "VoidTask";
        "send", "receive" => owner == "Channel";
        else => false;
    };
    return if (isMember) "\nSolution : utilise « ${known}() »." else "";
}
