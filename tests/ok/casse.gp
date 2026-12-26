// toUpper() et toLower(), sur un texte et sur un caractère.
struct Joueur { nom: string; initiale: char; }

method(string) colle(a: string, b: string) { return a + b; }

method main() {
    let nom = "Épona";
    println("${nom.toUpper()} ${nom.toLower()} ${nom}");
    println("œuvre, ça, où, naïf, ÿ, µ, straße, ǆ".toUpper());
    println("ŒUVRE, ÇA, OÙ, NAÏF, Ÿ, ΣΟΦΟΣ, İ, Ǆ".toLower());
    println("привет, γειά, ⓐ, ａ, 𐐨".toUpper());
    println("12:30, 🐎, 漢字, [@`{]".toUpper() + "12:30, 🐎, 漢字, [@`{]".toLower());
    println("'${"".toUpper()}' ${"".toLower().length}");

    // Une lettre et sa majuscule n'ont pas toujours la même taille ; la longueur et les indices suivent.
    let tailles = "ıⱥɐſ".toUpper();
    println("${tailles} ${tailles.length} ${tailles[1]} ${tailles.substring(2)} ${"ȺİK".toLower().length}");

    println("${'Ă'.toUpper()}${'ă'.toUpper()}${'Ă'.toLower()}${'ă'.toLower()}"); // une lettre sur deux est une majuscule
    println("${'é'.toUpper()} ${'É'.toLower()} ${'z'.toUpper()} ${'5'.toUpper()} ${'ß'.toUpper()} ${'🐎'.toLower()}");
    let lettre: char = nom[0].toLower();
    println(lettre == 'é');
    println("oui OUI Oui".split(' ').all(m => m.toLower() == "oui"));
    println("jean-paul".split('-').map(m => m[0].toUpper() + m.substring(1)).join("-"));

    // Le même texte, et un texte temporaire.
    let mut = [colle("a", "b").toUpper(), colle("C", "D").toUpper(), nom.toUpper().toLower()];
    println(mut);
    mut.sortBy(m => m.toLower());
    println(mut);
    var j = Joueur { nom: "zoé", initiale: 'z' };
    j.nom = j.nom.toUpper();
    println("${j} ${j.initiale.toUpper()}");
    let peut: string? = nom;
    println(peut?.toUpper() ?? "rien");
    let c: char? = 'x';
    if (c != null) { println(c.toUpper()); }
    let f: (string) => string = s => s.toUpper();
    println(f("fonction"));
}
