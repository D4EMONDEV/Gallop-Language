// Ce que l'installateur demande à Windows, et que Gallop ne propose pas aux autres programmes : la base des réglages, surtout.
// Les méthodes de ce bloc sont celles du moteur, voir runtime/engine/windows/system.gp.
extern "machine" {
    private method(int) ask(name: string, args: int[]);
    private method(int) askShort(name: string, args: int[]);
    private method(int) addressOf(text: string);
    private method(int) peek(at: int);
    private method(int) peek1(at: int);
    private method(int) peek4(at: int);
    private method poke(at: int, value: int);
    private method poke4(at: int, value: int);
}

exception SetupError { message: string; }

// --- La mémoire que l'on partage avec lui ---

private let ZONE = 0x40000;             // bien plus que la plus longue des variables de Windows, 32 767 lettres

private class Room {
    private let start: int = ask("VirtualAlloc", [0, 4 * ZONE, 0x3000, 4]);
    destructor() { ask("VirtualFree", [start, 0, 0x8000]); }

    method(int) zone(i: int) { return start + i * ZONE; }

    // Écrit là ce texte par groupes de 16 bits, suivi d'un zéro. Renvoie leur nombre, sans ce zéro.
    method(int) widen(i: int, text: string) {
        let object = addressOf(text);
        let count = askShort("MultiByteToWideChar", [65001, 0, object + 24, peek4(object + 16), zone(i), ZONE / 2 - 2]);
        if (count == 0 && text != "") { throw SetupError { message: "un texte trop long pour Windows : ${text.substring(0, 60)}..." }; }
        poke4(zone(i) + count * 2, 0);
        return count;
    }
    method(int) wide(i: int, text: string) { widen(i, text); return zone(i); }

    // Le texte de `count` groupes de 16 bits écrits là. La zone 3 sert à le traduire.
    method(string) read(at: int, count: int) {
        let size = askShort("WideCharToMultiByte", [65001, 0, at, count, zone(3), ZONE, 0, 0]);
        let bytes: int[] = [];
        for (let i in 0..<size) { bytes.push(peek1(zone(3) + i)); }
        return bytes.toText() ?? throw SetupError { message: "Windows a répondu par un texte illisible" };
    }
}

// --- La base des réglages ---

private let USER = -0x7FFFFFFF;         // la partie de celui qui lance ce programme : aucun droit particulier n'est nécessaire
private let READ = 0x20019;
private let WRITE = 0x20006;
private let ABSENT = 2;
let PLAIN = 1;                          // un texte ordinaire
let WITH_NAMES = 2;                     // un texte où %USERPROFILE% et ses pareils seront remplacés

struct Setting { text: string; kind: int = PLAIN; }

// La valeur de ce réglage, ou null s'il n'existe pas. Ne pas avoir pu le lire est autre chose : l'écrire effacerait ce qu'il contient.
method(Setting?) readSetting(key: string, name: string) {
    let room = Room { };
    let refused = SetupError { message: "Windows ne laisse pas lire le réglage « ${name} »" };
    let found = askShort("advapi32.RegOpenKeyExW", [USER, room.wide(0, key), 0, READ, room.zone(2)]);
    if (found == ABSENT) { return null; }
    if (found != 0) { throw refused; }
    let handle = peek(room.zone(2));
    let about = room.zone(2) + 16;      // le genre de texte, puis sa taille en octets
    poke4(about, 0);
    poke4(about + 4, ZONE);
    let answer = askShort("advapi32.RegQueryValueExW", [handle, room.wide(1, name), 0, about, room.zone(0), about + 4]);
    askShort("advapi32.RegCloseKey", [handle]);
    if (answer == ABSENT) { return null; }
    let kind = peek4(about);
    if (answer != 0 || kind != PLAIN && kind != WITH_NAMES) { throw refused; }
    var count = peek4(about + 4) / 2;
    if (count > 0 && peek1(room.zone(0) + count * 2 - 2) == 0 && peek1(room.zone(0) + count * 2 - 1) == 0) { count--; }      // le zéro de la fin
    return Setting { text: room.read(room.zone(0), count), kind: kind };
}

method writeSetting(key: string, name: string, value: Setting) {
    let room = Room { };
    let size = room.widen(0, value.text) * 2 + 2;
    store(room, key, name, value.kind, size);
}
method writeNumber(key: string, name: string, value: int) {
    let room = Room { };
    poke4(room.zone(0), value);
    store(room, key, name, 4, 4);
}

// Enregistre ce qui est au début de la zone 0.
private method store(room: Room, key: string, name: string, kind: int, size: int) {
    let handle = room.zone(2);
    var problem = askShort("advapi32.RegCreateKeyExW", [USER, room.wide(1, key), 0, 0, 0, WRITE, 0, handle, 0]);
    if (problem == 0) {
        problem = askShort("advapi32.RegSetValueExW", [peek(handle), room.wide(1, name), 0, kind, room.zone(0), size]);
        askShort("advapi32.RegCloseKey", [peek(handle)]);
    }
    if (problem != 0) { throw SetupError { message: "Windows refuse de changer le réglage « ${name} » (erreur ${problem})" }; }
}

method eraseSetting(key: string, name: string) {
    let room = Room { };
    if (askShort("advapi32.RegOpenKeyExW", [USER, room.wide(0, key), 0, WRITE, room.zone(2)]) != 0) { return; }
    let handle = peek(room.zone(2));
    askShort("advapi32.RegDeleteValueW", [handle, room.wide(1, name)]);
    askShort("advapi32.RegCloseKey", [handle]);
}
method eraseSettings(key: string) { let room = Room { }; askShort("advapi32.RegDeleteKeyW", [USER, room.wide(0, key)]); }

// Prévient les programmes ouverts qu'une variable a changé : les prochains terminaux la connaîtront, sans redémarrer.
method tellPrograms() {
    let room = Room { };
    ask("user32.SendMessageTimeoutW", [0xFFFF, 0x1A, 0, room.wide(0, "Environment"), 2, 3000, room.zone(2)]);
}

// --- Ce programme, et les autres ---

method(string) programPath() {
    let room = Room { };
    return room.read(room.zone(0), askShort("GetModuleFileNameW", [0, room.zone(0), 32767])).replace("\\", "/");
}

// Quelqu'un peut-il répondre à une question ?
method(bool) hasKeyboard() {
    let room = Room { };
    return askShort("GetConsoleMode", [ask("GetStdHandle", [-10]), room.zone(0)]) != 0;
}

// Windows refuse d'effacer le dossier où se trouve un programme.
method leaveFolder(folder: string) { let room = Room { }; askShort("SetCurrentDirectoryW", [room.wide(0, folder)]); }

// Lance ce programme, et range tout ce qu'il affiche dans ce fichier. null s'il est introuvable.
method(int?) runInto(output: string, program: string, args: string[]) {
    let room = Room { };
    sleep(0.0);                         // ce qui attend encore d'être affiché ne doit pas y aller
    let before = [-10, -11, -12].map(n => ask("GetStdHandle", [n]));
    let input = ask("CreateFileW", [room.wide(0, "NUL"), 0x80000000, 3, 0, 3, 0, 0]);
    let file = ask("CreateFileW", [room.wide(0, output), 0x40000000, 3, 0, 2, 0x80, 0]);
    for (let n, handle in [input, file, file]) { askShort("SetStdHandle", [-10 - n, handle]); }
    let code = runProgram(program, args);
    for (let n, handle in before) { askShort("SetStdHandle", [-10 - n, handle]); }
    for (let handle in [input, file]) { askShort("CloseHandle", [handle]); }
    return code;
}
