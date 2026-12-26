// Un JSON dont on ne connaît pas la forme.
struct Joueur { nom: string; age: int; }
struct Reponse { ok: bool; donnees: Json; }

method(int) compter(doc: Json) {
    match (doc) {
        List(items) => return items.map(x => compter(x)).sum();
        Object(fields) => {
            var n = 0;
            for (let nom, valeur in fields) { n += compter(valeur); }
            return n;
        }
        else => return 1;
    }
}

method main() {
    let doc = parseJson("""
        {
            "joueurs": [{"nom": "Zoé", "age": 12, "note": 15.5}, {"nom": "Luc", "age": 9.0, "actif": false}],
            "total": 2, "grand": 12345678901234567890, "rond": 3.0, "rien": null
        }
        """);
    println(doc["joueurs"][0]["nom"].text() ?? "inconnu");
    println(doc["joueurs"][5]["nom"].text() ?? "inconnu");
    println(doc["joueurs"][-1].isNull());
    println(doc["total"]["x"][3].isNull());
    println(doc["joueurs"][1]["age"].toInt() ?? -1);
    println(doc["joueurs"][0]["note"].toInt() ?? -1);
    println(doc["joueurs"][0]["note"].toDouble() ?? -1.0);
    println(doc["total"].toDouble() ?? -1.0);
    println(doc["grand"].toInt() ?? -1);
    println(doc["grand"]);
    println(doc["joueurs"][1]["actif"].toBool() ?? true);
    println(doc["total"].toBool() == null);
    println(doc["total"].text() == null);
    println(doc["rien"].isNull());
    println(doc["rien"]);
    println(doc);
    let lettre = 't';
    println(doc["${lettre}otal"]);
    for (let j in doc["joueurs"].items()) { println("- ${j["nom"].text()!} : ${j}"); }
    for (let nom, valeur in doc["joueurs"][0].fields()) { println("${nom} = ${valeur}"); }
    println("${doc["total"].items().length} ${doc["total"].fields().length}");
    println(compter(doc));

    // D'un Json à ses propres types, et retour
    println(fromJson<Joueur>(doc["joueurs"][0]));
    println(fromJson<Joueur[]>(doc["joueurs"]).map(j => j.age).sum());
    println(parseJson(toJson(doc)) == doc);
    println(toJson(doc["joueurs"][0], 2));

    // Le construire et le modifier
    let nouveau = Json.Object(["nom": Json.Text("Max"), "amis": Json.List([Json.Null, Json.Bool(true)]), "x": Json.Double(2.0), "n": Json.Int(2)]);
    nouveau.fields()["age"] = Json.Int(7);
    nouveau.fields().remove("amis");
    println(nouveau);
    println(match (nouveau["age"]) { Int(n) => "entier ${n}"; else => "autre"; });

    // Un champ qui peut contenir n'importe quoi
    println(fromJson<Reponse>("{\"ok\": true, \"donnees\": [1, \"a\"]}"));
    println(toJson(fromJson<Reponse>("{\"ok\": true}")));
}
