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
    let a = morceaux[0].toDouble();
    let b = morceaux[2].toDouble();
    if (a == null || b == null) {
        return "ce n'est pas un nombre";
    }
    let resultat = calcule(a, morceaux[1], b);
    if (resultat == null) {
        return "calcul impossible";
    }
    return "= ${resultat}";
}

method main() {
    var ligne = readLine("> ");
    while (ligne != null && ligne != "") {
        println(evalue(ligne));
        ligne = readLine("> ");
    }
    println("Au revoir !");
}
