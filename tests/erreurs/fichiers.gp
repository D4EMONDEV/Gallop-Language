class J { method(int) readFileur() { return 1; } }

method lecture() {
    let texte = readFile("a.txt");
    println(texte.length); //! cette valeur de type « string? » peut être null
    println(texte); //! ne peut pas être affichée ; testez d'abord qu'elle n'est pas null
    for (let l in readLines("a.txt")) {} //! « for ... in » parcourt un tableau
    readFile(); //! « readFile » attend 1 argument, 0 reçu : readFile(chemin)
    writeFile("a.txt"); //! « writeFile » attend 2 arguments, 1 reçu : writeFile(chemin, texte)
    readFile(3); //! chemin de « readFile » : « string » attendu, « int » reçu
    writeFile("a.txt", 3); //! texte de « writeFile » : « string » attendu, « int » reçu
    writeFile("a.txt", readFile("b.txt")); //! texte de « writeFile » : « string » attendu, mais cette valeur peut être null
    let ecrit: string = appendFile("a.txt", "b"); //! « string » attendu, « bool » reçu
    let f = fileExists; //! « fileExists » n'est pas une valeur ; écrivez x => fileExists(x)
    let g = writeFile; //! « writeFile » n'est pas une valeur ; écrivez (x, y) => writeFile(x, y)
}

method(string) readFile(nom: string) { return nom; } //! « readFile » est une méthode intégrée et ne peut pas être redéfinie

method main() {}
method main(args: string[]) {} //! un fichier n'a qu'un seul « main »
