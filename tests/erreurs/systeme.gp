method essais(mots: string[], nombres: int[]) {
    eprintf(); //! « eprintf » attend une seule valeur, et tu n'en donnes pas. Solution : pour en afficher plusieurs, écris « "${a} ${b}" ».
    eprintln(1, 2); //! « eprintln » attend une seule valeur, et tu en donnes 2. Solution : pour en afficher plusieurs, écris « "${a} ${b}" ».
    eprintln(getEnv("HOME")); //! Je ne sais pas afficher un « string? ». Solution : teste d'abord qu'il n'est pas null, ou donne une autre valeur avec « ?? ».
    let a: string = getEnv("HOME"); //! Pour la variable « a », j'attendais un « string », mais cette valeur, de type « string? », est peut-être null. Solution : teste-la en la nommant, « if (let x = ...) », ou utilise « ?? » ou « ! ».
    getEnv(); //! « getEnv » attend 1 argument, et tu n'en donnes pas. Solution : écris « getEnv(nom) ».
    getEnv(1); //! Pour le nom de « getEnv », j'attendais un « string », et tu donnes un « int ». Solution : utilise « string(...) » ou « "${...}" ».
    let code: int = runProgram("ls", []); //! Pour la variable « code », j'attendais un « int », mais cette valeur, de type « int? », est peut-être null. Solution : teste-la en la nommant, « if (let x = ...) », ou utilise « ?? » ou « ! ».
    runProgram("ls"); //! « runProgram » attend 2 arguments, et tu en donnes 1. Solution : écris « runProgram(programme, arguments) ».
    runProgram("ls", "-l"); //! Pour les arguments de « runProgram », j'attendais un « string[] », et tu donnes un « string ».
    runProgram("ls", nombres); //! Pour les arguments de « runProgram », j'attendais un « string[] », et tu donnes un « int[] ».
    runProgram('l', mots); //! Pour le programme de « runProgram », j'attendais un « string », et tu donnes un « char ». Solution : utilise « string(...) » ou « "${...}" ».
    createTempFolder("/tmp"); //! « createTempFolder » n'attend aucun argument, et tu en donnes 1. Solution : écris « createTempFolder() ».
    deleteFile(); //! « deleteFile » attend 1 argument, et tu n'en donnes pas. Solution : écris « deleteFile(chemin) ».
    deleteFolder(createTempFolder()); //! Pour le chemin de « deleteFolder », j'attendais un « string », mais cette valeur, de type « string? », est peut-être null. Solution : teste-la en la nommant, « if (let x = ...) », ou utilise « ?? » ou « ! ».
    let b = createTempFolder; //! « createTempFolder » n'est pas une valeur. Solution : écris « () => createTempFolder() ».
    let c = runProgram; //! « runProgram » n'est pas une valeur. Solution : écris « (x, y) => runProgram(x, y) ».
    let d = eprintln; //! « eprintln » n'est pas une valeur. Solution : écris « x => eprintln(x) ».
}

method getEnv() {} //! « getEnv » est déjà une méthode de Gallop. Solution : choisis un autre nom.
method eprintf(x: int) {} //! « eprintf » est déjà une méthode de Gallop. Solution : choisis un autre nom.
