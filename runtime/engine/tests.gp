// --- Tests ------------------------------------------------------------------------------------------
// « gallop test » lance chaque test dans son propre processus : une erreur d'exécution n'arrête que lui. Chaque système a sa
// façon d'en faire un, testApart. La liste des tests donne, pour chacun, son nom ; le fichier où il est, ou 0 s'ils sont tous dans le fichier principal ; et l'adresse de sa fonction.

private let TEST_SIZE = 24;

// Le nom d'un test, précédé d'un signe qui dit s'il a réussi.
private method showTest(test: int, isPassed: bool) {
    if (Shared.isLineOpen) { println(); }
    let hasColors = isScreen(OUT) && findEnvironment("NO_COLOR") == 0;
    let color = if (!hasColors) "" else if (isPassed) "\u{1B}[32m" else "\u{1B}[31m";
    println("${marginOf(test)}${color}${if (isPassed) "✓" else "✗"}${if (hasColors) "\u{1B}[0m" else ""} ${sharedText(peek(test))}");
}
private method(string) marginOf(test: int) { return if (peek(test + 8) != 0) "  " else ""; }

// Le message d'un test qui échoue, sous son nom.
private method explain(test: int, where: string?, message: string) {
    Engine.hasInk = isScreen(OUT) && findEnvironment("NO_COLOR") == 0;
    let start = Engine.textTop;
    addFrame(where, message, marginOf(test) + "  ");
    let count = Engine.textTop - start;
    Engine.textTop = start;
    printBytes(Engine.text + start, count);
}

// Une erreur d'exécution pendant un test.
private method failTest(message: string, where: string?) {
    showTest(Shared.test, false);
    explain(Shared.test, where, message);
    leaveProgram(101);
}

// Une condition fausse. `left` et `right` : les deux valeurs comparées, ou 0 s'il n'y a rien à montrer.
private method failCheck(where: string, left: int, right: int) {
    let test = Shared.test;
    showTest(test, false);
    var message = "Cette condition est fausse.";
    if (Engine.thrown == 0) {           // afficher ces valeurs a pu lancer une erreur
        if (left != 0) { message += "\nÀ gauche : ${sharedText(left)}"; }
        if (right != 0) { message += "\nÀ droite : ${sharedText(right)}"; }
    }
    explain(test, where, message);
    leaveProgram(101);
}

// Lance un seul test, dans un processus qui n'est qu'à lui.
private method runTest(test: int, run: int) {
    Shared.test = test;
    callWith(run, test);
    showTest(test, true);
    leaveProgram(0);
}

// Lance ces tests l'un après l'autre avec cette fonction, écrite avec le programme. Renvoie 1 si l'un d'eux échoue, sinon 0.
private method(int) runTests(tests: int, count: int, run: int) {
    let wanted = wantedTest();
    if (wanted >= 0) { runTest(tests + wanted * TEST_SIZE, run); }
    var failed = 0;
    var file = 0;
    for (let i in 0..<count) {
        let test = tests + i * TEST_SIZE;
        if (peek(test + 8) != file) {
            file = peek(test + 8);
            println(sharedText(file));
        }
        flushOutput();                  // sinon, le test l'afficherait aussi
        let code = testApart(test, i, run);
        if (code < 0) { panic("Je n'arrive pas à lancer ce test.\nPourquoi : trop de programmes tournent peut-être déjà.", null); }
        if (code == 0) { continue; }
        failed++;
        if (code == 101) { continue; }  // il a déjà dit pourquoi
        showTest(test, false);
        let signal = code - 128;        // ce qui l'a arrêté, s'il n'a pas fini de lui-même
        explain(test, null, "Ce test s'est arrêté d'un coup : ${if (signal == 11) "il a touché à une mémoire interdite.\nPourquoi : cela vient "
            + "sans doute d'une fonction d'un bloc « extern », à qui l'on a donné une mauvaise valeur."
            else if (signal == 9) "c'est le système qui l'a arrêté.\nPourquoi : il n'y avait peut-être plus assez de mémoire."
            else if (signal == 6) "une faute a été trouvée, dans sa mémoire ou par une bibliothèque."
            else if (signal > 0) "le système lui a envoyé le signal ${signal}." else "son code de fin est ${code}."}");
    }
    let passed = count - failed;
    let ending = if (failed > 0) ", ${failed} échec${if (failed > 1) "s" else ""}" else "";
    println("${passed} test${if (passed > 1) "s" else ""} réussi${if (passed > 1) "s" else ""}${ending}");
    return min(failed, 1);
}
