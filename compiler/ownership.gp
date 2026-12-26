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
