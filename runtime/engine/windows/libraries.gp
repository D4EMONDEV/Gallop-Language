// --- Bibliothèques déjà compilées, sous Windows --------------------------------------------------------------------
// extern "libSDL3.so.0" or "SDL3.dll" { ... } : le programme les charge en démarrant. Windows les cherche à côté du programme, puis parmi les siennes.

private method(int) loadLibrary(name: string, where: string) {
    let wide = wideOf(addressOf(name) + TEXT);
    let library = ask("LoadLibraryW", [wide]);
    if (library != 0) { dropWide(wide); return library; }
    let error = lastError();
    let isThere = ask("LoadLibraryExW", [wide, 0, 2]) != 0;         // sans charger celles dont elle se sert
    let why = match (error) {
        126 => if (isThere) "Je n'arrive pas à charger « ${name} ».\nPourquoi : il lui faut une autre DLL, que je ne trouve pas."
            else "Je ne trouve pas « ${name} ».\nSolution : mets ce fichier dans le même dossier que le programme.";
        193 => "« ${name} » n'est pas faite pour ce programme.\nPourquoi : il lui faut une DLL de 64 bits, pour un processeur x86-64.";
        else => "Je n'arrive pas à charger « ${name} ».\nPourquoi : Windows a répondu par l'erreur ${error}.";
    };
    panic(why, where);
    return 0;
}

private method(int) findSymbol(library: int, file: string, name: string, where: string) {
    let at = ask("GetProcAddress", [library, addressOf(name) + TEXT]);
    if (at == 0) { panic("La bibliothèque « ${file} » de cet ordinateur ne contient pas « ${name} ».", where); }
    return at;
}
