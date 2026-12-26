// --- Départ, arrêt et erreurs -------------------------------------------------------------------

private method begin(stack: int) { Shared.stack = stack; }

private method(int) programArgs(type: int) {
    let count = max(peek(Shared.stack) - 1, 0);
    let list = newList(type, count, 8);
    for (let i in 0..<count) {
        let text = peek(Shared.stack + 16 + i * 8);
        poke(peek(list + 32) + i * 8, textFromBytes(text, lengthOfC(text)));
    }
    return list;
}

// La longueur d'un texte du système, qui finit par un octet nul.
private method(int) lengthOfC(at: int) {
    var n = 0;
    while (peek1(at + n) != 0) { n++; }
    return n;
}

private method exitWith(code: int) {
    if (Shared.tidy != 0) { callWith(Shared.tidy, 0); }
    // Avec des tâches, le C attendrait peut-être un fil en train de travailler ou de lire au clavier.
    if (!hasTasks() && Shared.libc != 0) { callLibc(C_EXIT, code & 0xFF, 0, 0, 0); }
    system(231, code & 0xFF, 0, 0);
    stop();
}

private method leaveProgram(code: int) {
    stopOthers();
    flushOutput();
    exitWith(code);
}

// La fin normale du programme : il n'a plus de tâche, et le C a peut-être des choses à terminer.
private method endProgram(code: int) {
    flushOutput();
    if (Shared.tidy != 0) { callWith(Shared.tidy, 0); }
    if (Shared.libc != 0) { callLibc(C_EXIT, code & 0xFF, 0, 0, 0); }
    exitWith(code);
}

// Le programme va s'arrêter. Si une autre tâche l'arrête déjà, celle-ci n'a plus rien à dire, et attend la fin.
private method stopOthers() {
    if (!hasTasks() || Engine.isStopping) { return; }
    if (exchange(common() + STOPPING, 1) != 0) { while (true) { system(34, 0, 0, 0); } }
    Engine.isStopping = true;
}

// exit(code) : tout s'arrête là, sans lancer les destructeurs. Ce qui est déjà affiché n'est pas perdu.
private method exitNow(code: int, where: string) {
    if (isTesting() && Shared.test != 0) { panic("exit(${code}) arrête le programme", where); }     // exit(0) ferait croire que ce test a réussi
    leaveProgram(code);
}

private method panic(message: string, where: string?) {
    stopOthers();
    if (isTesting() && Shared.test != 0) { failTest(message, where); }
    startPrinting();                    // ce qu'affiche une autre tâche ne coupe pas le message
    flushOutput();
    showError("erreur d'exécution");
    if (where != null) { showError(" à "); showError(where); }
    showError(" : ");
    showError(message);
    showError("\n");
    exitWith(101);
}

private method panicIndex(i: int, length: int, where: string) { panic("indice ${i} hors limites (longueur ${length})", where); }
private method panicSize(size: int, where: string) { panic("taille de tableau négative (${size})", where); }
private method panicShift(n: int, where: string) { panic("décalage d'un nombre négatif de bits (${n})", where); }

// Une erreur que rien n'a attrapée : montre ce qu'elle contient. `place` : ce qui l'a lancée, si ce n'est pas le programme lui-même.
private method reportUncaught(place: string?) {
    stopOthers();
    var error = Engine.thrown;
    let name = nameOfType(peek(error + 8));
    Engine.thrown = 0;
    let start = Engine.textTop;
    addError(error);
    if (Engine.thrown != 0) {           // afficher l'erreur en a lancé une autre
        release(Engine.thrown);
        Engine.thrown = 0;
        Engine.textTop = start;
    }
    let text = textAt(endText(start));
    // Un « toString » ne dit pas toujours de quelle erreur il s'agit.
    let isNamed = text.startsWith(name);
    if (isTesting() && Shared.test != 0) {
        failTest("erreur non attrapée : ${if (isNamed) "" else name}${if (isNamed || text == "") "" else " : "}${text}", sharedText(peek(error + 16)));
    }
    let title = if (isNamed) "" else name + (if (text == "") "" else " : ");
    startPrinting();
    flushOutput();
    showError("erreur non attrapée à ${sharedText(peek(error + 16))}${if (place != null) ", dans ${place}" else ""} :\n${title}${text}\n");
    endPrinting();
    release(error);
}

// Ajoute au texte en construction ce que contient une erreur.
private method addError(error: int) { callWith(peek(peek(error + 8) + 80), error); }
