// Les appels : surcharges, constructeurs, et méthodes intégrées de println à liste.map(x => ...).
import ast;
import checker;
import conversions;
import declarations;
import flow;
import source;
import type;
import typed;

class Calls {
    let checker: Checker;

    method error(span: Span, message: string) { checker.error(span, message); }

    method(Value) check(span: Span, receiver: Expr?, name: Name, list: Expr[]) {
        let owner = if (receiver != null) checker.enumNamed(receiver) else null;
        if (owner != null) { return checker.checkCase(span, owner, name, checker.checkAll(list)); }
        let object = if (receiver != null) checker.checkValue(receiver) else null;
        let callee = functionValue(object, name);
        if (callee != null) { return apply(span, callee, checker.checkAll(list)); }
        // La fonction donnée à liste.map(x => ...) ne s'analyse qu'avec le type des éléments : voir checkEach.
        let isEach = object != null && takesFunction(object.type, name.text);
        let args: Value[] = [];
        for (let e in list) {
            let l = if (isEach) newLambda(e) else null;
            args.push(if (l != null) newValue(e.span, checker.types.lambdaType, ValueKind.Lambda(l))
                else checker.checkValue(e));
        }
        return call(span, name, object, args);
    }

    // f(x) ou objet.action(x), où f est une variable et action un champ : ce sont des fonctions rangées dans des
    // valeurs, pas des méthodes. Renvoie l'expression qui les donne, ou null.
    method(Value?) functionValue(object: Value?, name: Name) {
        let flow = checker.flow;
        if (object != null) {
            let symbol = underlying(object.type).symbol;
            let field = if (symbol != null && !symbol.hasMethod(name.text)) symbol.findField(name.text) else null;
            if (field == null || !isFunction(field.type)) { return null; }
            let type = if (checker.checkNotNull(object)) field.type else checker.types.error;
            return newValue(join(object.span, name.span), type, ValueKind.Field(object, field));
        }
        let owner = flow.owner;
        let variable = flow.find(name.text);
        let field = if (variable == null && owner != null) owner.findField(name.text) else null;
        let type = if (variable != null) variable.type else if (field != null) field.type else null;
        return if (type != null && isFunction(type)) checker.checkName(null, name.text, name.span) else null;
    }

    // Appel d'une fonction rangée dans une valeur.
    method(Value) apply(span: Span, callee: Value, args: Value[]) {
        let type = underlying(callee.type);
        match (type.shape) {
            Error => return checker.invalid(span);
            Function(params, result) => {
                if (!checker.checkNotNull(callee)) { return checker.invalid(span); }
                if (args.length != params.length) {
                    error(span, "cette fonction de type « ${typeName(type)} » attend "
                        + "${count(params.length, "argument")}, ${count(args.length, "reçu")}");
                } else {
                    for (var i = 0; i < args.length; i++) {
                        checker.coerceOrError(args[i], params[i],
                            if (args.length > 1) "argument ${i + 1} de la fonction" else "argument de la fonction");
                    }
                }
                return newValue(span, result, ValueKind.Apply(callee, args));
            }
            Lambda => error(callee.span, checker.whyPending(callee));
            else => error(callee.span, "une valeur de type « ${typeName(type)} » n'est pas une fonction et ne peut pas "
                + "être appelée");
        }
        return checker.invalid(span);
    }

