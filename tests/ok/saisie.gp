method main() {
    let nom = readLine("Nom : ");
    if (nom != null) { println("Bonjour ${nom} (${nom.length})"); }
    var total = 0;
    var ligne = readLine();
    while (ligne != null) {
        let n = ligne.trim().toInt();
        if (n == null) { println("ignoré : [${ligne}] ${ligne.length}"); } else { total += n; }
        ligne = readLine();
    }
    println("total ${total} ${readLine() == null}");
}
