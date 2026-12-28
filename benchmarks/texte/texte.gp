// Composer un texte de deux millions de mots, puis le découper, compter ses mots, le mettre en majuscules et y remplacer un mot.
method main() {
    let noms = ["cheval", "âne", "poney", "zèbre", "mule", "galop", "trot", "pas"];
    var texte = "";
    var x = 42;
    for (let i in 1..2000000) {
        x = x * 16807 % 2147483647;
        texte += "${noms[x % 8]}${x % 500} ";
    }
    let compte: int[string] = [];
    for (let mot in texte.trim().split(' ')) { (compte[mot] ?? 0) += 1; }
    let grand = texte.toUpper().replace("CHEVAL", "Cheval");
    println("${texte.length} ${compte.length} ${compte["poney7"] ?? 0} ${grand.split("Cheval").length}");
}