    // Appel d'une méthode, une fois son objet et ses arguments analysés.
    method(Value) call(span: Span, name: Name, receiver: Value?, args: Value[]) {
        let types = checker.types;
        let flow = checker.flow;
        let program = checker.program;
        if (receiver != null) {
            let type = underlying(receiver.type);
            match (type.shape) {
                Error => return checker.invalid(span);
                String, List, Map => {
                    if (!checker.checkNotNull(receiver)) { return checker.invalid(span); }
                    let result = newValue(span, types.error, ValueKind.Builtin(receiver, name.text, args));
                    match (type.shape) {
                        List(element) => callList(result, type, element, name, args);
                        Map(value, key) => callMap(result, type, name, args);
                        else => callString(result, name, args);
                    }
                    return result;
                }
                else => {}
            }
            let symbol = type.symbol;
            if (symbol == null || !symbol.hasMethod(name.text)) {
                let owner = if (symbol != null) symbol.name() else typeName(type);
                error(name.span, "« ${owner} » n'a pas de méthode « ${name.text} »");
                return checker.invalid(span);
            }
            if (!checker.checkNotNull(receiver)) { return checker.invalid(span); }
            return resolve(span, name, receiver, symbol.methods, args);
        }
        let owner = flow.owner;
        if (owner != null && owner.hasMethod(name.text)) {
            flow.checkComplete(name.span);
            return resolve(span, name, checker.readThis(name.span), owner.methods, args);
        }
        if (isBuiltinName(name.text)) { return callBuiltin(span, name, args); }
        if (program.isAmbiguous(name.text, name.span, true)) { return checker.invalid(span); }
        if (program.here.hasMethod(name.text)) { return resolve(span, name, null, program.here.methods, args); }

        let type = program.here.findType(name.text);
        let variable = flow.find(name.text);
        if (type != null) {
            if (type.constructors.length > 0) { return resolve(span, name, null, type.constructors, args); }
            error(name.span, if (type.isEnum()) "« ${name.text} » est un enum ; écrivez ${name.text}.Cas"
                else "« ${name.text} » est un type ; une valeur se crée avec ${name.text} { champ: valeur }");
        } else if (variable != null) {
            if (variable.type != checker.types.error) { error(name.span, "« ${name.text} » est une variable, pas une méthode"); }
        } else if (checker.isOwnValue(name.text)) {
            error(name.span, "« ${name.text} » n'existe pas encore dans sa propre valeur${checker.recursionHint()}");
        } else {
            error(name.span, "méthode inconnue « ${name.text} »${program.suggestCase(name.text)}");
        }
        return checker.invalid(span);
    }

    // --- Surcharges ---

    method(Value) resolve(span: Span, name: Name, receiver: Value?, list: MethodSymbol[], args: Value[]) {
        let named = list.filter(m => m.decl.name.text == name.text);
        let accepted = named.filter(m => accepts(m, args));
        if (args.any(a => a.type == checker.types.error)) { return checker.invalid(span); } // déjà signalé

        if (named.length == 1 && accepted.length == 0) { // une seule candidate : message précis
            let only = named[0];
            if (only.params.length != args.length) {
                error(name.span, "« ${signature(only)} » attend ${count(only.params.length, "argument")}, "
                    + count(args.length, "reçu"));
            } else {
                for (var i = 0; i < args.length; i++) {
                    checker.coerceOrError(args[i], only.params[i],
                        "argument « ${only.decl.params[i].name.text} » de « ${name.text} »");
                }
            }
            return newValue(span, only.result, ValueKind.Call(receiver, only, args));
        }

        let best = accepted.find(a => accepted.all(b => b == a || isBetter(a, b, args)));
        if (best != null) {
            for (var i = 0; i < args.length; i++) { checker.coerce(args[i], best.params[i]); }
            return newValue(span, best.result, ValueKind.Call(receiver, best, args));
        }
        for (var i = 0; i < accepted.length; i++) { // la même méthode dans deux fichiers
            for (var j = 0; j < i; j++) {
                let a = accepted[j];
                let b = accepted[i];
                if (a.module != b.module && sameParams(a, b)) {
                    checker.program.reportAmbiguous(signature(a), name.span, a.module, a.decl.name.span, b.module,
                        b.decl.name.span);
                    return checker.invalid(span);
                }
            }
        }
        let given = args.map(a => typeName(a.type)).join(", ");
        error(name.span, if (accepted.length > 0)
            "appel ambigu : plusieurs surcharges de « ${name.text} » acceptent (${given})"
            else "aucune surcharge de « ${name.text} » n'accepte (${given})");
        for (let m in if (accepted.length > 0) accepted else named) {
            m.module.source.note(m.decl.name.span, "candidate : ${signature(m)}");
        }
        return checker.invalid(span);
    }

    method(bool) accepts(m: MethodSymbol, args: Value[]) {
        if (m.params.length != args.length) { return false; }
        for (var i = 0; i < args.length; i++) { if (conversionCost(args[i], m.params[i]) < 0) { return false; } }
        return true;
    }

    // Vrai si `a` convient au moins aussi bien pour chaque argument, et mieux pour au moins un.
    method(bool) isBetter(a: MethodSymbol, b: MethodSymbol, args: Value[]) {
        var isStrict = false;
        for (var i = 0; i < args.length; i++) {
            let first = conversionCost(args[i], a.params[i]);
            let second = conversionCost(args[i], b.params[i]);
            if (first > second) { return false; }
            if (first < second) { isStrict = true; }
        }
        return isStrict;
    }

