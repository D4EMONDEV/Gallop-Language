// --- Trouver l'adresse d'un nom, sous Windows ------------------------------------------------------------------
// Windows sait déjà le faire : son fichier « hosts », ses serveurs de noms, et les appareils du réseau local.

private method(string) zoneName(zone: int) { return "${zone}"; }
private method(int?) zoneOf(name: string) { return wholeNumber(name, 10, 9); }

private method(Place[]) knownPlaces(name: string) {
    return if (name == "localhost" || name.endsWith(".localhost")) [Place { isV6: false, bytes: [127, 0, 0, 1] }, parsePlace("::1")!] else [];
}

// Les adresses de ce nom : aucune s'il n'existe pas, null si personne n'a su répondre.
private method(Place[]?) askNames(name: string) {
    startSockets();
    let wide = wideOf(addressOf(name) + 40);
    let about = take(56);                   // ce que l'on cherche : des adresses pour une connexion, de n'importe quelle sorte
    fillBytes(about, 0, 56);
    poke4(about + 8, 1);
    flushOutput();
    var error = 11002;
    if (pauseTask() != -2) {
        error = askShort("ws2_32.GetAddrInfoW", [wide, 0, about, about + 48]);
        resumeTask();
    }
    dropWide(wide);
    let found: Place[] = [];
    if (error == 0) {
        var at = peek(about + 48);
        while (at != 0) {
            let family = peek4(at + 4);
            if (family == 2 || family == V6_FAMILY) {
                let place = placeAt(peek(at + 32));
                if (!found.contains(place)) { found.push(place); }
            }
            at = peek(at + 40);
        }
        ask("ws2_32.FreeAddrInfoW", [peek(about + 48)]);
    }
    give(about, 56);
    return if (error == 0 || error == 11001 || error == 11004) found else null;
}
