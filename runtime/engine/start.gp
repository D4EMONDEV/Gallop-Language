// --- Départ, arrêt et erreurs -------------------------------------------------------------------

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
    // Et il n'y a plus rien à lui demander s'il vient de s'arrêter en route.
    if (!hasTasks() && Shared.libc != 0 && !(Engine.isAtFault && Engine.called != 0)) { callLibc(C_EXIT, code & 0xFF, 0, 0, 0); }
    quit(code);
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
    if (exchange(common() + STOPPING, 1) != 0) { sleepForever(); }
    Engine.isStopping = true;
}

// exit(code) : tout s'arrête là, sans lancer les destructeurs. Ce qui est déjà affiché n'est pas perdu.
private method exitNow(code: int, where: string) {
    if (isTesting() && Shared.test != 0) { panic("« exit(${code}) » arrête tout le programme, et ce test avec lui.", where); }     // exit(0) ferait croire que ce test a réussi
    leaveProgram(code);
}

private method panic(message: string, where: string?) {
    stopOthers();
    if (Engine.isFraming) {             // il ne reste même plus de quoi montrer le message
        showError("Erreur : ");
        showError(message);
        showError("\n");
        exitWith(101);
    }
    Engine.isFraming = true;
    if (isTesting() && Shared.test != 0) { failTest(message, where); }
    startPrinting();                    // ce qu'affiche une autre tâche ne coupe pas le message
    flushOutput();
    showFrame(where, message);
    exitWith(101);
}

private method panicIndex(i: int, length: int, where: string) { panic(noPlace(i, length, "le tableau", "élément"), where); }
private method panicSize(size: int, where: string) { panic("Un tableau ne peut pas contenir ${size} éléments.", where); }
// Le calcul « a signe b » donne un nombre qui ne tient pas dans un int ; avec « ( », c'est l'opposé de a. Sans signe, ses deux nombres ne sont pas connus, et a dit de quel côté.
private method panicFar(a: int, b: int, sign: int, where: string) {
    let isMore = if (sign == int('+') || sign == 0) a > 0 else if (sign == int('-')) a >= 0 else (a < 0) == (b < 0);
    let what = if (sign == 0) "Ce calcul donne un nombre" else if (sign == int('(')) "-(${a}) est" else "${a} ${char(sign)} ${b} est";
    panic(whyFar(what, isMore), where);
}
private method(string) whyFar(what: string, isMore: bool) {
    return "${what} ${if (isMore) "trop grand" else "trop petit"} pour un « int ».\nPourquoi : un « int » ${if (isMore) "s'arrête à 9223372036854775807" else "commence à -9223372036854775808"}."
        + "\nSolution : prends un « double » : il va bien plus loin, mais arrondit les grands nombres.";
}
private method panicShift(n: int, where: string) {
    panic("Un décalage attend un nombre de bits positif, et tu donnes ${n}.\nSolution : pour aller dans l'autre sens, échange « << » et « >> ».", where);
}

// La pile est pleine : trop d'appels attendent leur réponse. L'appel qui revient le plus souvent de `from` à `end` en est la cause. On n'y prend
// rien à personne : la faute a pu arriver pendant que le moteur rangeait sa mémoire, et le message se fait donc dans des pages neuves.
private method panicDeep(from: int, end: int) {
    useFreshText();
    Engine.called = 0;
    let call = mostCalled(from, end);
    if (call == 0) { panic(TOO_DEEP, null); }
    panic(sharedText(peek(call + 16)), sharedText(peek(call + 8)));
}
private let FRESH_TEXT = 65536;
private let TOO_DEEP = "Le programme n'a plus de place pour ses appels et ses tableaux de taille fixe.\nPourquoi : une méthode s'appelle peut-être elle-même sans fin, ou un tableau de taille fixe est trop grand.";

// Il reste aussi dans la pile des adresses d'appels déjà finis. On remonte donc d'un appel à celui qui l'a fait, tant que la table les connaît ;
// si elle ne les connaît pas tous, on compte simplement tout ce qui ressemble à l'un d'eux.
private method useFreshText() {
    Engine.text = askPages(FRESH_TEXT);
    Engine.textTop = 0;
    Engine.textRoom = if (Engine.text == 0) 0 else FRESH_TEXT;
}

