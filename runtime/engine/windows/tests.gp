// --- Un test à part, sous Windows ---------------------------------------------------------------------------
// Un programme ne peut pas s'y dédoubler. Il se lance donc lui-même une nouvelle fois, avec le rang du test dans l'environnement.

private method(int) rankName() { return wideOf(cText("GALLOP_TEST")); }

// Le rang du test que ce programme doit lancer, ou un nombre négatif s'il doit tous les lancer.
private method(int) wantedTest() {
    let name = rankName();
    let place = room() + SCRATCH;
    let size = askShort("GetEnvironmentVariableW", [name, place, 8]);
    askShort("SetEnvironmentVariableW", [name, 0]);         // un programme que lancerait ce test ne doit pas la recevoir
    dropWide(name);
    if (size == 0 || size >= 8) { return -1; }
    var rank = 0;
    for (let i in 0..<size) { rank = rank * 10 + peek2(place + i * 2) - 48; }
    return rank;
}

// Son code de fin, ou 128 + un numéro s'il s'est arrêté brusquement, comme sous Linux ; un nombre négatif s'il n'a pas pu être lancé.
private method(int) testApart(test: int, rank: int, run: int) {
    let name = rankName();
    let text = "${rank}";
    let value = wideOf(addressOf(text) + TEXT);
    askShort("SetEnvironmentVariableW", [name, value]);
    let path = take(65536);
    let size = askShort("GetModuleFileNameW", [0, path, 32767]);
    let line = wideOf(cText("test"));
    if (peek(common() + TIED) == 0) { poke(common() + TIED, 1); }       // arrêter les tests arrête celui qui est en cours
    let code = if (size > 0 && size < 32767) startProgram(path, line) else -1;
    askShort("SetEnvironmentVariableW", [name, 0]);
    dropWide(line);
    give(path, 65536);
    dropWide(value);
    dropWide(name);
    return code;
}
