// Ce que le JSON sait représenter : la façon dont un type s'écrit, et ce qui l'en empêche.
import ast;
import conversions;
import type;

// Les types que fournit runtime/json.gp et runtime/library.gp, et qui ont leur propre écriture.
method(bool) isJson(type: Type) { return isProvided(type, "Json"); }
method(bool) isJsonDate(type: Type) { return isProvided(type, "DateTime"); }

private method(bool) isProvided(type: Type, name: string) {
    let s = type.symbol;
    return s != null && s.module.isLibrary && s.name() == name;
}

// Un champ « private » ou « protected » ne sort pas de son type, et une référence faible mène à un objet qui a sa place ailleurs.
method(bool) isInJson(f: FieldSymbol) { return !f.decl.isPrivate && !f.decl.isProtected && !f.isWeak(); }

// Le nom de ce champ dans un texte JSON.
method(string) jsonName(f: Field) { return f.json?.text ?? f.name.text; }

// Un champ absent du texte garde sa valeur de départ, ou vaut null.
method(bool) needsJson(f: FieldSymbol) { return f.needsValue() && !isJson(f.type); }

// Les clés d'un objet sont toujours des textes.
method(bool) isJsonKey(type: Type) {
    return match (type.shape) {
        String, Char, Int, Bool, Enum, Error, Param => true;     // un enum avec des données n'est jamais une clé
        else => false;
    };
}

// Ce qui empêche de lire (ou d'écrire) une valeur de ce type : la fin d'un message, après « dont ». Vide si c'est le type lui-même,
// null si rien ne l'empêche. `symbols` : tous les types du programme.
method(string?) whyNotJson(type: Type, isRead: bool, symbols: TypeSymbol[], seen: TypeSymbol[]) {
    let part = (inner: Type) => whyNotJson(inner, isRead, symbols, seen);
    match (type.shape) {
        Error, Param, Bool, Char, Int, Float, Double, String => return null;
        Nullable(base) => return part(base);
        Fixed(element, _) => return part(element);
        List(element) => return part(element);
        Map(value, key) => return if (!isJsonKey(key)) "les clés sont de type « ${typeName(key)} »" else part(value);
        Struct, Enum, Class, Interface => {}
        else => return "";
    }
    let s = type.symbol!;
    if (isJson(type) || isJsonDate(type) || !isNew(type, seen)) { return null; }
    if (s.module.isLibrary && !isStructural(type) || isRange(type)) { return ""; }
    if (s.isInterface() || s.isClass()) {
        if (isRead && (s.isInterface() || s.decl.isAbstract)) { return "les objets sont de plusieurs classes possibles : le texte ne dit pas laquelle"; }
        if (isRead && s.constructors.length > 0) { return "les objets se créent avec un constructeur"; }
        if (!isRead) { // un objet s'écrit avec tous ses champs, même ceux qu'ajoute sa classe
            for (let c in symbols) {
                if (c == s || !c.isClass() || c.decl.isAbstract || !c.isKindOf(s)) { continue; }
                let why = whyNotJson(c.type, isRead, symbols, seen);
                if (why != null) { return "certains objets sont de la classe « ${c.name()} »${if (why == "") "" else ", dont " + why}"; }
            }
        }
        if (s.isInterface() || !isRead && s.decl.isAbstract) { return null; }      // tout objet est d'une autre classe, déjà vue
    }
    for (let f in s.fields) {
        if (!isInJson(f)) { continue; }     // sa valeur de départ suffit : voir declarations.gp
        let why = part(f.type);
        if (why != null) { return "le champ « ${f.decl.name.text} » est de type ${partText(f.type, why)}"; }
    }
    // Un champ « weak » ne fait que désigner un autre objet : un objet qui n'a que lui s'écrit {}, comme s'il n'en avait aucun.
    let owned = s.fields.filter(f => !f.isWeak());
    if (owned.length > 0 && !owned.any(isInJson)) {
        let words = (if (owned.any(f => f.decl.isPrivate)) ["« private »"] else []) + (if (owned.any(f => f.decl.isProtected)) ["« protected »"] else []);
        return "aucun champ n'est visible : ils sont tous ${words.join(" ou ")}";
    }
    for (let c in s.cases) {
        for (let f in c.fields) {
            let why = part(f.type);
            if (why != null) { return "la donnée « ${f.decl.name.text} » de « ${c.name.text} » est de type ${partText(f.type, why)}"; }
        }
    }
    return null;
}

// Le type dont parle cette raison : celui des éléments d'un tableau, plutôt que le tableau.
method(Type) subjectOf(type: Type) {
    return match (type.shape) {
        Nullable(base) => subjectOf(base);
        List(element) => subjectOf(element);
        Fixed(element, _) => subjectOf(element);
        Map(value, key) => if (isJsonKey(key)) subjectOf(value) else type;
        else => type;
    };
}

private method(bool) isStructural(type: Type) { return match (type.shape) { Struct, Enum => true; else => false; }; }

private method(string) partText(type: Type, why: string) { return "« ${typeName(type)} »${if (why == "") "" else ", dont " + why}"; }

test "les types simples s'écrivent en JSON, pas les fonctions" {
    let types = Types();
    let why = (type: Type) => whyNotJson(type, true, [], []);
    check(why(types.list(types.nullable(types.intType))) == null);
    check(why(types.map(types.stringType, types.charType)) == null);
    check((why(types.map(types.stringType, types.doubleType)) ?? "") == "les clés sont de type « double »");
    check((why(types.list(types.function([], types.intType))) ?? "rien") == "");
    check(subjectOf(types.list(types.nullable(types.intType))) == types.intType);
}
