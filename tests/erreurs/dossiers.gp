method exit() {} //! « exit » est une méthode intégrée et ne peut pas être redéfinie
method listFolder(x: int) {} //! « listFolder » est une méthode intégrée et ne peut pas être redéfinie

method(int) rien(n: int) {
    if (n > 0) { exit(1); }
} //! « rien » peut se terminer sans renvoyer de valeur de type « int »

method main() {
    let noms: string[] = listFolder("."); //! « string[] » attendu, mais cette valeur peut être null
    println(listFolder()?.length ?? 0); //! « listFolder » attend 1 argument, 0 reçu : listFolder(chemin)
    if (folderExists('a')) {} //! chemin de « folderExists » : « string » attendu, « char » reçu
    createFolder("a", "b"); //! « createFolder » attend 1 argument, 2 reçus : createFolder(chemin)
    moveFile("a"); //! « moveFile » attend 2 arguments, 1 reçu : moveFile(ancien, nouveau)
    copyFile("a", 2); //! nouveau de « copyFile » : « string » attendu, « int » reçu
    copyFile(readFile("a"), "b"); //! ancien de « copyFile » : « string » attendu, mais cette valeur peut être null
    let f = moveFile; //! « moveFile » n'est pas une valeur ; écrivez (x, y) => moveFile(x, y)
    replaceFile("a"); //! « replaceFile » attend 2 arguments, 1 reçu : replaceFile(ancien, nouveau)
    exit(); //! « exit » attend 1 argument, 0 reçu : exit(code)
    exit("1"); //! code de « exit » : « int » attendu, « string » reçu | ce code ne sera jamais exécuté
    exit(1.5); //! code de « exit » : « int » attendu, « double » reçu
    let x = exit(1); //! cet appel ne renvoie aucune valeur
    let y = readLine() ?? exit(1); //! cet appel ne renvoie aucune valeur
    exit(1);
    let complet: string = fullPath("a"); //! « string » attendu, mais cette valeur peut être null
    fullPath("a", "b"); //! « fullPath » attend 1 argument, 2 reçus : fullPath(chemin)
}
