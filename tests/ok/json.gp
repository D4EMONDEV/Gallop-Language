// Lire et écrire du JSON dans ses propres types.
struct Joueur {
    nom: string;
    age: int;
    ville: string?;
}

struct Fiche {
    prenom: string as "first-name";
    niveau: int = 1;
    notes: double[] = [];
    langue: string as "lang" = "fr";
    private secret: int = 42;
}

enum Sens { Nord, Sud, Été }

enum Forme { Rond(rayon: double), Rect(largeur: int as "w", hauteur: int as "h"), Vide }

struct Point { x: int; y: int; }

struct Tout {
    sens: Sens;
    formes: Forme[];
    parSens: int[Sens];
    parNom: Point[string];
    parNumero: string[int];
    parLettre: bool[char];
    ouiNon: int[bool];
    trois: int[3];
    grille: Point[2][2];
    lettre: char;
    vrai: bool;
    petit: float;
    peutEtre: Point?;
    jour: DateTime;
    reste: Json;
}

method(T) relu<T>(valeur: T) { return fromJson<T>(toJson(valeur, 3)); }

method main() {
    // Écrire
    let zoe = Joueur { nom: "Zoé", age: 12, ville: null };
    println(toJson(zoe));
    println(toJson([zoe, Joueur { nom: "Luc", age: 9, ville: "Lyon" }]));
    println(toJson(["score": 42, "vies": 3]));
    println("${toJson(1)} ${toJson(2.0)} ${toJson(0.1)} ${toJson(1e300)} ${toJson(true)} ${toJson('é')} ${toJson("a\"b\\c\n\t\u{1}/🐎")}");
    println(toJson(-9223372036854775807 - 1));

    // Lire
    let lea = fromJson<Joueur>("""
        {
            "nom": "L\\u00e9a \\ud83d\\udc0e",
            "inconnu": [1, {"a": null}],
            "age": 9.0
        }
        """);
    println(lea);
    println(fromJson<Joueur[]>("[]").length);
    println(fromJson<int[]>(" [ 1 , 2e2 , -3 ] "));
    println(fromJson<Joueur?>("null") == null);
    println(fromJson<string>("\"\\\"\\\\\\/\\b\\f\\n\\r\\t\"") == "\"\\/\u{8}\u{c}\n\r\t");
    println(fromJson<string>("\"\\ud83d \\udc0e\""));              // la moitié d'un caractère ne donne rien de lisible
    println(fromJson<string>("\"\\ud83d\\u0041\\ud83d\\ue000\\ud83d\\ud83d\\udc0e\"") == "\u{fffd}A\u{fffd}\u{e000}\u{fffd}🐎");
    println(fromJson<Joueur>("\u{feff}{\"nom\":\"BOM\",\"age\":1}").nom);
    println(fromJson<int>("{\"a\": 1, \"a\": 2}".replace("{\"a\": 1, \"a\": ", "").replace("}", "")));
    println(fromJson<int[string]>("{\"a\": 1, \"b\": 0, \"a\": 2}"));   // le dernier compte

    // Valeurs de départ, et autres noms
    let fiche = fromJson<Fiche>("{\"first-name\": \"Max\", \"secret\": 7, \"niveau\": 3}");
    println(toJson(fiche));
    println(fiche);

    // Sur plusieurs lignes
    println(toJson(fiche, 2));
    println(toJson(["a": [[1, 2], []], "b": [[3]]], 4));
    let rien: int[string] = [];
    println("${toJson(rien, 4)} ${toJson(rien)}");

    // Enums
    println(toJson([Forme.Rond(2), Forme.Rect(3, 4), Forme.Vide]));
    println(fromJson<Forme[]>("[\"Vide\", {\"Rect\": {\"h\": 1, \"w\": 2}}, {\"Rond\": {\"rayon\": 1.5}}]"));
    println(fromJson<Sens>("\"Été\""));

    // Tout à la fois : ce que l'on relit est ce que l'on avait écrit.
    let p = Point { x: 1, y: 2 };
    let tout = Tout {
        sens: Sens.Sud, formes: [Forme.Vide, Forme.Rond(0.5)], parSens: [Sens.Nord: 1, Sens.Été: 2], parNom: ["ici": p],
        parNumero: [-3: "moins trois"], parLettre: ['é': true], ouiNon: [false: 0, true: 1], trois: [7, 8, 9], grille: [[p, p], [p, p]],
        lettre: '"', vrai: true, petit: 0.1, peutEtre: null, jour: date(2026, 12, 25, 20, 5, 41), reste: parseJson("[1, 1.0, null]")
    };
    println(toJson(tout));
    println(relu(tout) == tout);
    println(relu(fiche) == fiche);
    println(relu(tout).jour.weekday);

    // Des dates écrites ailleurs, ramenées à l'heure d'ici
    let lue = (texte: string) => fromJson<DateTime>("\"${texte}\"");
    let midi = lue("2026-07-14T12:00:00Z");
    println([lue("2026-07-14T14:00:00+02:00"), lue("2026-07-14T06:30:00-05:30"), lue("2026-07-14 12:00Z"), lue("2026-07-14T12:00:00.999Z")].all(d => d == midi));
    println(lue("2026-07-14T14:00:00+02:00") == lue("2026-07-14T14:00:00-02:00"));
    println(lue("2026-07-14") == date(2026, 7, 14));
}
