// readInput lit un nombre d'octets choisi, sans attendre de fin de ligne : c'est ainsi que d'autres programmes parlent à
// celui-ci. readLine continue là où il s'est arrêté.
method(string?) message() {
    let entete = readLine();
    let debut = "Content-Length: ";
    if (entete == null || !entete.startsWith(debut)) { return null; }
    readLine();
    return readInput(entete.substring(debut.length).toInt() ?? 0);
}

method montre(texte: string?) { println(if (texte != null) "[${texte}] ${texte.length}" else "rien"); }

method main() {
    montre(message());          // 11 octets, 10 caractères : « é » en compte deux
    montre(message());
    montre(readInput(0));       // rien à lire : rien ne manque
    montre(readLine());
    montre(readInput(2));
    montre(readInput(9000000000));  // il n'en reste que 3
    montre(readInput(1));
    montre(readInput(0));
}
