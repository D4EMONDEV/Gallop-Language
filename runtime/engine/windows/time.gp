// --- L'heure, sous Windows ----------------------------------------------------------------------------------

private method(double) seconds() {
    let at = room() + SCRATCH;
    askShort("QueryPerformanceFrequency", [at + 8]);
    askShort("QueryPerformanceCounter", [at]);      // une horloge que personne ne remet à l'heure
    let unit = peek(at + 8);
    return double(peek(at) / unit) + double(peek(at) % unit) / double(unit);
}

// L'heure de l'ordinateur : année, mois, jour, heure, minute, seconde, et jour de la semaine, de 1 (lundi) à 7.
private method currentDate(to: int) {
    let at = room() + SCRATCH;
    ask("GetLocalTime", [at]);
    for (let i, from in [0, 2, 6, 8, 10, 12]) { poke(to + i * 8, peek2(at + from)); }
    let day = peek2(at + 4);
    poke(to + 48, if (day == 0) 7 else day);
}

// Quand ce fichier a changé. Faux s'il n'existe pas.
private method(bool) dateOfFile(path: int, to: int) {
    if (stateOf(pathOf(path)) == NO_FILE) { return false; }
    let since = peek4(room() + STATE + 20) & 0xFFFFFFFF | peek4(room() + STATE + 24) << 32;     // en dix-millionièmes de seconde depuis 1601
    let changed = since / 10_000_000 - 11_644_473_600;
    fillDate(to, changed + zoneShift(changed));
    return true;
}

// Lui donne cette date, écrite en secondes depuis 1970 à l'heure d'ici. Windows n'en connaît pas avant 1601.
private method(bool) dateFile(path: int, local: int) {
    let time = instantOf(local) + 11_644_473_600;
    if (time <= 0 || time > 900_000_000_000) { return false; }
    let file = openNamed(pathOf(path), 0x100, 3, ANY_KIND);
    if (file < 0) { return false; }
    poke(room() + SCRATCH, time * 10_000_000);
    let isDone = askShort("SetFileTime", [file, 0, 0, room() + SCRATCH]) != 0;
    closeFile(file);
    return isDone;
}

// Le décalage avec l'heure universelle, en secondes, à cet instant ; 0 pour une année que Windows ne connaît pas, avant 1601.
private method(int) zoneShift(now: int) {
    let at = room() + SCRATCH;              // en dix-millionièmes de seconde depuis 1601, puis la même chose par année, mois, jour...
    let start = (now + 11_644_473_600) * 10_000_000;
    if (now < -11_644_473_600 || now > 900_000_000_000) { return 0; }
    poke(at, start);
    if (askShort("FileTimeToSystemTime", [at, at + 8]) == 0) { return 0; }
    if (askShort("SystemTimeToTzSpecificLocalTime", [0, at + 8, at + 24]) == 0) { return 0; }
    if (askShort("SystemTimeToFileTime", [at + 24, at + 40]) == 0) { return 0; }
    return (peek(at + 40) - start) / 10_000_000;
}
