// Un git pour les essais de gallop.exe sous Wine : il confie son travail à celui de Linux, que Wine sait lancer mais pas attendre.
method(string) linuxPath(text: string) {
    return text.replace("\\", "/").replace("Z:/", "/").replace("C:/", (getEnv("WINEPREFIX") ?? "") + "/drive_c/");
}

method(int) main(args: string[]) {
    if (getEnv("GIT_DIR") != null) { eprintln("fatal: GIT_DIR ne devait pas arriver jusqu'ici"); return 99; }
    if (getEnv("GIT_TERMINAL_PROMPT") != "0") { eprintln("fatal: GIT_TERMINAL_PROMPT devait valoir 0"); return 99; }
    let folder = createTempFolder()!;
    let words = [linuxPath(folder), linuxPath(fullPath(".")!)] + args.map(a => linuxPath(a));
    runProgram(getEnv("VRAI_GIT")!, words);
    var limit = 3000;
    while (!fileExists("${folder}/fini") && limit > 0) { sleep(0.005); limit--; }
    printf(readFile("${folder}/out") ?? "");
    eprintf(readFile("${folder}/err") ?? "");
    let code = (readFile("${folder}/fini") ?? "98").trim().toInt()!;
    deleteWholeFolder(folder);
    return code;
}
