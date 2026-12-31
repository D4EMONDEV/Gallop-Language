// --- Les arguments et l'environnement, sous Windows ----------------------------------------------------------
// Windows les donne chacun en un seul morceau. On en refait ce que Linux donne à un programme : le nombre d'arguments, l'adresse de chacun, un
// zéro, puis de même pour les variables de l'environnement.

private method begin(stack: int) {
    askShort("SetErrorMode", [1]);          // jamais de fenêtre d'erreur du système
    if (peek2(PROGRAM + peek4(PROGRAM + 0x3C) + 0x5C) == 2) { findTerminal(); }
    watchFaults();
    Shared.stack = readCommandLine(ask("GetCommandLineW", []));
}

// Windows ne donne pas de terminal à un programme qui ouvre des fenêtres : voir compiler/m_pe.gp. Lancé depuis un terminal, il s'y raccroche.
// Sinon, ce qu'il affiche est perdu, mais ses messages d'erreur sont gardés pour showTrouble.
private method findTerminal() {
    let input = directedTo(IN);
    let output = directedTo(OUT);
    let errors = directedTo(ERRORS);
    let hasTerminal = askShort("AttachConsole", [-1]) != 0;
    for (let file in [IN, OUT, ERRORS]) {
        let own = if (file == IN) input else if (file == OUT) output else errors;
        if (own != 0) { ask("SetStdHandle", [file, own]); continue; }               // ce terminal a pris sa place
        if (file == ERRORS && !hasTerminal) { Shared.trouble = newBlock(TROUBLE_SIZE); continue; }
        let name = wideOf(cText(if (!hasTerminal) "NUL" else if (file == IN) "CONIN$" else "CONOUT$"));
        ask("SetStdHandle", [file, ask("CreateFileW", [name, 0xC0000000, 3, 0, 3, 0, 0])]);
        dropWide(name);
    }
}

// Le fichier, ou l'autre programme, vers lequel celui-ci est déjà dirigé ; 0 si ce n'est nulle part.
private method(int) directedTo(file: int) {
    let own = handleOf(file);
    return if (askShort("GetFileType", [own]) == 0) 0 else own;
}

private let MOST_TROUBLE = 3000;            // des octets, après leur nombre ; puis le même texte pour Windows, et le nom du programme
private let TROUBLE_SIZE = 10032;
private method keepTrouble(from: int, count: int) {
    let old = peek(Shared.trouble);
    let more = min(count, MOST_TROUBLE - old);
    copyBytes(Shared.trouble + 8 + old, from, more);
    poke(Shared.trouble, old + more);
}

// Montre ces messages, avant de s'arrêter. Sans créer d'objet : la mémoire du programme est peut-être abîmée.
private method showTrouble() {
    let trouble = Shared.trouble;
    if (trouble == 0 || peek(trouble) == 0) { return; }
    Shared.trouble = 0;
    Shared.isEnding = true;
    let text = trouble + 8 + MOST_TROUBLE;
    askShort("MultiByteToWideChar", [65001, 0, trouble + 8, peek(trouble), text, MOST_TROUBLE]);
    unframe(text);
    let name = text + MOST_TROUBLE * 2 + 8;
    let size = askShort("GetModuleFileNameW", [0, name, 500]);
    var title = name;
    for (let i in 0..<size) { if (peek2(name + i * 2) == 92) { title = name + i * 2 + 2; } }
    // Un programme qui n'ouvre pas de fenêtre n'a pas besoin de user32 : il ne le nomme pas dans son en-tête.
    copyBytes(trouble, cText("user32.dll"), 11);
    let library = ask("LoadLibraryA", [trouble]);
    copyBytes(trouble, cText("MessageBoxW"), 12);
    let show = ask("GetProcAddress", [library, trouble]);
    if (show != 0) { askAt(show, [0, text, title, 0x10010]); }
}

