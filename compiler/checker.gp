// Seconde partie de la vérification des types : le corps des méthodes. Donne un type à chaque expression, relie les
// noms à ce qu'ils désignent, choisit les surcharges et écrit les conversions.
// Les appels sont dans calls.gp, les instructions dans statements.gp.
import ast;
import calls;
import conversions;
import declarations;
import flow;
import modules;
import source;
import statements;
import type;
import typed;

class Checker {
    let program: Declarations;
    let types: Types;
    let flow: Flow;
    var current: MethodSymbol? = null;  // méthode dont on analyse le corps
    var letName: string? = null;        // variable dont on analyse la valeur initiale

    constructor(program: Declarations) {
        types = program.types;
        flow = Flow { program: program };
        this.program = program;
    }

    method(TypedProgram) run() {
        let result = TypedProgram { };
        for (let s in program.symbols) {
            program.here = program.scopes[s.module.rank];
            let type = TypedType { symbol: s };
            for (let f in s.fields) { type.defaults.push(checkDefault(f)); }
            for (let m in s.constructors) { type.constructors.push(checkMethod(m, s)); }
            for (let m in s.methods) { type.methods.push(checkMethod(m, s)); }
            result.types.push(type);
        }
        for (let m in program.methods) { result.methods.push(checkMethod(m, null)); }
        return result;
    }

    method(Value?) checkDefault(field: FieldSymbol) {
        let source = field.decl.value;
        if (source == null) { return null; }
        flow.enter(null, false, []); // une valeur par défaut ne voit ni « this » ni variable
        let v = checkValue(source);
        coerceOrError(v, field.type, "champ « ${field.decl.name.text} »");
        flow.checkNarrowedCaptures();
        return v;
    }

    method(TypedMethod) checkMethod(m: MethodSymbol, owner: TypeSymbol?) {
        let decl = m.decl;
        program.here = program.scopes[m.module.rank];
        let params: Variable[] = [];
        for (var i = 0; i < m.params.length; i++) {
            let name = decl.params[i].name;
            params.push(Variable { name: name.text, span: name.span, type: m.params[i], isParam: true });
        }
        flow.enter(owner, decl.isConstructor, params);
        current = m;
        let body = Statements(this).check(decl.body, 0); // les paramètres comptent aussi
        if (decl.isConstructor) {
            if (!body.ends) { checkConstructorExit(decl.body.close); }
        } else if (!body.ends && m.result != types.voidType && m.result != types.error) {
            error(decl.body.close, "« ${decl.name.text} » peut se terminer sans renvoyer de valeur de type "
                + "« ${typeName(m.result)} »");
        }
        flow.checkNarrowedCaptures();
        return TypedMethod { symbol: m, params: params, body: body };
    }

    // Tous les champs doivent avoir une valeur quand le constructeur se termine.
    method checkConstructorExit(span: Span) {
        let missing = flow.missingFields();
        if (missing != null) { error(span, "le constructeur peut se terminer sans donner de valeur à : ${missing}"); }
    }

    method error(span: Span, message: string) { program.error(span, message); }
    method(Value) invalid(span: Span) { return newValue(span, types.error, ValueKind.Invalid); }

    // --- Expressions ---

    // Comme check, mais refuse les expressions qui ne produisent pas de valeur.
    method(Value) checkValue(e: Expr) { return expectValue(check(e)); }

    method(Value) expectValue(v: Value) {
        if (v.type == types.voidType) {
            error(v.span, "cet appel ne renvoie aucune valeur");
            v.type = types.error;
        }
        return v;
    }

    method(Value[]) checkAll(list: Expr[]) { return list.map(e => checkValue(e)); }

    method(Value) check(e: Expr) {
        let span = e.span;
        return match (e.kind) {
            Integer(value) => newValue(span, types.intType, ValueKind.Integer(value));
            Decimal(value) => newValue(span, types.doubleType, ValueKind.Decimal(value));
            Boolean(value) => newValue(span, types.boolType, ValueKind.Boolean(value));
            Character(code) => newValue(span, types.charType, ValueKind.Character(code));
            Text(value) => newValue(span, types.stringType, ValueKind.Text(value));
            Null => newValue(span, types.nullType, ValueKind.Null);
            This => checkThis(span);
            Insert(parts) => checkInsert(span, parts);
            Variable(name) => checkName(e, name, span);
            Field(base, name) => checkField(e, base, name);
            Call(receiver, name, args) => Calls { checker: this }.check(span, receiver, name, args);
            Apply(callee, args) => Calls { checker: this }.apply(span, checkValue(callee), checkAll(args));
            List(elements) => checkList(span, elements);
            Map(keys, values) => checkMap(span, keys, values);
            Index(base, index) => checkIndex(span, checkValue(base), checkValue(index));
            Object(name, fields) => checkObject(span, name, fields);
            Match(choice) => checkMatch(span, choice);
            If(condition, first, second) => checkIf(span, condition, first, second);
            Lambda, LambdaBlock => checkLambda(newLambda(e)!);
            Unary(op, operand) => checkUnary(span, op, checkValue(operand));
            Binary(op, left, right) => checkBinary(span, op, checkValue(left), right);
            Unwrap(operand) => checkUnwrap(span, checkValue(operand));
            Convert(target, value) => checkConvert(span, target, checkValue(value));
        };
    }

