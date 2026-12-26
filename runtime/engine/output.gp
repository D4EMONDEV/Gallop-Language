// --- Affichage et saisie ----------------------------------------------------------------------------

private let OUTPUT_ROOM = 65536;

private method(bool) writeBytesTo(file: int, from: int, count: int) {
    var at = from;
    while (at < from + count) {
        let done = system(1, file, at, from + count - at);
        if (done == -4) { continue; }           // interrompu par un signal
        if (done <= 0) { return false; }
        at += done;
    }
    return true;
}

// Avec des tâches, une seule affiche à la fois : la ligne de l'une ne se mêle pas à celle de l'autre. On peut le demander plusieurs fois.
private method startPrinting() {
    if (!hasTasks()) { return; }
    if (Engine.printing == 0) { lock(OUTPUT); }
    Engine.printing++;
}
private method endPrinting() {
    if (!hasTasks()) { return; }
    Engine.printing--;
    if (Engine.printing == 0) { unlock(OUTPUT); }
}

private method flushOutput() {
    if (hasTasks()) { startPrinting(); }
    if (Shared.libc != 0) { flushC(); }
    else {
        let count = Shared.outputLength;
        Shared.outputLength = 0;
        if (count > 0) { writeBytesTo(1, Shared.output, count); }
    }
    if (hasTasks()) { endPrinting(); }
}

private method printBytes(from: int, count: int) {
    if (isTesting() && count > 0) { Shared.isLineOpen = peek1(from + count - 1) != 10; }
    if (Shared.libc != 0) { printWithC(from, count); return; }
    if (Shared.output == 0) {
        Shared.output = mapPages(OUTPUT_ROOM);
        Shared.isTerminal = system(16, 1, 0x5401, room() + SCRATCH) == 0;
    }
    if (Shared.outputLength + count > OUTPUT_ROOM) { flushOutput(); }
    if (count > OUTPUT_ROOM) { writeBytesTo(1, from, count); return; }
    copyWords(Shared.output + Shared.outputLength, from, count);
    Shared.outputLength += count;
    if (Shared.isTerminal) {            // sur un écran, chaque ligne se voit aussitôt
        for (let i in 0..<count) { if (peek1(from + i) == 10) { flushOutput(); return; } }
    }
}

private method print(s: int, isLine: bool) {
    if (hasTasks()) { startPrinting(); }
    if (s != 0) { printBytes(s + 40, peek(s + 16)); }
    if (isLine) { printBytes(addressOf("\n") + 40, 1); }
    if (hasTasks()) { endPrinting(); }
}

// Affiche la fin du texte en construction.
private method printFrom(start: int, isLine: bool) {
    if (isLine) { addChar(10); }
    let count = Engine.textTop - start;
    Engine.textTop = start;
    if (hasTasks()) { startPrinting(); }
    printBytes(Engine.text + start, count);
    if (hasTasks()) { endPrinting(); }
}

private method showError(text: string) { writeBytesTo(2, addressOf(text) + 40, peek(addressOf(text) + 16)); }

// Sur la sortie d'erreur. Ce qui a déjà été affiché passe avant, pour que l'écran garde l'ordre du programme.
private method printError(s: int, isLine: bool) {
    startPrinting();
    flushOutput();
    let start = Engine.textTop;
    if (s != 0) { addText(s); }
    if (isLine) { addChar(10); }
    let count = Engine.textTop - start;
    Engine.textTop = start;
    writeBytesTo(2, Engine.text + start, count);
    endPrinting();
}

private let INPUT_ROOM = 65536;

// De nouveaux octets de l'entrée ; false s'il n'y en a plus.
private method(bool) fillInput() {
    if (Shared.input == 0) { Shared.input = mapPages(INPUT_ROOM); }
    while (true) {
        let count = system(0, 0, Shared.input, INPUT_ROOM);
        if (count == -4) { continue; }
        Shared.inputStart = 0;
        Shared.inputEnd = max(count, 0);
        return count > 0;
    }
}

private method(string?) takeLine() {
    flushOutput();                      // le message d'invite doit être visible avant d'attendre
    if (hasTasks()) { lock(INPUT); }    // une ligne n'arrive entière qu'à une seule tâche
    let start = Engine.textTop;
    var isFinished = false;
    var hasRead = false;
    while (!isFinished) {
        if (Shared.inputStart == Shared.inputEnd && !fillInput()) { break; }
        hasRead = true;
        var i = Shared.inputStart;
        while (i < Shared.inputEnd && peek1(Shared.input + i) != 10) { i++; }
        isFinished = i < Shared.inputEnd;
        addBytes(Shared.input + Shared.inputStart, i - Shared.inputStart);
        Shared.inputStart = if (isFinished) i + 1 else i;
    }
    if (hasTasks()) { unlock(INPUT); }
    if (!hasRead) { return null; }
    if (Engine.textTop > start && peek1(Engine.text + Engine.textTop - 1) == 13) { Engine.textTop--; }      // une fin de ligne de Windows
    let line = textFromBytes(Engine.text + start, Engine.textTop - start);
    Engine.textTop = start;
    return textAt(line);
}

// Lit exactement `size` octets ; null si l'entrée se termine avant.
private method(string?) takeInput(size: int, where: string) {
    if (size < 0) { panic("« readInput » ne peut pas lire un nombre négatif d'octets", where); }
    flushOutput();
    if (hasTasks()) { lock(INPUT); }
    let start = Engine.textTop;
    var left = size;
    while (left > 0) {
        if (Shared.inputStart == Shared.inputEnd && !fillInput()) { break; }
        let count = min(left, Shared.inputEnd - Shared.inputStart);
        addBytes(Shared.input + Shared.inputStart, count);
        Shared.inputStart += count;
        left -= count;
    }
    if (hasTasks()) { unlock(INPUT); }
    Engine.textTop = start;
    return if (left > 0) null else textAt(textFromBytes(Engine.text + start, size));
}
