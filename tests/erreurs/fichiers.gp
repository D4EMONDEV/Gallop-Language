class J { method(int) readFileur() { return 1; } }

method lecture() {
    let texte = readFile("a.txt");
    println(texte.length); //! « texte », de type « string? », est peut-être null. Solution : teste-le d'abord avec « != null », ou utilise « ?. », « ?? » ou « ! ».
    println(texte); //! Je ne sais pas afficher un « string? ». Solution : teste d'abord qu'il n'est pas null, ou donne une autre valeur avec « ?? ».
    for (let l in readLines("a.txt")) {} //! « for ... in » parcourt un tableau, un dictionnaire, un texte ou une suite, pas un « string[]? ».
    readFile(); //! « readFile » attend 1 argument, et tu n'en donnes pas. Solution : écris « readFile(chemin) ».
    writeFile("a.txt"); //! « writeFile » attend 2 arguments, et tu en donnes 1. Solution : écris « writeFile(chemin, texte) ».
    readFile(3); //! Pour le chemin de « readFile », j'attendais un « string », et tu donnes un « int ». Solution : utilise « string(...) » ou « "${...}" ».
    writeFile("a.txt", 3); //! Pour le texte de « writeFile », j'attendais un « string », et tu donnes un « int ». Solution : utilise « string(...) » ou « "${...}" ».
    writeFile("a.txt", readFile("b.txt")); //! Pour le texte de « writeFile », j'attendais un « string », mais cette valeur, de type « string? », est peut-être null. Solution : teste-la en la nommant, « if (let x = ...) », ou utilise « ?? » ou « ! ».
    let ecrit: string = appendFile("a.txt", "b"); //! Pour la variable « ecrit », j'attendais un « string », et tu donnes un « bool ». Solution : utilise « string(...) » ou « "${...}" ».
    let f = fileExists; //! « fileExists » n'est pas une valeur. Solution : écris « x => fileExists(x) ».
    let g = writeFile; //! « writeFile » n'est pas une valeur. Solution : écris « (x, y) => writeFile(x, y) ».
}

method(string) readFile(nom: string) { return nom; } //! « readFile » est déjà une méthode de Gallop. Solution : choisis un autre nom.

method main() {}
method main(args: string[]) {} //! Il y a deux « main » dans ce fichier.