    method(Value) checkCondition(e: Expr) {
        let v = checkValue(e);
        coerceOrError(v, types.boolType, "condition");
        return v;
    }

    method(Value) checkInsert(span: Span, parts: Expr[]) {
        let values: Value[] = [];
        for (let p in parts) {
            let v = checkValue(p);
            checkPrintable(v);
            values.push(v);
        }
        return newValue(span, types.stringType, ValueKind.Insert(values));
    }

    method(Value) checkList(span: Span, elements: Expr[]) {
        let values = checkAll(elements);
        let type = unify(values, span, "les éléments d'un tableau");
        let isKnown = type != types.error && type != types.untypedType;
        return newValue(span, if (isKnown) types.list(type) else type, ValueKind.List(values));
    }

    method(Value) checkMap(span: Span, keyList: Expr[], valueList: Expr[]) {
        let keys: Value[] = [];
        let values: Value[] = [];
        for (var i = 0; i < keyList.length; i++) {
            keys.push(checkValue(keyList[i]));
            values.push(checkValue(valueList[i]));
        }
        let result = newValue(span, types.error, ValueKind.Map(keys, values));
        let key = unify(keys, span, "les clés d'un dictionnaire");
        let value = unify(values, span, "les valeurs d'un dictionnaire");
        if (key == types.untypedType) {
            error(keys[0].span, "null et [] ne peuvent pas servir de clé");
            return result;
        }
        if (!program.checkKey(key, keys[0].span)) { return result; }
        for (var i = 0; i < keys.length; i++) {
            for (var j = 0; j < i; j++) {
                if (sameConstant(keys[j], keys[i])) {
                    error(keys[i].span, "cette clé est déjà présente plus haut");
                    break;
                }
            }
        }
        let isKnown = value != types.error && value != types.untypedType;
        result.type = if (isKnown) types.map(value, key) else value;
        return result;
    }

    method(Value) checkIndex(span: Span, base: Value, index: Value) {
        let result = newValue(span, types.error, ValueKind.Index(base, index));
        let type = underlying(base.type);
        match (type.shape) {
            Error => {}
            List(element) => {
                if (checkNotNull(base)) {
                    coerceOrError(index, types.intType, "indice");
                    result.type = element;
                }
            }
            String => {
                if (checkNotNull(base)) {
                    coerceOrError(index, types.intType, "indice");
                    result.type = types.charType;
                }
            }
            Map(value, key) => { // null si la clé est absente
                if (checkNotNull(base)) {
                    coerceOrError(index, key, "clé");
                    result.type = types.nullable(value);
                }
            }
            else => error(base.span, "« [ ] » s'applique aux tableaux, aux dictionnaires et aux chaînes, pas à "
                + "« ${typeName(type)} »");
        }
        return result;
    }

    method(Value) checkMatch(span: Span, choice: Choice) {
        let typed = Statements(this).checkMatch(choice);
        let type = unify(typed.values, span, "les cas d'un « match »");
        return newValue(span, type, ValueKind.Match(typed));
    }

    method(Value) checkIf(span: Span, condition: Expr, first: Expr, second: Expr) {
        let test = checkCondition(condition);
        let before = flow.save();
        let values: Value[] = [];
        flow.assume(test, true);
        values.push(checkValue(first));
        flow.restore(before);
        flow.assume(test, false);
        values.push(checkValue(second));
        flow.restore(before);
        let type = unify(values, span, "les deux valeurs d'un « if »");
        return newValue(span, type, ValueKind.If(test, values));
    }

    // --- Opérateurs ---

    method(Value) checkUnary(span: Span, op: Op, operand: Value) {
        let type = operand.type;
        let result = newValue(span, type, ValueKind.Unary(op, operand));
        let isValid = if (op == Op.Negate) isNumeric(type) else type == types.boolType;
        if (type != types.error && !isValid) {
            error(span, "« ${opText(op)} » ne s'applique pas à « ${typeName(type)} »");
            result.type = types.error;
        }
        return result;
    }

    method(Value) checkUnwrap(span: Span, operand: Value) {
        flow.widen(operand);
        let type = operand.type;
        let result = newValue(span, underlying(type), ValueKind.Unwrap(operand));
        if (type == types.error || isNullable(type)) { return result; }
        let variable = localOf(operand);
        if (variable != null && isNullable(variable.type)) {
            return result; // déjà prouvée non null par un test : le « ! » est inutile mais correct
        }
        error(span, "« ! » est inutile : « ${typeName(type)} » n'est jamais null");
        result.type = types.error;
        return result;
    }

    method(Value) checkConvert(span: Span, target: Name, v: Value) {
        let to = program.resolve(TypeRef { span: target.span, shape: Shape.Named(target.text) }, false);
        let from = v.type;
        let result = newValue(span, to, ValueKind.Convert(v));
        if (to == types.error || from == types.error) { return result; }
        let isValid = if (to == types.stringType) isPrintable(from)
            else if (to == types.charType) from == types.intType || from == types.charType
            else isNumeric(to) && (isNumeric(from) || (to == types.intType && from == types.charType));
        if (!isValid) {
            let hint = if (from != types.stringType || !isNumeric(to)) ""
                else if (to == types.intType) " ; utilisez texte.toInt()" else " ; utilisez texte.toDouble()";
            error(span, "conversion impossible de « ${typeName(from)} » vers « ${typeName(to)} »${hint}");
            return result;
        }
        if (to != types.stringType) { return result; }
        makeString(v);
        return v;
    }

