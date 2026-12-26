// Une petite calculatrice interactive : « 3 + 4 », « 2.5 * 8 »...
// Ligne vide ou Ctrl-D pour quitter.

method(double?) calcule(a: double, op: string, b: double) {
    if (op == "+") { return a + b; }
    if (op == "-") { return a - b; }
    if (op == "*") { return a * b; }
    if (op == "/" && b != 0) { return a / b; }
    return null;
}

method(string) evalue(ligne: string) {
    let morceaux = ligne.trim().split(' ');
    if (morceaux.length != 3) {
        return "écrivez : nombre opération nombre";
    }
    if (let a = morceaux[0].toDouble() && let b = morceaux[2].toDouble()) {
        return if (let resultat = calcule(a, morceaux[1], b)) "= ${resultat}" else "calcul impossible";
    }
    return "ce n'est pas un nombre";
}

method main() {
    while (let ligne = readLine("> ") && ligne != "") {
        println(evalue(ligne));
    }
    println("Au revoir !");
}
