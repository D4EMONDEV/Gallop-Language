// --- Le cadre des messages ---------------------------------------------------------------------------
// Le même que celui du compilateur : voir compiler/frame.gp. Il se fait dans la place du texte en construction, et ne crée aucun objet : la
// mémoire manque peut-être.
//
//     ╭─ Erreur ── jeu.gp:5:9
//     │
//     │  println(tableau[3]);
//     │          ^^^^^^^^^^
//     │  La place 3 n'existe pas : le tableau a 3 éléments, de 0 à 2.
//     ╰─

private let FRAME_ROOM = 76;                // la largeur du texte

private let RED = "\u{1B}[31m";
private let BOLD = "\u{1B}[1m";
private let PLAIN = "\u{1B}[0m";

private method addInk(ink: string) { if (Engine.hasInk) { addWords(ink); } }

// Un signe du bord. `margin` : ce qui décale tout le cadre.
private method addBorder(margin: string, mark: string) {
    addWords(margin);
    addInk(RED);
    addWords(mark);
    addInk(PLAIN);
}

private method(int) lineEnd(from: int, end: int) {
    var at = from;
    while (at < end && peek1(at) != 10) { at++; }
    return at;
}

// `where` : l'endroit, puis, si le programme vient de « gallop run » ou de « gallop test », sa ligne et ce qui la souligne.
// `message` : une phrase, puis au besoin d'autres lignes, dont « Pourquoi : ... » et « Solution : ... ».
private method addFrame(where: string?, message: string, margin: string) {
    addBorder(margin, "╭─");
    addInk(BOLD); addInk(RED);
    addWords(" Erreur");
    addInk(PLAIN);
    if (where != null) {
        let from = addressOf(where) + TEXT;
        let end = from + textSize(from - TEXT);
        var at = lineEnd(from, end);
        addBorder("", " ──");
        addChar(32);
        addBytes(from, at - from);
        addChar(10);
        addBorder(margin, "│");
        var isUnder = false;
        while (at < end) {
            let next = lineEnd(at + 1, end);
            addChar(10);
            addBorder(margin, "│  ");
            if (isUnder) { addInk(BOLD); addInk(RED); }
            addBytes(at + 1, next - at - 1);
            if (isUnder) { addInk(PLAIN); }
            isUnder = true;
            at = next;
        }
    } else {
        addChar(10);
        addBorder(margin, "│");
    }
    var at = addressOf(message) + TEXT;
    let end = at + textSize(at - TEXT);
    var hasBranch = false;
    while (at <= end) {
        let next = lineEnd(at, end);
        let isWhy = next - at > 10 && sameStart(at, addressOf("Pourquoi") + TEXT, 8);
        let isBranch = isWhy || next - at > 10 && sameStart(at, addressOf("Solution") + TEXT, 8);
        addChar(10);
        if (isBranch) {
            if (!hasBranch) { addBorder(margin, "│"); addChar(10); }
            hasBranch = true;
            addBorder(margin, if (next == end) "╰─ " else "├─ ");
            addInk(BOLD);
            addInk(if (isWhy) "\u{1B}[36m" else "\u{1B}[32m");
            addBytes(at, 8);
            addInk(PLAIN);
            addWrapped(at + 8, next, 8, margin, if (next == end) "   " else "│  ", "");
        } else {
            addBorder(margin, if (next == at) "│" else "│  ");
            addInk(BOLD);
            addWrapped(at, next, 0, margin, "│  ", BOLD);
            addInk(PLAIN);
        }
        at = next + 1;
    }
    addChar(10);
    if (!hasBranch) { addBorder(margin, "╰─"); addChar(10); }
}

// Ajoute ces octets, coupés en lignes comme le fait « cutLines », dans compiler/frame.gp. `used` : ce que contient déjà la première ; `edge` : le
// bord des suivantes, et `ink` leur couleur.
private method addWrapped(from: int, end: int, used: int, margin: string, edge: string, ink: string) {
    var start = from;           // de la ligne en cours
    var fit = from;             // la fin de ce qui y tient
    var width = used;           // en caractères, jusqu'ici
    var kept = 0;               // et jusqu'à `fit`
    var depth = 0;              // entre « et »
    for (let at in from..end) {
        if (at < end) {
            let b = peek1(at);
            if (b == 0xC2 && peek1(at + 1) == 0xAB) { depth++; }
            if (b == 0xC2 && peek1(at + 1) == 0xBB && depth > 0) { depth--; }
            if (b != 32 || depth > 0 || at == from || isStuck(at + 1, end)) {
                if ((b & 0xC0) != 0x80) { width++; }
                continue;
            }
        }
        if (width > FRAME_ROOM && fit > start) {
            addBytes(start, fit - start);
            addInk(PLAIN);
            addChar(10);
            addBorder(margin, edge);
            addInk(ink);
            start = fit + 1;
            width -= kept + 1;
        }
        fit = at;
        kept = width;
        width++;
    }
    addBytes(start, end - start);
}

// Ce signe ne commence pas une ligne : « : ; ? ! ».
private method(bool) isStuck(at: int, end: int) {
    if (at >= end) { return false; }
    let b = peek1(at);
    return b == 58 || b == 59 || b == 63 || b == 33 || b == 0xC2 && peek1(at + 1) == 0xBB;
}

// Montre ce message sur la sortie d'erreur.
private method showFrame(where: string?, message: string) {
    Engine.hasInk = isScreen(ERRORS) && findEnvironment("NO_COLOR") == 0;
    let start = Engine.textTop;
    addFrame(where, message, "");
    writeBytesTo(ERRORS, Engine.text + start, Engine.textTop - start);
    Engine.textTop = start;
}

// Seulement l'endroit, sans sa ligne.
private method(string) placeOnly(where: string) {
    let from = addressOf(where) + TEXT;
    return textAt(textFromBytes(from, lineEnd(from, from + textSize(from - TEXT)) - from));
}