    method(Value) checkBinary(span: Span, op: Op, left: Value, second: Expr) {
        if (op == Op.And || op == Op.Or) {
            // L'opérande droit n'est évalué que si le gauche est vrai (&&) ou faux (||).
            let before = flow.save();
            flow.assume(left, op == Op.And);
            let right = checkValue(second);
            flow.restore(before);
            coerceOrError(left, types.boolType, "opérande de « ${opText(op)} »");
            coerceOrError(right, types.boolType, "opérande de « ${opText(op)} »");
            return newValue(span, types.boolType, ValueKind.Binary(op, left, right));
        }
        let right = checkValue(second);
        let isComparison = match (op) {
            Equal, NotEqual, Less, LessEqual, Greater, GreaterEqual => true;
            else => false;
        };
        let result = newValue(span, if (isComparison) types.boolType else types.error,
            ValueKind.Binary(op, left, right));
        let a = left.type;
        let b = right.type;
        if (a == types.error || b == types.error) { return result; }

        if (isNumeric(a) && isNumeric(b)) {
            unifyNumeric(left, right);
            if (op == Op.Modulo && left.type != types.intType) {
                error(span, "« % » ne s'applique qu'aux int");
                return result;
            }
            if ((op == Op.Divide || op == Op.Modulo) && left.type == types.intType) { checkDivision(right); }
            if (!isComparison) { result.type = left.type; }
            return result;
        }
        if (isComparison && a == types.charType && b == types.charType) { return result; } // ordre des codes Unicode
        let isText = (a == types.stringType || a == types.charType) && (b == types.stringType || b == types.charType);
        if (op == Op.Add && isText && (a == types.stringType || b == types.stringType)) {
            let parts = match (left.kind) { // a + b + c devient une seule concaténation
                Insert(parts) => parts;
                else => [left];
            };
            parts.push(right);
            return newValue(span, types.stringType, ValueKind.Insert(parts));
        }
        if ((op == Op.Equal || op == Op.NotEqual) && checkEquality(span, op, left, right)) { return result; }

        let mayBeNull = isNullable(a) || isNullable(b);
        if (underlying(a) == underlying(b) && !isClass(a) && mayBeNull) {
            let v = if (isNullable(a)) left else right;
            error(v.span, "« ${opText(op)} » : cette valeur de type « ${typeName(v.type)} » peut être null ; testez-la "
                + "d'abord avec « != null »");
            return result;
        }
        let isMixed = op == Op.Add && (a == types.stringType || b == types.stringType) && isPrintable(a)
            && isPrintable(b);
        let hint = if (isMixed) " ; utilisez l'interpolation \"\${...}\"" else if (callHint(left) != "") callHint(left)
            else callHint(right);
        error(span, "« ${opText(op)} » ne s'applique pas à « ${typeName(a)} » et « ${typeName(b)} »${hint}");
        return result;
    }

    // Pour == et != entre valeurs qui ne sont pas des nombres. false si cette comparaison n'existe pas.
    method(bool) checkEquality(span: Span, op: Op, left: Value, right: Value) {
        let a = left.type;
        let b = right.type;
        if (a == b && (a == types.boolType || a == types.stringType)) { return true; }
        let symbol = a.symbol;
        if (a == b && symbol != null && symbol.isEnum()) {
            if (symbol.hasData) {
                error(span, "« ${opText(op)} » ne compare pas les enums qui transportent des données ; utilisez "
                    + "« match »");
            }
            return true;
        }
        if (underlying(a) == underlying(b) && isClass(underlying(a))) { return true; } // même objet ?
        if ((a == types.nullType) == (b == types.nullType)) { return false; }
        let v = if (b == types.nullType) left else right;
        let variable = localOf(v);
        let declared = if (variable != null) variable.type else v.type;
        flow.widen(v);
        if (!isNullable(declared)) {
            error(v.span, "cette valeur de type « ${typeName(declared)} » n'est jamais null");
        }
        return true;
    }

    // Amène deux opérandes numériques au même type.
    method unifyNumeric(left: Value, right: Value) {
        let a = left.type;
        let b = right.type;
        if (a == b) { return; }
        let isLeftLiteral = isIntegerLiteral(left) || isFlexible(left);
        let isRightLiteral = isIntegerLiteral(right) || isFlexible(right);
        if (isLeftLiteral && !isRightLiteral && coerce(left, b)) { return; }
        if (isRightLiteral && !isLeftLiteral && coerce(right, a)) { return; }
        if (a == types.intType || b == types.doubleType) { coerce(left, b); } // int < float < double
        else { coerce(right, a); }
    }

    method checkDivision(divisor: Value) {
        let isZero = match (divisor.kind) { Integer(value) => value == 0; else => false; };
        if (isZero) { error(divisor.span, "division par zéro"); }
    }

    // --- Noms ---

    // « this » lui-même, sans vérifier que l'objet est complet : this.champ est permis avant.
    method(Value) readThis(span: Span) {
        let owner = flow.owner;
        if (owner == null) { error(span, "« this » n'existe que dans les méthodes d'une classe"); }
        else { flow.useThis(span); }
        return newValue(span, if (owner != null) owner.type else types.error, ValueKind.This);
    }

