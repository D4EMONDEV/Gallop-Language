method essais(mots: string[], nombres: int[]) {
    eprintf(); //! « eprintf » attend une seule valeur ; pour en afficher plusieurs
    eprintln(1, 2); //! « eprintln » attend une seule valeur
    eprintln(getEnv("HOME")); //! ne peut pas être affichée ; testez d'abord qu'elle n'est pas null
    let a: string = getEnv("HOME"); //! « string » attendu, mais cette valeur peut être null
    getEnv(); //! « getEnv » attend 1 argument, 0 reçu : getEnv(nom)
    getEnv(1); //! nom de « getEnv » : « string » attendu, « int » reçu
    let code: int = runProgram("ls", []); //! « int » attendu, mais cette valeur peut être null
    runProgram("ls"); //! « runProgram » attend 2 arguments, 1 reçu : runProgram(programme, arguments)
    runProgram("ls", "-l"); //! arguments de « runProgram » : « string[] » attendu, « string » reçu
    runProgram("ls", nombres); //! arguments de « runProgram » : « string[] » attendu, « int[] » reçu
    runProgram('l', mots); //! programme de « runProgram » : « string » attendu, « char » reçu
    createTempFolder("/tmp"); //! « createTempFolder » n'attend aucun argument, 1 reçu : createTempFolder()
    deleteFile(); //! « deleteFile » attend 1 argument, 0 reçu : deleteFile(chemin)
    deleteFolder(createTempFolder()); //! chemin de « deleteFolder » : « string » attendu, mais cette valeur peut être null
    let b = createTempFolder; //! « createTempFolder » n'est pas une valeur ; écrivez () => createTempFolder()
    let c = runProgram; //! « runProgram » n'est pas une valeur ; écrivez (x, y) => runProgram(x, y)
    let d = eprintln; //! « eprintln » n'est pas une valeur ; écrivez x => eprintln(x)
}

method getEnv() {} //! « getEnv » est une méthode intégrée et ne peut pas être redéfinie
method eprintf(x: int) {} //! « eprintf » est une méthode intégrée et ne peut pas être redéfinie
