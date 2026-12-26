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

private method flushOutput() {
    if (Engine.libc != 0) { flushC(); return; }
    let count = Engine.outputLength;
    Engine.outputLength = 0;
    if (count > 0) { writeBytesTo(1, Engine.output, count); }
}

private method printBytes(from: int, count: int) {
    if (isTesting() && count > 0) { Engine.isLineOpen = peek1(from + count - 1) != 10; }
    if (Engine.libc != 0) { printWithC(from, count); return; }
    if (Engine.output == 0) {
        Engine.output = mapPages(OUTPUT_ROOM);
        Engine.isTerminal = system(16, 1, 0x5401, room() + SCRATCH) == 0;
    }
    if (Engine.outputLength + count > OUTPUT_ROOM) { flushOutput(); }
    if (count > OUTPUT_ROOM) { writeBytesTo(1, from, count); return; }
    copyWords(Engine.output + Engine.outputLength, from, count);
    Engine.outputLength += count;
    if (Engine.isTerminal) {            // sur un écran, chaque ligne se voit aussitôt
        for (let i in 0..<count) { if (peek1(from + i) == 10) { flushOutput(); return; } }
    }
}

private method print(s: int, isLine: bool) {
    if (s != 0) { printBytes(s + 40, peek(s + 16)); }
    if (isLine) { printBytes(addressOf("\n") + 40, 1); }
}

// Affiche la fin du texte en construction.
private method printFrom(start: int, isLine: bool) {
    if (isLine) { addChar(10); }
    let count = Engine.textTop - start;
    Engine.textTop = start;
    printBytes(Engine.text + start, count);
}

private method showError(text: string) { writeBytesTo(2, addressOf(text) + 40, peek(addressOf(text) + 16)); }

// Sur la sortie d'erreur. Ce qui a déjà été affiché passe avant, pour que l'écran garde l'ordre du programme.
private method printError(s: int, isLine: bool) {
    flushOutput();
    let start = Engine.textTop;
    if (s != 0) { addText(s); }
    if (isLine) { addChar(10); }
    let count = Engine.textTop - start;
    Engine.textTop = start;
    writeBytesTo(2, Engine.text + start, count);
}

private let INPUT_ROOM = 65536;

// De nouveaux octets de l'entrée ; false s'il n'y en a plus.
private method(bool) fillInput() {
    if (Engine.input == 0) { Engine.input = mapPages(INPUT_ROOM); }
    while (true) {
        let count = system(0, 0, Engine.input, INPUT_ROOM);
        if (count == -4) { continue; }
        Engine.inputStart = 0;
        Engine.inputEnd = max(count, 0);
        return count > 0;
    }
}

private method(string?) takeLine() {
    flushOutput();                      // le message d'invite doit être visible avant d'attendre
    let start = Engine.textTop;
    var isFinished = false;
    var hasRead = false;
    while (!isFinished) {
        if (Engine.inputStart == Engine.inputEnd && !fillInput()) { break; }
        hasRead = true;
        var i = Engine.inputStart;
        while (i < Engine.inputEnd && peek1(Engine.input + i) != 10) { i++; }
        isFinished = i < Engine.inputEnd;
        addBytes(Engine.input + Engine.inputStart, i - Engine.inputStart);
        Engine.inputStart = if (isFinished) i + 1 else i;
    }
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
    let start = Engine.textTop;
    var left = size;
    while (left > 0) {
        if (Engine.inputStart == Engine.inputEnd && !fillInput()) { Engine.textTop = start; return null; }
        let count = min(left, Engine.inputEnd - Engine.inputStart);
        addBytes(Engine.input + Engine.inputStart, count);
        Engine.inputStart += count;
        left -= count;
    }
    let text = textFromBytes(Engine.text + start, size);
    Engine.textTop = start;
    return textAt(text);
}