    method(Value) checkThis(span: Span) {
        let v = readThis(span);
        flow.checkComplete(span);
        return v;
    }

    // `source` : l'expression qui contient ce nom, si ce n'est pas un appel.
    method(Value) checkName(source: Expr?, name: string, span: Span) {
        let variable = flow.find(name);
        if (variable != null) {
            let v = flow.read(variable, span);
            if (variable.isNonnull && !variable.writtenByLambda) {
                v.type = underlying(variable.type);
                if (variable.isVar) {
                    flow.narrowed.push(Narrowed {
                        variable: variable, span: span, isCaptured: variable.owner != flow.lambda
                    });
                }
            }
            return v;
        }
        var owner = flow.owner;
        let field = if (owner != null) owner.findField(name) else null;
        if (field != null) { // champ de l'objet courant, sans écrire « this. »
            let v = newValue(span, field.type, ValueKind.Field(readThis(span), field));
            flow.checkFieldRead(source, field, span);
            return v;
        }
        if (owner != null && !owner.hasMethod(name)) { owner = null; }
        if (owner == null && program.isAmbiguous(name, span, true)) { return invalid(span); }
        if (owner != null || program.here.hasMethod(name)) {
            return checkTarget(source, Name { text: name, span: span }, span, owner, null);
        }
        let type = program.here.findType(name);
        if (isOwnValue(name)) {
            error(span, "« ${name} » n'existe pas encore dans sa propre valeur${recursionHint()}");
        } else if (isBuiltinName(name)) {
            let system = systemParams(name);
            let args = if (system != null) system.length else 1;
            let params = if (args == 2) "x, y" else if (args == 1) "x" else "";
            error(span, "« ${name} » n'est pas une valeur ; écrivez ${if (args == 1) "x" else "(${params})"} => "
                + "${name}(${params})");
        } else if (type != null) {
            error(span, if (type.isEnum()) "« ${name} » est un enum ; écrivez ${name}.Cas"
                else "« ${name} » est un type, pas une valeur");
        } else {
            error(span, "nom inconnu « ${name} »${program.suggestCase(name)}");
        }
        return invalid(span);
    }

    // Ce nom est-il lu dans la valeur initiale de la variable qui le porte ?
    method(bool) isOwnValue(name: string) {
        let own = letName;
        return own != null && own == name;
    }

    method(string) recursionHint() {
        return if (flow.lambda != null) " ; une fonction qui s'appelle elle-même s'écrit avec « method »" else "";
    }

    // Si e est le nom d'un enum (et pas une variable du même nom), renvoie cet enum.
    method(TypeSymbol?) enumNamed(e: Expr) {
        let name = match (e.kind) { Variable(name) => name; else => null; };
        if (name == null || flow.find(name) != null) { return null; }
        let owner = flow.owner;
        if (owner != null && owner.findField(name) != null) { return null; }
        let symbol = program.here.findType(name);
        return if (symbol != null && symbol.isEnum()) symbol else null;
    }

    // Enum.Cas ou Enum.Cas(valeurs) ; `args` est null sans parenthèses.
    method(Value) checkCase(span: Span, owner: TypeSymbol, name: Name, args: Value[]?) {
        if (program.isAmbiguous(owner.name(), span, false)) { return invalid(span); }
        let which = owner.findCase(name.text);
        if (which == null) {
            error(name.span, "l'enum « ${owner.name()} » n'a pas de cas « ${name.text} »");
            return invalid(span);
        }
        let values = if (args != null) args else [];
        let expected = which.fields.length;
        if (args != null && expected == 0) {
            error(name.span, "« ${name.text} » ne transporte pas de données ; écrivez ${owner.name()}.${name.text}");
        } else if (values.length != expected) {
            error(name.span, "« ${name.text} » attend ${expected} valeur${plural(expected)}, ${values.length} "
                + "reçue${plural(values.length)} : ${owner.name()}.${caseText(which)}");
        } else {
            for (var i = 0; i < expected; i++) {
                let field = which.fields[i];
                coerceOrError(values[i], field.type, "donnée « ${field.decl.name.text} » de « ${name.text} »");
            }
        }
        return newValue(span, owner.type, ValueKind.Case(which, values));
    }

