// Ce que l'on peut dire d'une valeur sans la calculer : qui la garde en vie, et ce que sa lecture peut changer. Les deux générateurs,
// celui de C et celui de code machine, s'en servent pour ne compter que les références nécessaires.
import ast;
import conversions;
import declarations;
import type;
import typed;

// Évaluer cette expression ne peut exécuter aucun code du programme, ni rien modifier : ce qui est lu avant elle reste valable.
method(bool) isSimple(v: Value) {
    if (isAlone(v)) { return true; }
    return match (v.kind) {
        Field(base, field) => !field.isWeak() && isSimple(base);
        Length(base) => isSimple(base);
        Index(base, index) => isSimple(base) && isSimple(index);
        Unary(_, operand) => isSimple(operand);
        Binary(_, left, right) => isSimple(left) && isSimple(right);
        Convert(value) => isSimple(value);
        else => false;
    };
}

// Le T que contient cette valeur T?, si c'est tout ce qu'elle fait ; sinon, elle-même.
method(Value) contentOrSelf(v: Value) {
    return if (v.kind is Adapt(inner) && inner.type == underlying(v.type)) inner else v;
}

// Une constante ou une variable : la lire deux fois donne deux fois la même chose.
method(bool) isAlone(v: Value) {
    return match (v.kind) {
        Integer, Decimal, Boolean, Character, Text, Null, This, Super, Constant => true;
        Local(variable) => !variable.isWeak;
        Static(symbol) => !symbol.isWeak();
        Case(_, args) => args.length == 0;
        else => false;
    };
}

// Ces deux expressions lisent-elles la même chose, au même endroit ? Seulement si l'on en est sûr.
method(bool) isSameReading(a: Value, b: Value) {
    if (!isSimple(a) || !isSimple(b)) { return false; }
    return match (a.kind) {
        Integer(n) => b.kind is Integer(m) && n == m;
        Boolean(x) => b.kind is Boolean(y) && x == y;
        Character(c) => b.kind is Character(d) && c == d;
        Text(s) => b.kind is Text(t) && s == t;
        This => b.kind is This;
        Local(variable) => b.kind is Local(other) && variable == other;
        Constant(symbol) => b.kind is Constant(other) && symbol == other;
        Static(symbol) => b.kind is Static(other) && symbol == other;
        Case(which, _) => b.kind is Case(other, _) && which == other;
        Field(base, field) => b.kind is Field(other, same) && field == same && isSameReading(base, other);
        Length(base) => b.kind is Length(other) && isSameReading(base, other);
        Index(base, index) => b.kind is Index(other, same) && isSameReading(base, other) && isSameReading(index, same);
        Binary(op, left, right) => b.kind is Binary(same, first, second) && op == same && isSameReading(left, first) && isSameReading(right, second);
        else => false;
    };
}

// Les morceaux d'un texte assemblé, y compris ceux de son premier morceau : (a + b) + c en a trois.
method(Value[]) piecesOf(v: Value) {
    if (v.kind is Insert(parts) && parts.length > 0) { return piecesOf(parts[0]) + parts.slice(1); }
    return [v];
}

// Ce qui suit `target` dans « s = s + x », ou dans « s = "${s}x" » ; null si cette valeur n'est pas de cette forme, ou si calculer la suite
// peut changer `target`. Il suffit alors d'ajouter la suite, comme avec « s += x » : le début du texte n'est pas recopié. `isTarget` reconnaît
// la lecture de `target`, quand elle n'a pas la même forme.
method(Value?) addedTo(target: Value, value: Value, isTarget: ((Value) => bool)?) {
    let pieces = piecesOf(value);
    if (pieces.length < 2 || !isText(pieces[0].type)) { return null; }
    if (if (isTarget != null) !isTarget(pieces[0]) else !isSameReading(target, pieces[0])) { return null; }
    let rest = pieces.slice(1);
    // Une variable que personne d'autre ne peut changer reste la même quoi que fasse la suite.
    let isSafe = isTarget == null && target.kind is Local(x) && !x.isShared && !x.writtenByLambda && !x.isChanged;
    if (!isSafe && !rest.all(p => isSimple(p) && showsAlone(p.type))) { return null; }
    if (rest.length == 1 && isText(rest[0].type)) { return rest[0]; }
    return Value { span: value.span, type: value.type, kind: ValueKind.Insert(rest) };
}
// L'afficher n'exécute aucun code du programme.
private method(bool) showsAlone(type: Type) { return match (type.shape) { String, Int, Float, Double, Bool, Char => true; else => false; }; }

method(bool) isPlace(v: Value) {
    return match (v.kind) { Local, This, Field, Index, Static => true; else => false; };
}

method(bool) isWeakPlace(v: Value) {
    return match (v.kind) {
        Local(variable) => variable.isWeak;
        Field(_, field) => field.isWeak();
        Static(symbol) => symbol.isWeak();
        else => false;
    };
}

method(Type[]) paramsOf(type: Type) { return if (type.shape is Function(params, _)) params else []; }

// Le texte de cette valeur, s'il est connu d'avance.
method(string?) knownText(v: Value) {
    return match (v.kind) {
        Text(value) => value;
        Character(code) => "${char(code)}";
        Constant(symbol) => if (let value = symbol.value) knownText(value) else null;
        else => null;
    };
}

// Colle ensemble les textes connus d'avance qui se suivent.
method(Value[]) joined(parts: Value[], type: Type) {
    let found: Value[] = [];
    var known: string? = null;
    for (let part in parts) {
        let text = knownText(part);
        if (text == null) {
            if (known != null) { found.push(Value { span: part.span, type: type, kind: ValueKind.Text(known) }); }
            known = null;
            found.push(part);
        } else { known = (known ?? "") + text; }
    }
    if (known != null) { found.push(Value { span: parts[0].span, type: type, kind: ValueKind.Text(known) }); }
    return found;
}
