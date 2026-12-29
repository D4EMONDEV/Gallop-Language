// Ce que dit un JsonError : où, et pourquoi.
struct Arme { nom: string; degats: int; }
struct Joueur { nom: string; age: int; arme: Arme?; tags: string[] = []; }
enum Forme { Rond(rayon: double), Vide }
enum Sens { Nord, Sud }
enum Mois { Janvier, Fevrier, Mars, Avril, Mai, Juin, Juillet, Aout, Septembre }

method essai<T>(texte: string) {
    try { println("lu : ${toJson(fromJson<T>(texte))}"); } catch (e: JsonError) { println(e.message); }
}

method ecrire<T>(valeur: T) {
    try { println("écrit : ${toJson(valeur)}"); } catch (e: JsonError) { println(e.message); }
}

method main() {
    println("--- Pas la bonne valeur");
    essai<Joueur[]>("[\n    {\n        \"nom\": \"Zoé\",\n        \"age\": \"douze\"\n    }\n]\n");
    essai<Joueur>("{\"nom\": \"a\", \"age\": \"douze\"}\n");
    essai<Joueur>("{\"nom\": \"a\"}");
    essai<Joueur[]>("[\n  {\"nom\": \"a\", \"age\": 1},\n  {\"nom\": \"b\"}\n]");
    essai<Joueur>("{\"nom\": \"a\", \"age\": null}");
    essai<Joueur>("{\"nom\": \"a\", \"age\": 1, \"arme\": {\"nom\": {\"x\": 1}}}");
    essai<Joueur>("{\"nom\": \"a\", \"age\": 1, \"tags\": [\"x\", [1]]}");
    essai<Joueur>("[]");
    essai<Joueur[]>("{}");
    essai<int[string]>("3");
    essai<int[string][]>("[{\"a\": 1}, {\"b\": true}]");
    essai<string>("12");
    essai<string[]>("[\"${"très long ".toUpper()}${"texte ".toLower()}qui n'en finit pas de continuer\", 3.25]");
    essai<int>("\"un texte vraiment très long qui n'en finit pas de continuer\"");
    essai<bool>("1");
    essai<char>("\"ab\"");
    essai<char>("\"\"");
    essai<int>("12.5");
    essai<int>("9223372036854775807");
    essai<int>("9223372036854775808");
    essai<int>("-9223372036854775808");
    essai<int>("1e30");
    essai<double>("1e999");
    essai<float>("1e39");
    essai<int[3]>("[1, 2]");
    essai<int[1]>("[1, 2]");
    essai<Sens>("\"Est\"");
    essai<Sens>("3");
    essai<Mois>("\"Mai \"");
    essai<Forme>("\"Rond\"");
    essai<Forme>("{\"Carré\": {}}");
    essai<Forme>("{\"Vide\": {}}");
    essai<Forme>("{}");
    essai<Forme[]>("[{\"Rond\": {}}]");
    essai<Forme>("{\"Rond\": {\"rayon\": 1}, \"x\": 2}");
    essai<int[int]>("{\"3\": 1, \"a\": 2}");
    essai<int[Sens][string]>("{\"x\": {\"Est\": 2}}");
    essai<int[char]>("{\"\": 2}");
    essai<int[bool]>("{\"oui\": 2}");
    essai<DateTime>("\"2026-02-29\"");
    essai<DateTime>("\"25/12/2026\"");
    essai<DateTime>("\"2028-02-29 08:30\"");
    essai<DateTime>("\"2026-12-25T20:05:41.250\"");

    println("--- Pas du JSON");
    for (let texte in ["", " \n ", "vrai", "Null", "nullx", "{\"a\": 1,}", "{a: 1}", "{'a': 1}", "{\"a\" 1}", "{\"a\": 1 \"b\": 2}", "[1, 2",
        "[1 2]", "[1,]", "[,]", "1 2", "012", "-", "-a", "+1", "1.", ".5", "1e", "1e+", "\"abc", "\"ab\ncd\"", "\"a\tb\"", "\"a\u{1}b\"", "\"\\x\"",
        "\"\\u12g4\"", "\"\\", "[1, // deux\n 2]", "# rien", "<!DOCTYPE html>", "[\n  1,\n  {\"é\": tru}\n]", "NaN", "}", "[1]]", "1\0", "1 \0 2", "[1\0]", "\0",
        "[1,\n", "{\n  \"a\": [1\n\n"]) {
        essai<Json>(texte);
    }
    essai<Joueur>("{\"nom\": \"a\", \"inconnu\": [1, 2}");
    essai<Joueur>("{\"nom\": 12 \"age\": 3}");             // la première erreur : ce qui manque n'a pas encore été lu
    essai<Joueur>("{\"nom\": [1, }");
    var profond = "";
    for (let i in 1..1001) { profond += "["; }
    essai<Json>(profond);

    println("--- Impossible à écrire");
    ecrire([1.5, 0.0 / 0.0]);
    ecrire(["a": [1.0, -1.0 / 0.0]]);
    ecrire(1.0 / 0.0);
    ecrire(Forme.Rond(0.0 / 0.0));
    ecrire(Json.Double(1.0 / 0.0));
}