    method(Value) checkField(e: Expr, baseExpr: Expr, name: Name) {
        let owner = enumNamed(baseExpr);
        if (owner != null) { return checkCase(e.span, owner, name, null); }
        let isThis = match (baseExpr.kind) { This => true; else => false; };
        let base = if (isThis) readThis(baseExpr.span) else checkValue(baseExpr);
        if (base.type == types.error) { return invalid(e.span); }
        let type = underlying(base.type);
        let builtin = match (type.shape) { // a-t-il une méthode intégrée de ce nom ?
            String => stringMethod(name.text) != null;
            List => listMethod(name.text) != null;
            Map => mapMethodArgs(name.text) >= 0;
            else => null;
        };
        if (builtin != null) {
            if (name.text == "length") {
                if (!checkNotNull(base)) { return invalid(e.span); }
                return newValue(e.span, types.intType, ValueKind.Length(base));
            }
            error(name.span, if (builtin) "« ${name.text} » est une méthode ; pour l'appeler, écrivez ${name.text}()"
                else "« ${typeName(type)} » n'a pas de champ « ${name.text} »");
            return invalid(e.span);
        }
        let symbol = type.symbol;
        if (symbol == null) {
            error(name.span, "« ${typeName(type)} » n'a pas de champs");
            return invalid(e.span);
        }
        let field = symbol.findField(name.text);
        if (field == null) {
            if (symbol.hasMethod(name.text)) {
                if (!checkNotNull(base)) { return invalid(e.span); }
                return checkTarget(e, name, e.span, symbol, if (isThis) null else base);
            }
            let hint = if (symbol.isEnum()) " ; les données d'un cas se lisent avec « match »" else "";
            error(name.span, "« ${symbol.name()} » n'a pas de champ « ${name.text} »${hint}");
            return invalid(e.span);
        }
        if (!checkNotNull(base)) { return newValue(e.span, field.type, ValueKind.Invalid); }
        if (isThis) { flow.checkFieldRead(e, field, name.span); }
        return newValue(e.span, field.type, ValueKind.Field(base, field));
    }

    method(Value) checkObject(span: Span, name: Name, given: FieldValue[]) {
        let symbol = program.here.findType(name.text);
        let values = given.map(f => checkValue(f.value));
        if (symbol == null) {
            error(name.span, "type inconnu « ${name.text} »${program.suggestImport(name.text)}");
            return invalid(span);
        }
        if (program.isAmbiguous(name.text, name.span, false)) { return invalid(span); }
        if (symbol.isEnum()) {
            error(name.span, "« ${name.text} » est un enum ; écrivez ${name.text}.Cas");
            return invalid(span);
        }
        let fields: GivenField[] = [];
        let result = newValue(span, symbol.type, ValueKind.Object(symbol, fields));
        if (symbol.constructors.length > 0) {
            error(name.span, "« ${name.text} » a un constructeur ; créez l'objet avec ${name.text}(...)");
            for (let c in symbol.constructors) {
                c.module.source.note(c.decl.name.span, "constructeur : ${signature(c)}");
            }
            return result;
        }
        for (var i = 0; i < given.length; i++) {
            let text = given[i].name.text;
            let at = given[i].name.span;
            let field = symbol.findField(text);
            if (field == null) {
                error(at, "« ${name.text} » n'a pas de champ « ${text} »");
            } else {
                for (let other in fields) {
                    if (other.field == field) { error(at, "champ « ${text} » donné deux fois"); }
                }
                coerceOrError(values[i], field.type, "champ « ${text} »");
            }
            fields.push(GivenField { name: given[i].name, field: field, value: values[i] });
        }
        let missing = symbol.fields.filter(f => f.decl.value == null && !isNullable(f.type) // T? vaut null par défaut
            && !fields.any(g => g.field == f)).map(f => f.decl.name.text);
        if (missing.length > 0) { error(name.span, "valeur manquante pour : ${missing.join(", ")}"); }
        return result;
    }

    // --- Fonctions rangées dans des valeurs ---
    // Une fonction x => ... prend ses types dans le contexte, comme un littéral [] : son corps n'est donc analysé
    // qu'une fois ce contexte connu, avec les variables visibles là où elle est écrite. Si tous ses paramètres sont
    // typés, il l'est tout de suite, et ses valeurs renvoyées s'adaptent ensuite au type attendu, comme les cas d'un
    // match.

    method(Value) checkLambda(l: Lambda) {
        flow.remember(l);
        let result = newValue(l.span, types.lambdaType, ValueKind.Lambda(l));
        let known: Type[] = [];
        for (let p in l.params) {
            let written = p.type;
            let type = if (written != null) program.resolve(written, false) else null;
            l.paramTypes.push(type);
            if (type != null) { known.push(type); }
        }
        if (known.contains(types.error)) { result.type = types.error; }
        if (known.length < l.params.length || result.type == types.error) { return result; }
        let type = checkBody(l, known, null);
        if (type != null) { result.type = if (type == types.error) type else types.function(known, type); }
        return result;
    }

    // Une méthode est désignée par son nom, sans parenthèses. `base` : son objet, ou null pour une méthode globale ou
    // de « this ».
    method(Value) checkTarget(source: Expr?, name: Name, span: Span, owner: TypeSymbol?, base: Value?) {
        let all = if (owner != null) owner.methods else program.here.methods;
        let l = Lambda {
            span: span, source: source, target: Name { text: name.text, span: span }, owner: owner,
            candidates: all.filter(m => m.decl.name.text == name.text)
        };
        flow.remember(l);
        if (base != null) {
            l.bound = Variable { name: "objet", span: base.span, type: base.type, owner: flow.lambda };
            l.boundValue = base;
        }
        let result = newValue(span, types.lambdaType, ValueKind.Lambda(l));
        if (l.candidates.length > 1) { return result; } // le contexte choisira la surcharge
        let only = l.candidates[0];
        if (only.result == types.error || only.params.contains(types.error)) { result.type = types.error; }
        else { fillTarget(result, l, only.params, null); }
        return result;
    }

