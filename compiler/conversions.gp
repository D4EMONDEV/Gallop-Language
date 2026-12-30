// Les conversions implicites. Seules celles qui élargissent le type sont permises : int vers double, T vers T?, Chien vers
// Animal si la classe Chien implémente cette interface.
import ast;
import declarations;
import flow;
import generics;
import source;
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

// Les valeurs entre lesquelles choisit un « match », un « if » ou un « ?? », null pour le reste.
method(Value[]?) branches(v: Value) {
    return match (v.kind) {
        Match(choice) => choice.values;
        If(condition, values) => values;
        Otherwise(_, _, values) => values;
        OrLeave(_, _, values, _) => values;
        else => null;
    };
}

// Le nom, dans ValueKind.Builtin, de a + b entre tableaux, de leur suite 1..5 et des caractères d'un texte.
let JOIN = "+";
let RANGE = "gp_range";
let LETTERS = "gp_letters";
let NEW_RANGE = "gp_new_range"; // let r = 0..9;
let PLACE = "gp_place";     // le fichier et la ligne où l'on est, pour runtime/ranges.gp

// Les tableaux que réunit a + b + c, null pour le reste.
method(Value[]?) joinedParts(v: Value) {
    return if (v.kind is Builtin(_, name, parts) && name == JOIN) parts else null;
}

// Cette valeur peut-elle être null ? À demander avant de la convertir vers le type attendu.
method(bool) mayBeNull(v: Value) {
    let choices = branches(v);
    if (choices != null && choices.any(c => mayBeNull(c)) || guessesNullable(v)) { return true; }
    return match (v.type.shape) { Null, Nullable => true; else => false; };
}

// Coût de la conversion implicite vers ce type ; -1 si elle est interdite.
method(int) conversionCost(v: Value, to: Type) {
    if (v.type == to || isError(v.type) || isError(to)) { return 0; }
    if (v.kind is Adapt(value)) { return conversionCost(value, to); }
    let choices = branches(v);
    if (choices != null) { return worstCost(choices, to); } // chaque valeur s'adapte au type attendu
    if (to.shape is Nullable(base)) {
        if (isNullLiteral(v)) { return 0; }
        if (!guessesNullable(v)) { return if (isNullable(v.type)) typeCost(v.type, to) else oneMore(conversionCost(v, base)); }
    }
    let guess = v.guess;
    if (guess != null && mustGuessAgain(v, to)) { return guessCost(guess, to); }
    let parts = joinedParts(v);
    if (parts != null && isList(to)) {
        var cost = 0;
        for (let p in parts) { cost = worst(cost, copyCost(p, to)); }
        return cost;
    }
    return match (v.kind) {
        Lambda(lambda) => lambdaCost(lambda, to);
        // Un littéral s'adapte élément par élément. Une variable T[], jamais : le tableau est partagé, et son autre
        // propriétaire compte sur son type.
        List(elements) => match (to.shape) {
            List(element) => worstCost(elements, element);
            Fixed(element, size) => if (elements.length == size) oneMore(worstCost(elements, element)) else -1;
            Map => if (elements.length > 0) -1 else 0; // [] : dictionnaire vide
            else => -1;
        };
        Repeat(value, count) => match (to.shape) {
            List(element) => conversionCost(value, element);
            Fixed(element, size) => if (isSize(count, size)) oneMore(conversionCost(value, element)) else -1;
            else => -1;
        };
        Map(keys, values) => if (to.shape is Map(value, key)) worst(worstCost(keys, key), worstCost(values, value)) else -1;
        Integer => match (to.shape) { Float => 1; Double => 2; else => -1; };
        else => if (isDouble(v.type) && isFloat(to) && isFlexible(v)) 1 else typeCost(v.type, to);
    };
}

// Le coût de recopier les éléments de ce tableau dans un tableau de ce type. Contrairement au tableau lui-même, ils
// peuvent changer de type en route : un Chien[] se recopie dans un Animal[].
method(int) copyCost(v: Value, to: Type) {
    let cost = conversionCost(v, to);
    return if (cost >= 0 || !isRow(v.type)) cost else oneMore(typeCost(elementOf(v.type), elementOf(to)));
}

// Les types devinés pour cette valeur ne conviennent pas à celui-ci, ou il en manque : faut-il en chercher d'autres ?
method(bool) mustGuessAgain(v: Value, to: Type) {
    return v.type.shape is Untyped || typeCost(v.type, to) < 0;
}

// Le « ? » attendu est-il celui d'un T? à deviner ? Pour `let s: Score? = first(...)`, T est alors Score.
method(bool) guessesNullable(v: Value) {
    let guess = v.guess;
    return guess != null && isNullable(guess.result);
}