    // --- Méthodes intégrées : affichage, saisie, fichiers et système ---

    method(Value) callBuiltin(span: Span, name: Name, args: Value[]) {
        let types = checker.types;
        let result = newValue(span, types.error, ValueKind.Builtin(null, name.text, args));
        let params = systemParams(name.text);
        if (params != null) {
            result.type = match (name.text) {
                "readFile", "getEnv", "createTempFolder" => types.nullable(types.stringType);
                "readLines" => types.nullable(types.list(types.stringType));
                "runProgram" => types.nullable(types.intType);
                else => types.boolType;
            };
            if (args.length != params.length) {
                let expected = if (params.length == 0) "n'attend aucun argument"
                    else "attend ${count(params.length, "argument")}";
                error(name.span, "« ${name.text} » ${expected}, ${count(args.length, "reçu")} : "
                    + "${name.text}(${params.join(", ")})");
                return result;
            }
            for (var i = 0; i < params.length; i++) {
                let type = if (params[i] == "arguments") types.list(types.stringType) else types.stringType;
                checker.coerceOrError(args[i], type, "${params[i]} de « ${name.text} »");
            }
            return result;
        }
        let isRead = name.text == "readLine"; // le message affiché avant la saisie est facultatif
        result.type = if (isRead) types.nullable(types.stringType) else types.voidType;
        if (isRead && args.length > 1) {
            error(name.span, "« readLine » attend au plus un message, ${args.length} reçus");
        } else if (args.length > 1 || (args.length == 0 && name.text.endsWith("printf"))) {
            error(name.span, "« ${name.text} » attend une seule valeur ; pour en afficher plusieurs, utilisez "
                + "l'interpolation \"\${...}\"");
        } else if (args.length == 1 && checker.checkPrintable(args[0])) {
            checker.makeString(args[0]);
        }
        return result;
    }

    // --- Tableaux ---

    method callList(call: Value, type: Type, element: Type, name: Name, args: Value[]) {
        let types = checker.types;
        let m = listMethod(name.text);
        if (m == null) {
            let hint = if (name.text == "remove") " ; utilisez removeAt(position)" else "";
            error(name.span, "« ${typeName(type)} » n'a pas de méthode « ${name.text} »${hint}");
            return;
        }
        if (args.length < m.min || args.length > m.max) {
            let expected = if (m.min != m.max) "1 ou 2 arguments" else count(m.max, "argument");
            error(name.span, "« ${name.text} » attend ${expected}, ${count(args.length, "reçu")}"
                + "${if (m.usage != "") " : ${m.usage}" else ""}");
            return;
        }
        let what = "argument de « ${name.text} »";
        if (m.takesFunction) {
            callEach(call, type, element, m, args);
            return;
        }
        match (name.text) {
            "push" => {
                call.type = types.voidType;
                checker.coerceOrError(args[0], element, what);
            }
            "pop" => call.type = element;
            "copy" => call.type = type;
            "reverse" => call.type = types.voidType;
            "insert" => {
                call.type = types.voidType;
                checker.coerceOrError(args[0], types.intType, "position de « insert »");
                checker.coerceOrError(args[1], element, "valeur de « insert »");
            }
            "removeAt", "slice" => {
                call.type = if (name.text == "slice") type else element;
                for (let a in args) { checker.coerceOrError(a, types.intType, what); }
            }
            "indexOf", "contains" => {
                call.type = if (name.text == "contains") types.boolType else types.nullable(types.intType);
                if (isPrintable(element) || isClass(underlying(element))) { // « == » suffit à les comparer
                    checker.coerceOrError(args[0], element, what);
                } else {
                    error(name.span, "« ${name.text} » ne sait pas comparer des « ${typeName(element)} » ; utilisez "
                        + "find ou any avec une condition : x => ...");
                }
            }
            "join" => {
                call.type = types.stringType;
                if (element != types.stringType) {
                    let hint = if (isPrintable(element)) " ; convertissez-les d'abord : map(x => string(x))" else "";
                    error(name.span, "« join » assemble des string, pas des « ${typeName(element)} »${hint}");
                }
                if (args[0].type == types.charType) { checker.makeString(args[0]); }
                checker.coerceOrError(args[0], types.stringType, "séparateur de « join »");
            }
            else => { // sort
                call.type = types.voidType;
                if (!isSortable(element)) {
                    error(name.span, "« sort » ne sait pas classer des « ${typeName(element)} » ; donnez un critère : "
                        + "sortBy(x => ...)");
                }
            }
        }
    }