    // Donne à une méthode désignée par son nom le corps x => méthode(x).
    method fillTarget(v: Value, l: Lambda, params: Type[], result: Type?) {
        l.returns = [];
        l.variables = params.map(p => Variable { name: "x", span: l.span, type: p, isParam: true, owner: l });
        let errors = program.here.module.source.report.errors;
        let type = checkBody(l, params, result);
        if (program.here.module.source.report.errors != errors) { v.type = types.error; } // une seule pour ce nom
        else if (type == null) { v.type = types.lambdaType; }
        else { v.type = if (type == types.error) type else types.function(params, type); }
    }

    // L'appel méthode(x), sur le bon objet.
    method(Value) callTarget(l: Lambda) {
        let bound = l.bound;
        let receiver = if (bound != null) flow.read(bound, l.span)
            else if (l.owner != null) checkThis(l.span) else null;
        let args = l.variables.map(x => flow.read(x, l.span));
        return Calls { checker: this }.call(l.span, l.target!, receiver, args);
    }

    // Analyse le corps avec ces types de paramètres. Voir settleReturns pour `result` et ce qui est renvoyé.
    method(Type?) checkBody(l: Lambda, params: Type[], result: Type?) {
        let before = flow.save();
        let visible = flow.scope;
        let outer = flow.lambda;
        if (l.source != null && l.source == flow.storedValue) { // personne ne l'appellera avant
            flow.isSet[flow.storedField] = true;
        }
        flow.scope = l.scope.copy();
        for (var i = 0; i < l.scope.length; i++) { l.scope[i].isNonnull = l.nonnull[i]; }
        flow.lambda = l;
        let start = flow.scope.length;
        for (var i = 0; i < l.params.length; i++) {
            let x = flow.add(l.params[i].name, params[i], start);
            x.isParam = true;
            l.variables.push(x);
        }
        l.isChecked = true;
        let block = l.block;
        if (block != null) {
            let statements = Statements(this).check(block, start);
            if (!statements.ends) { l.mayFall = true; }
            l.statements = statements;
        } else {
            let body = l.body;
            let value = if (body != null) check(body) else callTarget(l);
            if (value.type != types.voidType) { l.returns.push(value); }
            l.value = value;
        }
        let settled = settleReturns(l, result);
        flow.lambda = outer;
        flow.scope = visible;
        flow.restore(before);
        return settled;
    }

    // Fixe le type renvoyé : `result` s'il est connu, sinon le type commun aux valeurs renvoyées, ou null si c'est au
    // contexte de décider (null, [] ou x => ...).
    method(Type?) settleReturns(l: Lambda, result: Type?) {
        let value = l.value;
        let block = l.block;
        let end = if (block != null) block.close else value!.span;
        if (result == null) {
            if (l.returns.length == 0) { return types.voidType; }
            let common = unify(l.returns, l.span, "les valeurs renvoyées par une fonction");
            if (common == types.error) { return common; }
            let isKnown = common != types.untypedType;
            if (l.mayFall) {
                error(end, "cette fonction peut se terminer sans renvoyer de valeur"
                    + "${if (isKnown) " de type « ${typeName(common)} »" else ""}");
            }
            return if (isKnown) common else null;
        }
        if (result == types.error) { return result; }
        if (result == types.voidType) {
            if (value == null) {
                if (l.returns.length > 0) {
                    error(l.returns[0].span, "la fonction attendue ici ne renvoie aucune valeur ; écrivez « return; »");
                }
            } else if (value.type != types.voidType && value.type != types.error && !isCall(value)) {
                error(value.span, "la fonction attendue ici ne renvoie aucune valeur : cette expression n'a aucun "
                    + "effet");
            }
            return result;
        }
        if (value == null && l.mayFall) {
            error(end, "cette fonction peut se terminer sans renvoyer de valeur de type « ${typeName(result)} »");
        }
        if (value != null && value.type == types.voidType) {
            error(end, "valeur renvoyée : « ${typeName(result)} » attendu, mais cet appel ne renvoie aucune valeur");
        }
        for (let r in l.returns) { coerceOrError(r, result, "valeur renvoyée"); }
        return result;
    }

    method adaptLambda(v: Value, l: Lambda, type: Type) {
        match (type.shape) {
            Function(params, result) => {
                if (l.target != null) { fillTarget(v, l, params, result); }
                else if (!l.isChecked) { checkBody(l, params, result); }
                else if (result != types.voidType) { for (let r in l.returns) { coerce(r, result); } }
            }
            else => {}
        }
        v.type = type;
    }

    // Pourquoi le type de cette fonction est encore inconnu.
    method(string) whyPending(v: Value) {
        let l = lambdaOf(v);
        if (l == null) { return "impossible de deviner le type de cette fonction"; }
        let target = l.target;
        if (target != null) {
            return "« ${target.text} » a plusieurs surcharges ; précisez le type attendu : let f: (type) => type = "
                + target.text;
        }
        if (l.isChecked) {
            return "impossible de deviner le type renvoyé par cette fonction ; précisez le type de la variable";
        }
        let params: string[] = [];
        for (var i = 0; i < l.params.length; i++) {
            let type = l.paramTypes[i];
            params.push("${l.params[i].name.text}: ${if (type != null) typeName(type) else "type"}");
        }
        return "impossible de deviner le type des paramètres ; précisez-le : (${params.join(", ")}) => ...";
    }

