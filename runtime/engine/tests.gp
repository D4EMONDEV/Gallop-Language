// --- Tests ------------------------------------------------------------------------------------------
// « gallop test » lance chaque test dans son propre processus : une erreur d'exécution n'arrête que lui. La liste des tests donne, pour
// chacun, son nom ; le fichier où il est, ou 0 s'ils sont tous dans le fichier principal ; et l'adresse de sa fonction.

private let TEST_SIZE = 24;

// Le nom d'un test, précédé d'un signe qui dit s'il a réussi.
private method showTest(test: int, isPassed: bool) {
    if (Engine.isLineOpen) { println(); }
    let hasColors = system(16, 1, 0x5401, room() + SCRATCH) == 0 && findEnvironment("NO_COLOR") == 0;
    let color = if (!hasColors) "" else if (isPassed) "\u{1B}[32m" else "\u{1B}[31m";
    println("${marginOf(test)}${color}${if (isPassed) "✓" else "✗"}${if (hasColors) "\u{1B}[0m" else ""} ${sharedText(peek(test))}");
}
private method(string) marginOf(test: int) { return if (peek(test + 8) != 0) "  " else ""; }

// Une ligne d'explication, sous le nom du test.
private method explain(test: int, text: string) { println("${marginOf(test)}    ${text}"); }

// Une erreur d'exécution pendant un test.
private method failTest(message: string, where: string?) {
    showTest(Engine.test, false);
    explain(Engine.test, if (where == null) message else "${where} : ${message}");
    leaveProgram(101);
}

// Une condition fausse. `left` et `right` : les deux valeurs comparées, ou 0 s'il n'y a rien à montrer.
private method failCheck(where: string, source: string, left: int, right: int) {
    let test = Engine.test;
    showTest(test, false);
    explain(test, "${where} : ${source}");
    if (Engine.thrown == 0) {           // afficher ces valeurs a pu lancer une erreur
        if (left != 0) { explain(test, "à gauche : ${sharedText(left)}"); }
        if (right != 0) { explain(test, "à droite : ${sharedText(right)}"); }
    }
    leaveProgram(101);
}

// Lance ces tests l'un après l'autre avec cette fonction, écrite avec le programme. Renvoie 1 si l'un d'eux échoue, sinon 0.
private method(int) runTests(tests: int, count: int, run: int) {
    var failed = 0;
    var file = 0;
    for (let i in 0..<count) {
        let test = tests + i * TEST_SIZE;
        if (peek(test + 8) != file) {
            file = peek(test + 8);
            println(sharedText(file));
        }
        flushOutput();                  // sinon, le test l'afficherait aussi
        let child = if (Engine.libc != 0) callLibc(C_FORK, 0, 0, 0, 0) << 32 >> 32 else system(57, 0, 0, 0);
        if (child < 0) { panic("impossible de lancer un test : trop de programmes en cours ?", null); }
        if (child == 0) {
            Engine.test = test;
            callWith(run, test);
            showTest(test, true);
            leaveProgram(0);
        }
        while (systemLong(61, child, room() + SCRATCH, 0, 0, 0, 0) == -4) {}
        let status = peek4(room() + SCRATCH);
        let signal = status & 127;
        let code = status >> 8 & 255;
        if (signal == 0 && code == 0) { continue; }
        failed++;
        if (signal == 0 && code == 101) { continue; }       // il a déjà dit pourquoi
        showTest(test, false);
        explain(test, if (signal == 11) "accès interdit à la mémoire (récursion infinie, ou tableaux de taille fixe trop grands ?)"
            else if (signal == 9) "arrêté par le système (mémoire insuffisante ?)"
            else "arrêt brutal (${if (signal != 0) "signal ${signal}" else "code ${code}"})");
    }
    let passed = count - failed;
    let ending = if (failed > 0) ", ${failed} échec${if (failed > 1) "s" else ""}" else "";
    println("${passed} test${if (passed > 1) "s" else ""} réussi${if (passed > 1) "s" else ""}${ending}");
    return min(failed, 1);
}
