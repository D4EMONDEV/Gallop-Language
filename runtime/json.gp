// Le JSON. Ce fichier s'ajoute, avec runtime/gallop_json.h, à un programme qui utilise l'un de ces noms.
//
// Le compilateur donne à trois fonctions un sens qu'elles n'ont qu'ici : gp_read_json<T[]>(texte) donne la valeur lue, seule dans
// un tableau, ou un tableau vide ; gp_write_json(valeur, marge) donne son texte, ou null ; gp_json_message() dit alors pourquoi.

// Un texte qui n'est pas du JSON, ou qui ne contient pas ce que l'on attend. « message » dit où, et pourquoi.
exception JsonError { message: string; }

// Une valeur dont on ne connaît pas la forme : doc["joueurs"][0]["nom"].text().
enum Json {
    Null, Bool(value: bool), Int(value: int), Double(value: double), Text(value: string), List(items: Json[]), Object(fields: Json[string])

    // Ce texte ; null si ce n'en est pas un.
    method(string?) text() { return if (this is Text(value)) value else null; }

    // Ce nombre entier ; null si ce n'en est pas un.
    method(int?) toInt() {
        return match (this) {
            Int(value) => value;
            Double(value) => if (value == floor(value) && abs(value) < 9007199254740992.0) int(value) else null;
            else => null;
        };
    }

    // Ce nombre, entier ou non ; null si ce n'en est pas un.
    method(double?) toDouble() {
        return match (this) { Int(value) => double(value); Double(value) => value; else => null; };
    }

    // Ce booléen, true ou false ; null si ce n'en est pas un.
    method(bool?) toBool() { return if (this is Bool(value)) value else null; }

    // Les éléments de ce tableau ; aucun si ce n'en est pas un.
    method(Json[]) items() { return if (this is List(items)) items else []; }

    // Les champs de cet objet, par leur nom ; aucun si ce n'en est pas un.
    method(Json[string]) fields() { return if (this is Object(fields)) fields else []; }

    // Est-ce null, ou un champ absent ?
    method(bool) isNull() { return this is Null; }

    // Le texte JSON de cette valeur, sur une seule ligne.
    method(string) toString() { return toJson(this); }

    // doc["nom"] et doc[0] ; Json.Null s'il n'y a rien.
    private method(Json) at(name: string) { return if (this is Object(fields)) fields[name] ?? Json.Null else Json.Null; }
    private method(Json) at(i: int) {
        return if (this is List(items) && i >= 0 && i < items.length) items[i] else Json.Null;
    }
}

// La valeur que décrit ce texte : fromJson<Joueur>(texte), ou fromJson<Joueur[]>(texte).
method(T) fromJson<T>(text: string) {
    let found = gp_read_json<T[]>(text);
    if (found.length == 0) { throw JsonError { message: gp_json_message() }; }
    return found[0];
}

// La valeur que décrit une partie d'un Json déjà lu : fromJson<Joueur>(doc["joueur"]).
method(T) fromJson<T>(value: Json) { return fromJson<T>(toJson(value)); }

// Lit un texte JSON dont on ne connaît pas la forme : parseJson(texte)["joueurs"][0]["nom"].text().
method(Json) parseJson(text: string) { return fromJson<Json>(text); }

// Le texte JSON de cette valeur, sur une seule ligne.
method(string) toJson<T>(value: T) { return toJson(value, 0); }

// Le texte JSON de cette valeur, sur plusieurs lignes : chaque niveau est décalé de ce nombre d'espaces.
method(string) toJson<T>(value: T, indent: int) {
    let text = gp_write_json(value, min(max(indent, 0), 100));
    if (text == null) { throw JsonError { message: gp_json_message() }; }
    return text;
}