    method explainLambda(v: Value, l: Lambda, type: Type, what: string) {
        let wanted = underlying(type);
        match (wanted.shape) {
            Function(params, result) => {
                let start = "${what} : « ${typeName(wanted)} » attendu";
                let target = l.target;
                if (target != null) {
                    error(v.span, "${start}, ce qui ne convient pas à « ${target.text} »");
                    for (let m in l.candidates) {
                        m.module.source.note(m.decl.name.span,
                            "méthode : ${signature(m)}, qui renvoie « ${typeName(m.result)} »");
                    }
                    return;
                }
                let count = l.params.length;
                if (count != params.length) {
                    error(v.span, "${start}, mais cette fonction a ${count} paramètre${plural(count)}");
                    return;
                }
                for (var i = 0; i < count; i++) {
                    let written = l.paramTypes[i];
                    let name = l.params[i].name;
                    if (written != null && written != params[i]) {
                        error(name.span, "${start} ; le paramètre « ${name.text} » doit donc être de type "
                            + "« ${typeName(params[i])} »");
                        return;
                    }
                }
                let errors = program.here.module.source.report.errors;
                settleReturns(l, result); // la faute vient d'une valeur renvoyée
                if (program.here.module.source.report.errors == errors) {
                    error(v.span, "${what} : « ${typeName(type)} » attendu, « ${typeName(v.type)} » reçu");
                }
            }
            else => error(v.span, "${what} : « ${typeName(type)} » attendu, mais ceci est une fonction${callHint(v)}");
        }
    }

    // --- Conversions ---

    // Remplace v par sa conversion vers ce type, s'il y en a une.
    method(bool) coerce(v: Value, type: Type) {
        if (conversionCost(v, type) < 0) { return false; }
        if (v.type == type || v.type == types.error || type == types.error) { return true; }
        match (v.kind) {
            Adapt(value) => {
                v.type = value.type;
                v.kind = value.kind;
                return coerce(v, type);
            }
            else => {}
        }
        let choices = branches(v);
        if (choices != null) {
            for (let c in choices) { coerce(c, type); }
            v.type = type;
            return true;
        }
        if (isNullLiteral(v)) {
            v.type = type;
            return true;
        }
        if (isNullable(type)) {
            coerce(v, underlying(type));
            adapt(v, type);
            return true;
        }
        match (v.kind) {
            Lambda(lambda) => adaptLambda(v, lambda, type);
            List(elements) => {
                match (type.shape) {
                    List(element) => { for (let x in elements) { coerce(x, element); } }
                    else => { v.kind = ValueKind.Map([], []); } // [] : dictionnaire vide
                }
                v.type = type;
            }
            Map(keys, values) => {
                match (type.shape) {
                    Map(value, key) => {
                        for (let k in keys) { coerce(k, key); }
                        for (let x in values) { coerce(x, value); }
                    }
                    else => {}
                }
                v.type = type;
            }
            Integer(value) => {
                v.kind = ValueKind.Decimal(double(value));
                v.type = type;
            }
            else => {
                if (type == types.floatType && isFlexible(v)) { retypeFlexible(v); } else { adapt(v, type); }
            }
        }
        return true;
    }

    method adapt(v: Value, type: Type) {
        v.kind = ValueKind.Adapt(newValue(v.span, v.type, v.kind));
        v.type = type;
    }

    method retypeFlexible(v: Value) {
        match (v.kind) {
            Decimal(value) => {
                if (double(float(value)) > 1e39) { error(v.span, "nombre trop grand pour le type float"); }
            }
            Unary(op, operand) => retypeFlexible(operand);
            Binary(op, left, right) => {
                retypeFlexible(left);
                retypeFlexible(right);
            }
            else => {}
        }
        v.type = types.floatType;
    }

    method(bool) coerceOrError(v: Value, type: Type, what: string) {
        if (coerce(v, type)) { return true; }
        match (v.kind) { // désigne l'élément fautif
            List(elements) => {
                match (type.shape) {
                    List(element) => {
                        for (let x in elements) {
                            if (!coerceOrError(x, element, "élément de tableau")) { return false; }
                        }
                    }
                    else => {}
                }
            }
            Map(keys, values) => {
                match (type.shape) {
                    Map(value, key) => {
                        for (var i = 0; i < keys.length; i++) {
                            if (!coerceOrError(keys[i], key, "clé de dictionnaire")
                                || !coerceOrError(values[i], value, "valeur de dictionnaire")) { return false; }
                        }
                    }
                    else => {}
                }
            }
            Match(choice) => { for (let x in choice.values) { if (!coerceOrError(x, type, what)) { return false; } } }
            If(condition, values) => { for (let x in values) { if (!coerceOrError(x, type, what)) { return false; } } }
            Lambda(lambda) => {
                explainLambda(v, lambda, type, what);
                return false;
            }
            else => {}
        }
        let to = typeName(type);
        let from = typeName(v.type);
        if (isNumeric(v.type) && isNumeric(type)) {
            error(v.span, "${what} : « ${to} » attendu, « ${from} » reçu ; conversion explicite : ${to}(...)");
        } else if (isNullable(v.type) && underlying(v.type) == type) {
            error(v.span, "${what} : « ${to} » attendu, mais cette valeur ${nullAdvice(v)}");
        } else if (v.type == types.nullType) {
            error(v.span, "${what} : « ${to} » ne peut pas être null ; déclarez le type « ${to}? »");
        } else if (type == types.stringType && isPrintable(v.type)) {
            error(v.span, "${what} : « string » attendu, « ${from} » reçu ; utilisez string(...) ou \"\${...}\"");
        } else {
            error(v.span, "${what} : « ${to} » attendu, « ${from} » reçu");
        }
        return false;
    }

