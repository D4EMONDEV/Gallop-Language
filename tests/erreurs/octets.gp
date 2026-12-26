// Ce que l'on ne peut pas donner aux fonctions et aux méthodes des octets.
method fichiers(o: int[], f: int[2]) {
    writeBytes("a", "x"); //! tableau de « writeBytes » : « int[] » attendu, « string » reçu ; pour écrire du texte : writeFile(chemin, texte)
    appendBytes("a", "x"); //! pour écrire du texte : appendFile(chemin, texte)
    writeFile("a", o); //! texte de « writeFile » : « string » attendu, « int[] » reçu ; pour écrire des octets : writeBytes(chemin, tableau)
    appendFile("a", o); //! pour écrire des octets : appendBytes(chemin, tableau)
    writeBytes("a", f); //! copy() en donne une copie extensible
    writeBytes("a", ["a"]); //! élément de tableau : « int » attendu, « string » reçu
    writeBytes("a"); //! « writeBytes » attend 2 arguments, 1 reçu : writeBytes(chemin, tableau)
    readBytes(); //! « readBytes » attend 1 argument, 0 reçu : readBytes(chemin)
    readBytes("a", 1); //! « readBytes » attend un chemin, puis au besoin un début et un nombre d'octets : readBytes("film.mp4", 0, 12)
    readBytes("a", 1, 2, 3); //! puis au besoin un début et un nombre d'octets
    readBytes("a", "b", 2); //! début de « readBytes » : « int » attendu, « string » reçu
    readBytes("a", 1, 2.5); //! nombre de « readBytes » : « int » attendu, « double » reçu
    fileSize(3); //! chemin de « fileSize » : « string » attendu, « int » reçu
    let t: int[] = readBytes("a"); //! « int[] » attendu, mais cette valeur
    let n: int = fileSize("a"); //! « int » attendu, mais cette valeur
    let g = readBytes; //! « readBytes » n'est pas une valeur ; écrivez x => readBytes(x)
    readAllBytes("a"); //! méthode inconnue « readAllBytes » ; utilisez readBytes(chemin)
    writeBinary("a", o); //! utilisez writeBytes(chemin, tableau)
    getFileSize("a"); //! utilisez fileSize(chemin)
    realPath("a"); //! méthode inconnue « realPath » ; utilisez fullPath(chemin)
}
method main() { }