// La boîte de Windows est déjà un cadre : le dernier message, celui de l'arrêt, y perd le sien.
private method unframe(text: int) {
    var from = -1;
    var n = 0;
    while (peek2(text + n * 2) != 0) {
        if (peek2(text + n * 2) == 0x256D) { from = n; }    // ╭
        n++;
    }
    if (from < 0) { return; }
    var to = from;
    var isBorder = false;
    for (let i in from..<n) {
        let c = peek2(text + i * 2);
        isBorder = c >= 0x2500 && c < 0x2580 || isBorder && c == 32;
        if (!isBorder) { poke2(text + to * 2, c); to++; }
    }
    poke2(text + to * 2, 0);
}

// Découpe la ligne de commande comme le font les programmes de Windows : un espace sépare, des guillemets réunissent, et « \" » est un guillemet.
private method(int) readCommandLine(line: int) {
    let start = Engine.textTop;
    let size = wideLength(line);
    let places = take((size + 4) * 8);
    var count = 0;
    var at = line;
    let end = line + size * 2;
    let part = take(size * 2 + 2);
    while (at < end) {
        var isQuoted = false;
        var n = 0;                          // la longueur de cet argument
        while (at < end && (isQuoted || peek2(at) != 32 && peek2(at) != 9)) {
            var slashes = 0;
            while (count > 0 && at < end && peek2(at) == 92) { slashes++; at += 2; }        // le nom du programme n'a pas de « \" »
            let isQuote = at < end && peek2(at) == 34;
            for (let i in 0..<(if (isQuote) slashes / 2 else slashes)) { poke2(part + n * 2, 92); n++; }
            if (isQuote && slashes % 2 == 1) { poke2(part + n * 2, 34); n++; at += 2; }
            else if (isQuote) {
                if (isQuoted && count > 0 && at + 2 < end && peek2(at + 2) == 34) { poke2(part + n * 2, 34); n++; at += 4; }
                else { isQuoted = !isQuoted; at += 2; }
            } else if (slashes == 0) { poke2(part + n * 2, peek2(at)); n++; at += 2; }
        }
        poke(places + count * 8, Engine.textTop - start);
        addWide(part, n);
        addChar(0);
        count++;
        while (at < end && peek2(at) is 32 or 9) { at += 2; }
    }
    give(part, size * 2 + 2);
    let whole = take(8 + (count + 2) * 8 + Engine.textTop - start);
    let texts = whole + 8 + (count + 2) * 8;
    copyBytes(texts, Engine.text + start, Engine.textTop - start);
    Engine.textTop = start;
    poke(whole, count);
    for (let i in 0..<count) { poke(whole + 8 + i * 8, texts + peek(places + i * 8)); }
    poke(whole + 8 + count * 8, 0);
    give(places, (size + 4) * 8);
    return whole;
}

// L'adresse de ce que vaut cette variable du système, ou 0. Windows ne distingue pas les majuscules. HOME, qu'il ne connaît pas, y est le dossier
// personnel, pour qu'un même programme range ses affaires au même endroit partout.
private method(int) findEnvironment(name: string) {
    let known = findVariable(name);
    return if (known == 0 && name == "HOME") findVariable("USERPROFILE") else known;
}

private method(int) findVariable(name: string) {
    if (Shared.environment == 0) { readEnvironment(); }
    let s = addressOf(name);
    let size = textSize(s);
    if (size == 0) { return 0; }
    var at = Shared.environment;
    while (peek1(at) != 0) {
        var i = 0;
        while (i < size && upperByte(peek1(at + i)) == upperByte(peek1(s + TEXT + i)) && peek1(at + i) != 0) { i++; }
        if (i == size && peek1(at + size) == 61) { return at + size + 1; }
        at += lengthOfC(at) + 1;
    }
    return 0;
}
private method(int) upperByte(c: int) { return if (c >= 97 && c <= 122) c - 32 else c; }