private method(int) guessCost(guess: Guess, to: Type) {
    let args = guess.argsFor(to) ?? return -1;
    var cost = typeCost(guess.replace(guess.result, args), to);
    for (let i, v in guess.values) {
        if (cost >= 0) { cost = worst(cost, conversionCost(v, guess.replace(guess.wanted[i], args))); }
    }
    return cost;
}

// Le même coût quand seul le type de la valeur est connu.
private method(int) typeCost(from: Type, to: Type) {
    if (from == to || mayMatch(from, to)) { return 0; }
    return match (to.shape) {
        Nullable(base) => if (!isNullable(from)) oneMore(typeCost(from, base)) else if (isA(underlying(from), base)) 1
            else -1;
        Class => if (isA(from, to)) distance(from.symbol!, to.symbol!)
            else if (to.isAbstract && isClass(from) && sameTemplate(from, to.symbol!) != null) 1
            else -1;
        Interface => if (isA(from, to)) 1 + distance(from.symbol!, giver(from.symbol!, to.symbol!))
            else if (to.isAbstract && sameTemplate(from, to.symbol!) != null) 1
            else -1;
        Float => if (from.shape is Int) 3 else -1;
        Double => match (from.shape) { Int => 4; Float => 3; else => -1; };
        else => -1;
    };
}

// Pour un Chiot, une méthode qui attend un Chien convient mieux que celle qui attend un Animal.
private method(int) distance(from: TypeSymbol, to: TypeSymbol) {
    return if (from == to) 0 else 1 + distance(from.parent!, to);
}

// La classe dont `type` tient cette interface. Elle est plus précise que l'interface, et passe donc devant.
private method(TypeSymbol) giver(type: TypeSymbol, wanted: TypeSymbol) {
    let line = type.line();
    for (let i in line.length - 1..0 by -1) { if (line[i].interfaces.contains(wanted)) { return line[i]; } }
    return type;
}

private method(bool) isSize(count: Value, size: int) {
    let known = constantOf(count);
    return known != null && known == size;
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
    if (to.shape is Function(params, result)) {
        if (l.target != null) { return targetCost(l, params, result); }
        if (l.params.length != params.length) { return -1; }
        for (let i, param in params) {
            let type = l.paramTypes[i];
            if (type != null && !mayMatch(type, param)) { return -1; }
        }
        if (!l.isChecked) { return 0; }
        let value = l.value;
        if (value != null) { return returnCost(value, result); }
        if (l.returns.length == 0 && !l.mayFall) { return 0; } // ne se termine jamais
        return if (isVoid(result) != (l.returns.length == 0)) -1 else worstCost(l.returns, result);
    }
    return -1;
}

// Une méthode désignée par son nom : celle de ses surcharges qui convient le mieux.
private method(int) targetCost(l: Lambda, params: Type[], result: Type) {
    var best = -1;
    for (let m in l.candidates) {
        if (m.params.length != params.length) { continue; }
        if (m.isTemplate()) {
            if (fitsTarget(l.program!, m, params, result) && best < 0) { best = 2; }
            continue;
        }
        // Une valeur renvoyée peut être ignorée.
        var cost = if (isVoid(result)) (if (isVoid(m.result)) 0 else 1) else if (isVoid(m.result)) -1
            else typeCost(m.result, result);
        for (let i, param in params) { cost = worst(cost, typeCost(param, m.params[i])); }
        if (cost >= 0 && (best < 0 || cost < best)) { best = cost; }
    }
    return best;
}

// Une version de cette méthode générique prend-elle ces paramètres et renvoie-t-elle ce résultat ?
private method(bool) fitsTarget(program: Declarations, m: MethodSymbol, params: Type[], result: Type) {
    let matcher = Matcher(program, m.args);
    matcher.fitTypes(m.params, params);
    if (!isVoid(result)) { matcher.fitType(m.result, result); }
    let args = matcher.all() ?? return false;
    let generics = Generics { program: program };
    let at = m.decl.name.span;
    for (let i, p in m.params) { if (typeCost(params[i], generics.replace(p, m.args, args, at)) < 0) { return false; } }
    if (isVoid(result) || isVoid(m.result)) { return isVoid(result); }
    return typeCost(generics.replace(m.result, m.args, args, at), result) >= 0;
}

private method(int) returnCost(v: Value, result: Type) {
    if (isVoid(result)) { return if (isVoid(v.type)) 0 else if (isCall(v)) 1 else -1; }
    return if (isVoid(v.type)) -1 else conversionCost(v, result);
}

