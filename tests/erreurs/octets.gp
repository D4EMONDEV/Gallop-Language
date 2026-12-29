// Ce que l'on ne peut pas donner aux fonctions et aux méthodes des octets.
method fichiers(o: int[], f: int[2]) {
    writeBytes("a", "x"); //! Pour le tableau de « writeBytes », j'attendais un « int[] », et tu donnes un « string ». Solution : pour écrire du texte, utilise « writeFile(chemin, texte) ».
    appendBytes("a", "x"); //! Pour le tableau de « appendBytes », j'attendais un « int[] », et tu donnes un « string ». Solution : pour écrire du texte, utilise « appendFile(chemin, texte) ».
    writeFile("a", o); //! Pour le texte de « writeFile », j'attendais un « string », et tu donnes un « int[] ». Solution : pour écrire des octets, utilise « writeBytes(chemin, tableau) ».
    appendFile("a", o); //! Pour le texte de « appendFile », j'attendais un « string », et tu donnes un « int[] ». Solution : pour écrire des octets, utilise « appendBytes(chemin, tableau) ».
    writeBytes("a", f); //! Pour le tableau de « writeBytes », j'attendais un « int[] », et tu donnes un « int[2] ». Solution : « copy() » en donne une copie extensible.
    writeBytes("a", ["a"]); //! Pour un élément de tableau, j'attendais un « int », et tu donnes un « string ».
    writeBytes("a"); //! « writeBytes » attend 2 arguments, et tu en donnes 1. Solution : écris « writeBytes(chemin, tableau) ».
    readBytes(); //! « readBytes » attend 1 argument, et tu n'en donnes pas. Solution : écris « readBytes(chemin) ».
    readBytes("a", 1); //! « readBytes » attend un chemin, puis au besoin un début et un nombre d'octets. Solution : écris « readBytes("film.mp4", 0, 12) ».
    readBytes("a", 1, 2, 3); //! « readBytes » attend un chemin, puis au besoin un début et un nombre d'octets. Solution : écris « readBytes("film.mp4", 0, 12) ».
    readBytes("a", "b", 2); //! Pour le début de « readBytes », j'attendais un « int », et tu donnes un « string ».
    readBytes("a", 1, 2.5); //! Pour le nombre de « readBytes », j'attendais un « int », et tu donnes un « double ». Solution : convertis-le avec « int(...) ».
    fileSize(3); //! Pour le chemin de « fileSize », j'attendais un « string », et tu donnes un « int ». Solution : utilise « string(...) » ou « "${...}" ».
    let t: int[] = readBytes("a"); //! Pour la variable « t », j'attendais un « int[] », mais cette valeur, de type « int[]? », est peut-être null. Solution : teste-la en la nommant, « if (let x = ...) », ou utilise « ?? » ou « ! ».
    let n: int = fileSize("a"); //! Pour la variable « n », j'attendais un « int », mais cette valeur, de type « int? », est peut-être null. Solution : teste-la en la nommant, « if (let x = ...) », ou utilise « ?? » ou « ! ».
    let g = readBytes; //! « readBytes » n'est pas une valeur. Solution : écris « x => readBytes(x) ».
    readAllBytes("a"); //! Je ne connais pas la méthode « readAllBytes ». Solution : utilise « readBytes(chemin) ».
    writeBinary("a", o); //! Je ne connais pas la méthode « writeBinary ». Solution : utilise « writeBytes(chemin, tableau) ».
    getFileSize("a"); //! Je ne connais pas la méthode « getFileSize ». Solution : utilise « fileSize(chemin) ».
    realPath("a"); //! Je ne connais pas la méthode « realPath ». Solution : utilise « fullPath(chemin) ».
}
method main() { }