// La fonction d'une bibliothèque a fait une faute, dont Linux donne le numéro.
private method panicForeign(signal: int) {
    useFreshText();
    let name = "« ${sharedText(peek(Engine.called + 8))} »";
    panic(match (signal) {
        4 => "${name} a trouvé une faute, et s'est arrêtée.\nPourquoi : c'est une fonction d'une bibliothèque, et elle a sans doute reçu une mauvaise valeur.";
        6 => "${name} a arrêté le programme.\nPourquoi : c'est une fonction d'une bibliothèque, et elle a trouvé une faute. Elle a peut-être dit laquelle juste au-dessus.";
        7 => "${name} a voulu lire une mémoire qui n'existe pas.\nPourquoi : c'est une fonction d'une bibliothèque, et elle a sans doute reçu une mauvaise valeur.";
        8 => "${name} a fait un calcul impossible, comme une division par zéro.\nPourquoi : c'est une fonction d'une bibliothèque, et elle a sans doute reçu une mauvaise valeur.";
        else => "${name} a touché à une mémoire interdite.\nPourquoi : c'est une fonction d'une bibliothèque. Elle a sans doute reçu une mauvaise valeur, ou une adresse qui ne sert plus.";
    }, sharedText(peek(Engine.called)));
}

private method(int) mostCalled(from: int, end: int) {
    if (peek(circles()) == 0) { return 0; }
    var start = from;
    while (start < min(from + 65536, end) && !isChain(start, end)) { start += 8; }
    var at = start;
    let isKnown = at < min(from + 65536, end);
    if (!isKnown) { at = from; }
    while (at < end) {
        let call = callAt(at);
        if (call != 0) { poke(call + 24, peek(call + 24) + 1); }
        at += if (isKnown && call != 0) peek(call + 32) else 8;
    }
    var best = 0;
    for (let i in 0..<peek(circles())) {
        let call = circles() + 8 + i * CALL_SIZE;
        if (peek(call + 8) != 0 && peek(call + 24) > (if (best == 0) 0 else peek(best + 24))) { best = call; }
    }
    return best;
}
private let CALL_SIZE = 40;                 // voir circleBlock, dans compiler/m_program.gp

// Peut-on remonter d'appel en appel à partir d'ici, jusqu'au bout ou assez longtemps ?
private method(bool) isChain(start: int, end: int) {
    var at = start;
    for (let _ in 1..1000) {
        let call = callAt(at);
        if (call == 0) { return false; }
        at += peek(call + 32);
        if (at >= end) { return true; }
    }
    return true;
}

// L'appel qui doit revenir à l'adresse rangée ici ; 0 si ce n'en est pas une. La table est dans l'ordre.
private method(int) callAt(at: int) {
    let back = peek(at);
    let first = circles() + 8;
    var low = 0;
    var high = peek(circles()) - 1;
    if (back < peek(first) || back > peek(first + high * CALL_SIZE)) { return 0; }
    while (low < high) {
        let middle = (low + high) / 2;
        if (peek(first + middle * CALL_SIZE) < back) { low = middle + 1; } else { high = middle; }
    }
    return if (peek(first + low * CALL_SIZE) == back) first + low * CALL_SIZE else 0;
}

private method(string) noPlace(i: int, length: int, what: string, item: string) {
    return "La place ${i} n'existe pas : ${what} ${if (length == 0) "est vide" else if (length == 1) "n'a qu'un ${item}, à la place 0"
        else "a ${length} ${item}s, de 0 à ${length - 1}"}.";
}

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
    let title = if (text.startsWith(name)) "" else name + (if (text == "") "" else " : ");
    let message = "Personne n'attrape cette erreur${if (place != null) ", lancée dans ${place}" else ""} : ${title}${text}\n"
        + "Solution : attrape-la avec « try { ... } catch (e: ${name}) { ... } ».";
    if (isTesting() && Shared.test != 0) {
        failTest(message, sharedText(peek(error + 16)));
    }
    startPrinting();
    flushOutput();
    showFrame(sharedText(peek(error + 16)), message);
    endPrinting();
    release(error);
}

// Ajoute au texte en construction ce que contient une erreur.
private method addError(error: int) { callWith(peek(peek(error + 8) + 80), error); }