// Un appel, dont la valeur peut être ignorée.
method(bool) isCall(v: Value) {
    return match (v.kind) {
        Call, Random, Apply => true;
        Builtin(_, name, _) => name != JOIN;
        Access(_, _, result) => isCall(bareOf(result));
        else => false;
    };
}

// Le nombre entier que donne cette expression, si on le connaît sans lancer le programme : 3, TAILLE, TAILLE - 1.
method(int?) constantOf(v: Value) {
    return match (literalOf(v).kind) {
        Integer(value) => value;
        Unary(op, operand) => calculate(Op.Subtract, if (op == Op.BitNot) -1 else 0, constantOf(operand));   // ~a vaut -1 - a
        Binary(op, left, right) => calculate(op, constantOf(left), constantOf(right));
        else => null;
    };
}

// De même, avec le code d'un caractère.
method(int?) codeOf(v: Value) {
    return if (literalOf(v).kind is Character(code)) code else constantOf(v);
}

// Le résultat de ce calcul entre entiers dépasse-t-il ce que contient un int ?
method(bool) goesTooFar(op: Op, a: int, b: int) {
    let most = 0x7FFFFFFFFFFFFFFF; let least = -most - 1;
    return match (op) {
        Add => if (b > 0) a > most - b else a < least - b;
        Subtract => if (b > 0) a < least + b else a > most + b;
        Multiply => if (a == 0 || b == 0) false else if (a == -1) b == least else if (b == -1) a == least
            else if (b > 0) a > most / b || a < least / b else a < most / b || a > least / b;
        Divide => a == least && b == -1;
        else => false;
    };
}

// Le message de ce calcul, le même que pendant l'exécution : voir panicFar, dans runtime/engine/start.gp.
method(string) whyTooFar(op: Op, a: int, b: int) {
    let isMore = match (op) { Add => a > 0; Subtract => a >= 0; Negate => true; else => (a < 0) == (b < 0); };
    return "${if (op == Op.Negate) "-(${b})" else "${a} ${opText(op)} ${b}"} est ${if (isMore) "trop grand" else "trop petit"} pour un « int ».\nPourquoi : un « int » "
        + "${if (isMore) "s'arrête à 9223372036854775807" else "commence à -9223372036854775808"}.\nSolution : prends un « double » : il va bien plus loin, mais arrondit les grands nombres.";
}

// Le résultat d'un calcul entre entiers ; null s'il n'en donne pas : comparaison, division par zéro, décalage négatif, ou s'il irait trop loin.
method(int?) calculate(op: Op, a: int?, b: int?) {
    if (a == null || b == null || goesTooFar(op, a, b)) { return null; }
    return match (op) {
        Add => a + b;
        Subtract => a - b;
        Multiply => a * b;
        Divide => if (b == 0) null else a / b;
        Modulo => if (b == 0) null else a % b;
        BitAnd => a & b;
        BitOr => a | b;
        BitXor => a ^ b;
        ShiftLeft => if (b < 0) null else a << b;
        ShiftRight => if (b < 0) null else a >> b;
        ShiftRightZero => if (b < 0) null else a >>> b;
        else => null;
    };
}

// La valeur d'une constante, ou l'expression elle-même.
method(Value) literalOf(v: Value) {
    return if (v.kind is Constant(symbol)) symbol.value! else v;
}

// Deux valeurs écrites dans le programme sont-elles égales ?
method(bool) sameConstant(first: Value, second: Value) {
    let b = literalOf(second);
    return match (literalOf(first).kind) {
        Integer(x) => b.kind is Integer(y) && x == y;
        Character(x) => b.kind is Character(y) && x == y;
        Boolean(x) => b.kind is Boolean(y) && x == y;
        Text(x) => b.kind is Text(y) && x == y;
        Case(x, args) => b.kind is Case(y, others) && x == y;
        else => readerOf(first) != null && readerOf(first) == readerOf(second);
    };
}

method(Lambda?) lambdaOf(v: Value) { return if (v.kind is Lambda(lambda)) lambda else null; }

// Celle dont il faut parler si le type de v est inconnu : pour un « if » ou un « match », une de ses valeurs.
method(Value) untypedValue(v: Value) {
    let choices = branches(v);
    if (choices == null || choices.length == 0) { return v; }
    for (let c in choices) {
        let inner = untypedValue(c);
        if (!(inner.type.shape is Null)) { return inner; }
    }
    return choices[0];
}

// Une DateTime du langage, et non un type du programme qui porte le même nom.
method(bool) isDate(type: Type) {
    let symbol = type.symbol;
    return symbol != null && symbol.module.isLibrary && symbol.name() == "DateTime";
}

