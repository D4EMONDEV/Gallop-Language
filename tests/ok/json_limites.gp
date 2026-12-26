// Des cas que les autres programmes de test ne voyaient pas : une référence faible par défaut, plus de 1000 objets qui se suivent, des échecs
// en grand nombre.

class Chien {
    let nom: string;
    destructor() { println("adieu ${nom}"); }
}
class Niche {
    let taille: int;
    weak var hôte: Chien? = Chien { nom: "Rex" };
}
struct Mesure { nom: string; valeur: double; }

method niche() {
    let n = fromJson<Niche>("{\"taille\": 3}");
    println(n.hôte == null);
    println(toJson(n));
}

method main() {
    niche();
    // Sa place, une fois rendue, ne sert pas deux fois.
    let a = Chien { nom: "Max" };
    let b = Chien { nom: "Zoé" };
    println("${a.nom} ${b.nom}");

    // Beaucoup d'objets qui se suivent ne sont pas des niveaux imbriqués.
    let numéros: int[] = [];
    numéros.pushAll(1..1500);
    let t = fromJson<Mesure[]>("[${numéros.map(i => "{\"nom\": \"${i}\", \"valeur\": ${i}}").join(", ")}]");
    println("${t.length} ${t[1499]}");
    println(toJson(parseJson("[${numéros.map(i => "{}").join(", ")}]")).length);
    println(toJson("a\u{1}\u{1f}b\u{7f}"));

    // Un échec ne laisse rien derrière lui.
    var échecs = 0;
    for (let i in 1..20000) {
        try { toJson(Mesure { nom: "un texte assez long pour que l'on voie s'il reste là", valeur: 0.0 / 0.0 }); }
        catch (e: JsonError) { échecs++; }
    }
    println(échecs);
}
