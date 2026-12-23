// Les conversions implicites. Seules celles qui élargissent le type sont permises : int vers double, T vers T?.
import ast;
import flow;
import type;
import typed;

// Un littéral décimal, ou un calcul entre littéraux décimaux, n'a pas de précision imposée : il vaut double par
// défaut mais devient float là où un float est attendu.
method(bool) isFlexible(v: Value) {
    return match (v.kind) {
        Decimal => true;
        Unary(op, operand) => op == Op.Negate && isFlexible(operand);
        Binary(op, left, right) => isDouble(v.type) && isFlexible(left) && isFlexible(right);
        else => false;
    };
}

// Les valeurs entre lesquelles choisit un « match » ou un « if », null pour le reste.
method(Value[]?) branches(v: Value) {
    return match (v.kind) {
        Match(choice) => choice.values;
        If(condition, values) => values;
        else => null;
    };
}

// Cette valeur peut-elle être null ? À demander avant de la convertir vers le type attendu.
method(bool) mayBeNull(v: Value) {
    let choices = branches(v);
    if (choices != null && choices.any(c => mayBeNull(c))) { return true; }
    return match (v.type.shape) { Null, Nullable => true; else => false; };
}

// Coût de la conversion implicite vers ce type ; -1 si elle est interdite.
method(int) conversionCost(v: Value, to: Type) {
    if (v.type == to || isError(v.type) || isError(to)) { return 0; }
    match (v.kind) {
        Adapt(value) => return conversionCost(value, to);
        else => {}
    }
    let choices = branches(v);
    if (choices != null) { return worstCost(choices, to); } // chaque valeur s'adapte au type attendu
    match (to.shape) {
        Nullable(base) => {
            if (isNullLiteral(v)) { return 0; }
            return if (isNullable(v.type)) -1 else oneMore(conversionCost(v, base));
        }
        else => {}
    }
    return match (v.kind) {
        Lambda(lambda) => lambdaCost(lambda, to);
        // Un littéral s'adapte élément par élément. Une variable T[], jamais : le tableau est partagé, et son autre
        // propriétaire compte sur son type.
        List(elements) => match (to.shape) {
            List(element) => worstCost(elements, element);
            Map => if (elements.length > 0) -1 else 0; // [] : dictionnaire vide
            else => -1;
        };
        Map(keys, values) => match (to.shape) {
            Map(value, key) => worst(worstCost(keys, key), worstCost(values, value));
            else => -1;
        };
        Integer => match (to.shape) { Float => 1; Double => 2; else => -1; };
        else => if (isDouble(v.type) && isFloat(to) && isFlexible(v)) 1 else typeCost(v.type, to);
    };
}

// Le même coût quand seul le type de la valeur est connu.
private method(int) typeCost(from: Type, to: Type) {
    if (from == to || isError(from) || isError(to)) { return 0; }
    return match (to.shape) {
        Nullable(base) => if (isNullable(from)) -1 else oneMore(typeCost(from, base));
        Float => match (from.shape) { Int => 3; else => -1; };
        Double => match (from.shape) { Int => 4; Float => 3; else => -1; };
        else => -1;
    };
}

private method(int) oneMore(cost: int) { return if (cost < 0) -1 else cost + 1; }

private method(int) worst(a: int, b: int) { return if (a < 0 || b < 0) -1 else if (a > b) a else b; }

private method(int) worstCost(values: Value[], to: Type) {
    var result = 0;
    for (let v in values) {
        result = worst(result, conversionCost(v, to));
        if (result < 0) { return -1; }
    }
    return result;
}

private method(int) lambdaCost(l: Lambda, to: Type) {
    match (to.shape) {
        Function(params, result) => {
            if (l.target != null) { return targetCost(l, params, result); }
            if (l.params.length != params.length) { return -1; }
            for (var i = 0; i < params.length; i++) {
                let type = l.paramTypes[i];
                if (type != null && type != params[i]) { return -1; }
            }
            if (!l.isChecked) { return 0; }
            let value = l.value;
            if (value != null) { return returnCost(value, result); }
            if (l.returns.length == 0 && !l.mayFall) { return 0; } // ne se termine jamais
            return if (isVoid(result) != (l.returns.length == 0)) -1 else worstCost(l.returns, result);
        }
        else => return -1;
    }
}

// Une méthode désignée par son nom : celle de ses surcharges qui convient le mieux.
private method(int) targetCost(l: Lambda, params: Type[], result: Type) {
    var best = -1;
    for (let m in l.candidates) {
        if (m.params.length != params.length) { continue; }
        // Une valeur renvoyée peut être ignorée.
        var cost = if (isVoid(result)) (if (isVoid(m.result)) 0 else 1) else if (isVoid(m.result)) -1
            else typeCost(m.result, result);
        for (var i = 0; i < params.length; i++) { cost = worst(cost, typeCost(params[i], m.params[i])); }
        if (cost >= 0 && (best < 0 || cost < best)) { best = cost; }
    }
    return best;
}

private method(int) returnCost(v: Value, result: Type) {
    if (isVoid(result)) { return if (isVoid(v.type)) 0 else if (isCall(v)) 1 else -1; }
    return if (isVoid(v.type)) -1 else conversionCost(v, result);
}

// Un appel, dont la valeur peut être ignorée.
method(bool) isCall(v: Value) { return match (v.kind) { Call, Builtin, Apply => true; else => false; }; }

method(Lambda?) lambdaOf(v: Value) { return match (v.kind) { Lambda(lambda) => lambda; else => null; }; }

// Celle dont il faut parler si le type de v est inconnu : pour un « if » ou un « match », une de ses valeurs.
method(Value) untypedValue(v: Value) {
    let choices = branches(v);
    if (choices == null || choices.length == 0) { return v; }
    for (let c in choices) {
        let inner = untypedValue(c);
        if (match (inner.type.shape) { Null => false; else => true; }) { return inner; }
    }
    return choices[0];
}

private method(bool) isError(type: Type) { return match (type.shape) { Error => true; else => false; }; }
private method(bool) isFloat(type: Type) { return match (type.shape) { Float => true; else => false; }; }
private method(bool) isDouble(type: Type) { return match (type.shape) { Double => true; else => false; }; }