// int.. ou char.. : voir runtime/ranges.gp.
method(bool) isRange(type: Type) {
    let symbol = type.symbol;
    return symbol != null && symbol.module.isLibrary && symbol.name().endsWith("..");
}

// Le type des valeurs de cette suite.
method(Type) stepOf(range: Type, types: Types) { return if (range.symbol!.name() == "int..") types.intType else types.charType; }

method(bool) isFloat(type: Type) { return type.shape is Float; }
private method(bool) isDouble(type: Type) { return type.shape is Double; }

test "les conversions les plus naturelles coûtent le moins" {
    let types = Types();
    let here = Span { start: 0, length: 1 };
    let one = newValue(here, types.intType, ValueKind.Integer(1));
    let count = newValue(here, types.intType, ValueKind.This);  // un int que l'on ne connaît pas d'avance
    check(conversionCost(one, types.intType) == 0);
    check(conversionCost(one, types.floatType) == 1);
    check(conversionCost(one, types.doubleType) == 2);
    check(conversionCost(one, types.nullable(types.doubleType)) == 3);
    check(conversionCost(count, types.floatType) == 3);
    check(conversionCost(count, types.doubleType) == 4);
    check(conversionCost(one, types.stringType) == -1);
    check(conversionCost(one, types.boolType) == -1);
}

test "une valeur qui peut être null ne se convertit pas en silence" {
    let types = Types();
    let here = Span { start: 0, length: 1 };
    let maybe = types.nullable(types.intType);
    let nothing = newValue(here, types.nullType, ValueKind.Null);
    check(conversionCost(nothing, maybe) == 0);
    check(conversionCost(nothing, types.intType) == -1);
    check(conversionCost(newValue(here, maybe, ValueKind.This), types.intType) == -1);
    check(mayBeNull(nothing));
    check(!mayBeNull(newValue(here, types.intType, ValueKind.Integer(0))));
}

test "un tableau écrit sur place s'adapte, une variable non" {
    let types = Types();
    let here = Span { start: 0, length: 1 };
    let items = [1, 2, 3].map(n => newValue(here, types.intType, ValueKind.Integer(n)));
    let written = newValue(here, types.list(types.intType), ValueKind.List(items));
    let variable = newValue(here, types.list(types.intType), ValueKind.This);
    let decimals = types.list(types.doubleType);
    check(conversionCost(written, decimals) == 2);
    check(conversionCost(variable, decimals) == -1);
    check(conversionCost(written, types.fixed(types.intType, 3)) == 1);
    check(conversionCost(written, types.fixed(types.intType, 4)) == -1);
    let zeros = newValue(here, types.list(types.intType), ValueKind.Repeat(items[0], items[2]));    // [1; 3]
    check(conversionCost(zeros, types.fixed(types.intType, 3)) == 1);
    check(conversionCost(zeros, types.fixed(types.intType, 2)) == -1);
}

test "calcule un nombre connu d'avance" {
    let types = Types();
    let here = Span { start: 0, length: 1 };
    let number = (n: int) => newValue(here, types.intType, ValueKind.Integer(n));
    let result = (op: Op, a: int, b: int) =>
        constantOf(newValue(here, types.intType, ValueKind.Binary(op, number(a), number(b))));
    check(result(Op.Subtract, 16, 1)! == 15);
    check(result(Op.Divide, -7, 2)! == -3);
    check(result(Op.Modulo, -7, 2)! == -1);
    check(result(Op.Divide, 7, 0) == null);
    check(result(Op.Less, 1, 2) == null);
    check(result(Op.BitAnd, 12, 10)! == 8 && result(Op.BitOr, 12, 10)! == 14 && result(Op.BitXor, 12, 10)! == 6);
    check(result(Op.ShiftLeft, 1, 63)! < 0 && result(Op.ShiftLeft, 1, 64)! == 0 && result(Op.ShiftLeft, 1, -1) == null);
    check(result(Op.ShiftRight, -8, 1)! == -4 && result(Op.ShiftRight, -8, 99)! == -1 && result(Op.ShiftRightZero, -8, 61)! == 7);
    check(constantOf(newValue(here, types.intType, ValueKind.Unary(Op.BitNot, number(5))))! == -6);
    check(constantOf(newValue(here, types.intType, ValueKind.Unary(Op.Negate, number(5))))! == -5);
    check(constantOf(newValue(here, types.charType, ValueKind.Character(65))) == null);
    check(codeOf(newValue(here, types.charType, ValueKind.Character(65)))! == 65);
}