// Une fois pour toutes : « NOM=valeur », l'une après l'autre, puis un octet nul. Le dossier personnel y est écrit avec des « / ».
private method readEnvironment() {
    let from = ask("GetEnvironmentStringsW", []);
    let start = Engine.textTop;
    var at = from;
    while (peek2(at) != 0) {
        let size = wideLength(at);
        let place = Engine.textTop;
        addWide(at, size);
        addChar(0);
        if (sameStart(Engine.text + place, cText("USERPROFILE="), 12)) {
            for (let i in place..<Engine.textTop) { if (peek1(Engine.text + i) == 92) { poke1(Engine.text + i, 47); } }
        }
        at += size * 2 + 2;
    }
    addChar(0);
    let size = Engine.textTop - start;
    let to = take(size);
    copyBytes(to, Engine.text + start, size);
    Engine.textTop = start;
    askShort("FreeEnvironmentStringsW", [from]);
    Shared.environment = to;
}

// --- Fautes ---
// Windows appelle cette méthode quand la pile est pleine, ou après un accès interdit à la mémoire : elle dit pourquoi le programme s'arrête.

private let PROGRAM = 0x400000;             // voir compiler/m_pe.gp

private method watchFaults() {
    poke4(room() + SCRATCH, 65536);
    askShort("SetThreadStackGuarantee", [room() + SCRATCH]);        // de quoi l'afficher, la pile étant pleine
    ask("AddVectoredExceptionHandler", [1, calledByWindows("faultFound")]);
}

// De même pour une faute dans une bibliothèque, si elle ne s'en occupe pas elle-même : voir compiler/m_pe.gp. Répondre 1 laisse Windows continuer.
private method(int) faultLeft(what: int, b: int, c: int, d: int) {
    if ((peek4(what + 4) & 0x66) != 0) { return 1; }        // il range déjà après une autre
    if (Engine.called == 0 || Engine.isAtFault) { stopAtOnce("il a touché à une mémoire interdite.\n╰─\n"); }
    Engine.isAtFault = true;
    stopOthers();
    flushOutput();                          // ce que le programme a affiché attend peut-être encore
    panicForeign(match (peek4(what)) {
        0xC000001D => 4;
        0xC0000005 => 11;
        0xC0000006 => 7;
        0xC000008E, 0xC0000094, 0xC0000095 => 8;
        else => 6;
    });
    return 1;
}

private method(int) faultFound(what: int, b: int, c: int, d: int) {
    let kind = peek4(peek(what));
    // Les bibliothèques de Windows provoquent parfois une faute qu'elles rattrapent elles-mêmes : seules comptent celles de ce programme, qui va
    // de 0x400000 à la taille écrite dans son en-tête.
    let place = peek(peek(what) + 16) - PROGRAM;
    let isOurs = place >= 0 && place < peek4(PROGRAM + peek4(PROGRAM + 0x3C) + 0x50);
    if (!isOurs && kind != 0xC00000FD) { return 0; }
    if (kind == 0xC00000FD) {
        let from = peek(peek(what + 8) + 0x98) + 65536;     // là où en était la pile
        stopOthers();                                       // une autre tâche a pu déborder en même temps
        Shared.isFull = true;
        panicDeep(from, from + 1_048_576);
    }
    let why = match (kind) {
        0xC0000005 => "il a touché à une mémoire interdite.\n╰─\n";
        0xC000001D => "le processeur ne connaît\n│  pas l'une de ses instructions.\n╰─\n";
        else => null;
    } ?? return 0;                          // Windows s'en occupe
    stopAtOnce(why);
    return 0;
}

private method stopAtOnce(why: string) {
    if (isTesting() && Shared.test != 0) { ask("TerminateProcess", [-1, 139]); }       // « gallop test » dira pourquoi
    // Sans créer d'objet : la mémoire du programme est peut-être abîmée.
    showError("╭─ Erreur\n│\n│  Le programme s'est arrêté d'un coup : ");
    showError(why);
    keepOpen();
    showTrouble();
    ask("TerminateProcess", [-1, 139]);      // tout de suite, sans prévenir les bibliothèques
}