    // filter, map... : les méthodes qui appellent une fonction pour chaque élément.
    method callEach(call: Value, type: Type, element: Type, m: ListMethod, args: Value[]) {
        let types = checker.types;
        let isFree = m.name == "sortBy" || m.name == "map"; // les autres attendent une condition
        let result = checkEach(args, element, if (isFree) null else types.boolType, m);
        if (result == types.error) { return; }
        let value = lambdaOf(args[0])!.value!;
        match (m.name) {
            "sortBy" => {
                call.type = types.voidType;
                if (!isSortable(result)) {
                    error(value.span, "un critère de tri est un nombre, un char ou une string, pas "
                        + "« ${typeName(result)} »");
                }
            }
            "map" => {
                if (result == types.nullType || result == types.untypedType || result == types.lambdaType) {
                    error(value.span, "impossible de deviner le type des éléments produits par « map »");
                } else {
                    call.type = types.list(result);
                }
            }
            else => {
                call.type = match (m.name) {
                    "filter" => type;
                    "find" => types.nullable(element);
                    else => types.boolType;
                };
                checker.coerceOrError(value, types.boolType, "condition de « ${m.name} »");
            }
        }
    }

    // Prépare la fonction donnée à filter, map... sous la forme x => expression, que le générateur écrit directement
    // dans une boucle, sans appel. Une fonction rangée ailleurs, ou écrite entre accolades, devient x => f(x), où
    // `bound` est f, évaluée une seule fois. `result` : type attendu, ou null. Renvoie le type de l'expression.
    method(Type) checkEach(args: Value[], element: Type, result: Type?, m: ListMethod) {
        let types = checker.types;
        let flow = checker.flow;
        let f = args[0];
        let l = lambdaOf(f);
        if (l != null && l.target == null) {
            if (l.params.length != 1) {
                error(f.span, "la fonction donnée à « ${m.name} » reçoit un seul élément : ${m.usage}");
                return types.error;
            }
            let param = l.params[0];
            let written = param.type;
            let given = if (written != null) checker.program.resolve(written, false) else element;
            if (given == types.error) { return given; }
            if (given != element) {
                error(param.name.span, "les éléments de ce tableau sont de type « ${typeName(element)} », pas "
                    + "« ${typeName(given)} »");
                return types.error;
            }
            let body = l.body;
            if (body != null) {
                let start = flow.scope.length;
                let firstRead = flow.narrowed.length;
                let x = flow.add(param.name, element, start);
                x.isParam = true;
                l.variables.push(x);
                let value = checker.checkValue(body);
                l.value = value;
                flow.close(start);
                flow.checkNarrowedInLoop(firstRead, start); // l'expression est évaluée dans une boucle
                f.type = value.type;
                return f.type;
            }
            flow.remember(l);
            let type = checker.checkBody(l, [element], result);
            if (type == null) { error(f.span, "impossible de deviner le type renvoyé par cette fonction"); }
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
            let takesElement = match (type.shape) {
                Function(params, result) => params.length == 1 && params[0] == element;
                else => null;
            };
            if (takesElement == null) {
                error(f.span, "« ${m.name} » attend une fonction à appeler pour chaque élément : ${m.usage}");
                return types.error;
            }
            if (!takesElement) {
                error(f.span, "« ${m.name} » attend une fonction qui reçoit un « ${typeName(element)} », pas "
                    + "« ${typeName(f.type)} »");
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
            let hint = if (name.text == "push") " ; pour ajouter une valeur : dictionnaire[clé] = valeur" else "";
            error(name.span, "« ${typeName(type)} » n'a pas de méthode « ${name.text} »${hint}");
            return;
        }
        match (type.shape) {
            Map(value, key) => {
                call.type = match (name.text) {
                    "get" => value;
                    "keys" => types.list(key);
                    "values" => types.list(value);
                    "copy" => type;
                    else => types.boolType;
                };
                if (args.length != expected) {
                    let hint = if (name.text == "get") " : get(clé, valeur si absente)" else "";
                    error(name.span, "« ${name.text} » attend ${count(expected, "argument")}, "
                        + "${count(args.length, "reçu")}${hint}");
                    return;
                }
                if (expected > 0) { checker.coerceOrError(args[0], key, "clé de « ${name.text} »"); }
                if (expected > 1) { checker.coerceOrError(args[1], value, "valeur par défaut de « get »"); }
            }
            else => {}
        }
    }

    // --- Chaînes ---

    method callString(call: Value, name: Name, args: Value[]) {
        let types = checker.types;
        let m = stringMethod(name.text);
        if (m == null) {
            error(name.span, "« string » n'a pas de méthode « ${name.text} »");
            return;
        }
        call.type = match (name.text) {
            "substring", "trim" => types.stringType;
            "indexOf", "toInt" => types.nullable(types.intType);
            "toDouble" => types.nullable(types.doubleType);
            "split" => types.list(types.stringType);
            else => types.boolType;
        };
        if (args.length < m.min || args.length > m.max) {
            let expected = if (m.min != m.max) "1 ou 2 arguments" else count(m.max, "argument");
            error(name.span, "« ${name.text} » attend ${expected}, ${count(args.length, "reçu")}");
            return;
        }
        for (let a in args) {
            if (m.takesText && a.type == types.charType) { checker.makeString(a); }
            checker.coerceOrError(a, if (m.takesText) types.stringType else types.intType,
                "argument de « ${name.text} »");
        }
    }
}

class ListMethod {
    let name: string;
    let min: int;               // nombre d'arguments
    let max: int;
    let usage: string;          // rappelé si les arguments ne conviennent pas ; vide si évident
    let takesFunction: bool;    // x => ..., appelée pour chaque élément
}

method(ListMethod?) listMethod(name: string) {
    return match (name) {
        "pop", "copy", "reverse" => listMethod(name, 0, 0, "", false);
        "sort" => listMethod(name, 0, 0, "pour choisir le critère, utilisez sortBy(x => ...)", false);
        "push" => listMethod(name, 1, 1, "", false);
        "insert" => listMethod(name, 2, 2, "insert(position, valeur)", false);
        "removeAt" => listMethod(name, 1, 1, "removeAt(position)", false);
        "slice" => listMethod(name, 1, 2, "slice(début, fin exclue)", false);
        "indexOf", "contains" => listMethod(name, 1, 1, "${name}(valeur)", false);
        "join" => listMethod(name, 1, 1, "join(séparateur)", false);
        "sortBy" => listMethod(name, 1, 1, "sortBy(x => critère)", true);
        "map" => listMethod(name, 1, 1, "map(x => valeur)", true);
        "find", "filter", "any", "all" => listMethod(name, 1, 1, "${name}(x => condition)", true);
        else => null;
    };
}

private method(ListMethod) listMethod(name: string, min: int, max: int, usage: string, takesFunction: bool) {
    return ListMethod { name: name, min: min, max: max, usage: usage, takesFunction: takesFunction };
}

struct StringMethod {
    min: int;                   // nombre d'arguments
    max: int;
    takesText: bool;            // ce sont des string ou des char ; sinon des int
}

method(StringMethod?) stringMethod(name: string) {
    return match (name) {
        "indexOf", "contains", "startsWith", "endsWith", "split" => StringMethod { min: 1, max: 1, takesText: true };
        "substring" => StringMethod { min: 1, max: 2, takesText: false };
        "trim", "toInt", "toDouble" => StringMethod { min: 0, max: 0, takesText: false };
        else => null;
    };
}

// Nombre d'arguments d'une méthode des dictionnaires ; -1 si elle n'existe pas.
method(int) mapMethodArgs(name: string) {
    return match (name) {
        "keys", "values", "copy" => 0;
        "contains", "remove" => 1;
        "get" => 2;
        else => -1;
    };
}

private method(bool) takesFunction(receiver: Type, name: string) {
    let m = match (underlying(receiver).shape) { List => listMethod(name); else => null; };
    return m != null && m.takesFunction;
}

private method(bool) isFunction(type: Type) {
    return match (underlying(type).shape) { Function => true; else => false; };
}

private method(bool) isSortable(type: Type) {
    return isNumeric(type) || match (type.shape) { Char, String => true; else => false; };
}

// 1 argument, 2 arguments
private method(string) count(number: int, word: string) { return "${number} ${word}${plural(number)}"; }
