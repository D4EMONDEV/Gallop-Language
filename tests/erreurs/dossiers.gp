method exit() {} //! « exit » est déjà une méthode de Gallop. Solution : choisis un autre nom.
method listFolder(x: int) {} //! « listFolder » est déjà une méthode de Gallop. Solution : choisis un autre nom.

method(int) rien(n: int) {
    if (n > 0) { exit(1); }
} //! « rien » peut se terminer sans renvoyer de « int ». Solution : ajoute un « return » sur ce chemin.

method main() {
    let noms: string[] = listFolder("."); //! Pour la variable « noms », j'attendais un « string[] », mais cette valeur, de type « string[]? », est peut-être null. Solution : teste-la en la nommant, « if (let x = ...) », ou utilise « ?? » ou « ! ».
    println(listFolder()?.length ?? 0); //! « listFolder » attend 1 argument, et tu n'en donnes pas. Solution : écris « listFolder(chemin) ».
    if (folderExists('a')) {} //! Pour le chemin de « folderExists », j'attendais un « string », et tu donnes un « char ». Solution : utilise « string(...) » ou « "${...}" ».
    createFolder("a", "b"); //! « createFolder » attend 1 argument, et tu en donnes 2. Solution : écris « createFolder(chemin) ».
    moveFile("a"); //! « moveFile » attend 2 arguments, et tu en donnes 1. Solution : écris « moveFile(ancien, nouveau) ».
    copyFile("a", 2); //! Pour le nouveau chemin de « copyFile », j'attendais un « string », et tu donnes un « int ». Solution : utilise « string(...) » ou « "${...}" ».
    copyFile(readFile("a"), "b"); //! Pour l'ancien chemin de « copyFile », j'attendais un « string », mais cette valeur, de type « string? », est peut-être null. Solution : teste-la en la nommant, « if (let x = ...) », ou utilise « ?? » ou « ! ».
    let f = moveFile; //! « moveFile » n'est pas une valeur. Solution : écris « (x, y) => moveFile(x, y) ».
    replaceFile("a"); //! « replaceFile » attend 2 arguments, et tu en donnes 1. Solution : écris « replaceFile(ancien, nouveau) ».
    exit(); //! « exit » attend 1 argument, et tu n'en donnes pas. Solution : écris « exit(code) ».
    exit("1"); //! Ce code ne sera jamais exécuté. | Pour le code de « exit », j'attendais un « int », et tu donnes un « string ».
    exit(1.5); //! Pour le code de « exit », j'attendais un « int », et tu donnes un « double ». Solution : convertis-le avec « int(...) ».
    let x = exit(1); //! Cet appel ne renvoie aucune valeur.
    let y = readLine() ?? exit(1);
    let z = readLine() ?? exit(); //! « exit » attend 1 argument, et tu n'en donnes pas. Solution : écris « exit(code) ».
    let u = readLine() ?? exit(1) + "a"; //! Cet appel ne renvoie aucune valeur.
    let v = readLine() ?? println("a"); //! Cet appel ne renvoie aucune valeur.
    let w = "a" ?? exit(1); //! « ?? » ne sert à rien ici : « string » n'est jamais null.
    exit(1);
    let complet: string = fullPath("a"); //! Pour la variable « complet », j'attendais un « string », mais cette valeur, de type « string? », est peut-être null. Solution : teste-la en la nommant, « if (let x = ...) », ou utilise « ?? » ou « ! ».
    fullPath("a", "b"); //! « fullPath » attend 1 argument, et tu en donnes 2. Solution : écris « fullPath(chemin) ».
}