    // Type commun à plusieurs valeurs : celui, parmi leurs types, vers lequel toutes se convertissent. 1 et 2.5 ont pour
    // type commun double. Il n'y en a deux possibles que si des littéraux décimaux, qui s'adaptent, accompagnent un
    // float : c'est alors float, quels que soient leur nombre et leur ordre. Convertit les valeurs vers ce type.
    // Renvoie untypedType si le contexte doit décider ([], null).
    method(Type) unify(values: Value[], span: Span, what: string) {
        if (values.any(v => v.type == types.error)) { return types.error; }
        let hasNull = values.any(v => mayBeNull(v));
        let candidates: Type[] = [];
        for (let v in values) {
            let type = v.type;
            if (type == types.nullType || type == types.untypedType || type == types.lambdaType) { continue; }
            if (!candidates.contains(type)) { candidates.push(type); }
            let wider = if (hasNull) types.nullable(type) else type;
            if (!candidates.contains(wider)) { candidates.push(wider); }
        }
        if (candidates.length == 0) { return types.untypedType; }
        var best: Type? = null;
        for (let c in candidates) {
            if (values.all(v => conversionCost(v, c) >= 0) && (best == null || holdsFloat(c))) { best = c; }
        }
        if (best != null) {
            for (let v in values) { coerce(v, best); }
            return best;
        }
        let first = values[0];
        for (let v in values) {
            if (v == first || conversionCost(v, first.type) >= 0 || conversionCost(first, v.type) >= 0) { continue; }
            error(v.span, "${what} doivent avoir le même type : « ${typeName(first.type)} » et « ${typeName(v.type)} »");
            return types.error;
        }
        error(span, "${what} n'ont pas de type commun");
        return types.error;
    }

    // --- Valeurs null et affichage ---

    method(bool) checkNotNull(v: Value) {
        if (!isNullable(v.type)) { return true; }
        error(v.span, "cette valeur de type « ${typeName(v.type)} » ${nullAdvice(v)}");
        return false;
    }

    // Fin de message pour une valeur T? utilisée comme un T.
    method(string) nullAdvice(v: Value) {
        let variable = localOf(v);
        if (variable == null || variable.isWeak) {
            return "peut être null ; copiez-la dans une variable « let » pour la tester, ou utilisez « ! »";
        }
        if (variable.writtenByLambda) {
            return "peut être null, et une fonction « => » la modifie ; copiez-la dans une variable « let » pour la "
                + "tester, ou utilisez « ! »";
        }
        return "peut être null ; testez-la avec « != null » ou utilisez « ! »";
    }

    // Complète un message quand une méthode a été nommée sans être appelée.
    method(string) callHint(v: Value) {
        let l = lambdaOf(v);
        let target = if (l != null) l.target else null;
        if (target == null) { return ""; }
        return " ; « ${target.text} » est une méthode : pour l'appeler, écrivez ${target.text}()";
    }

    method(bool) checkPrintable(v: Value) {
        if (isPrintable(v.type)) { return true; }
        let hint = if (isNullable(v.type) && isPrintable(underlying(v.type))) " ; testez d'abord qu'elle n'est pas null"
            else callHint(v);
        error(v.span, "une valeur de type « ${typeName(v.type)} » ne peut pas être affichée${hint}");
        return false;
    }

    // Transforme v en chaîne : "${v}". Une valeur déjà de type string reste telle quelle.
    method makeString(v: Value) {
        if (v.type == types.stringType || v.type == types.error) { return; }
        v.kind = ValueKind.Insert([newValue(v.span, v.type, v.kind)]);
        v.type = types.stringType;
    }
}

// La fonction x => ... écrite par cette expression, pas encore analysée ; null si c'est autre chose.
method(Lambda?) newLambda(e: Expr) {
    return match (e.kind) {
        Lambda(params, body) => Lambda { span: e.span, source: e, params: params, body: body };
        LambdaBlock(params, body) => Lambda { span: e.span, source: e, params: params, block: body };
        else => null;
    };
}

method(string) plural(count: int) { return if (count > 1) "s" else ""; }

// Cercle(rayon: double)
method(string) caseText(c: CaseSymbol) {
    if (c.fields.length == 0) { return c.name.text; }
    return "${c.name.text}(${c.fields.map(f => "${f.decl.name.text}: ${typeName(f.type)}").join(", ")})";
}

private method(bool) isIntegerLiteral(v: Value) { return match (v.kind) { Integer => true; else => false; }; }

// Deux clés écrites dans le programme sont-elles égales ?
private method(bool) sameConstant(a: Value, b: Value) {
    return match (a.kind) {
        Integer(x) => match (b.kind) { Integer(y) => x == y; else => false; };
        Character(x) => match (b.kind) { Character(y) => x == y; else => false; };
        Boolean(x) => match (b.kind) { Boolean(y) => x == y; else => false; };
        Text(x) => match (b.kind) { Text(y) => x == y; else => false; };
        Case(x, args) => match (b.kind) { Case(y, others) => x == y; else => false; };
        else => false;
    };
}
