// Tient un programme que l'on suit pas à pas, comme compiler/tracer.gp, qu'il remplace dans gallop.exe : les méthodes ont les mêmes noms et font la même
// chose. Seul celui qui a lancé un programme pour le suivre peut le faire, et du même fil.
//
// Windows raconte ce qui arrive au programme, une chose à la fois, et tous ses fils attendent qu'on lui réponde (« held »). On peut aussi arrêter
// ses fils sans qu'il ne soit rien arrivé (« isAsleep »).
//
// Les méthodes de ce bloc sont celles du moteur, voir runtime/engine/windows/system.gp.
import tracing;

extern "machine" {
    private method(int) ask(name: string, args: int[]);
    private method(int) askShort(name: string, args: int[]);
    private method(int) calledByWindows(name: string);
    private method(int) addressOf(text: string);
    private method(int) peek(at: int);
    private method(int) peek4(at: int);
    private method(int) peek1(at: int);
    private method poke(at: int, value: int);
    private method poke4(at: int, value: int);
    private method poke2(at: int, value: int);
    private method poke1(at: int, value: int);
    private method fillBytes(at: int, value: int, count: int);
}

private let ROOM = 65536;           // de quoi échanger avec Windows
private let PAGE = 4096;
private let TEXT = 24;              // où commencent les octets d'un texte, et leur nombre : voir runtime/engine/texts.gp
private let LENGTH = 16;
private let PROGRAM = 0x400000;     // là où est chargé un programme de Gallop : voir m_pe.gp

// Où est quoi dans la place réservée : ce qui vient d'arriver, puis les registres d'un fil, puis ce qui s'échange.
private let NEWS = 0;
private let STATE = 512;
private let BYTES = 4096;

// Ce qui peut arriver.
private let FAULT = 1;
private let NEW_THREAD = 2;
private let NEW_PROGRAM = 3;
private let LOST_THREAD = 4;
private let ENDED = 5;
private let NEW_LIBRARY = 6;

private let AT_TRAP = 0x80000003;
private let AFTER_ONE = 0x80000004;         // l'instruction demandée est faite
private let IS_DEEP = 0xC00000FD;           // la pile est pleine

private let ACCEPT = 0x10002;               // la réponse à Windows : c'était pour nous
private let REFUSE = 0x80010001;            // au programme de s'en occuper

// Où sont les registres dans ce que donne Windows, dans l'ordre de tracing.gp ; -1 pour ceux qui ne servent pas.
private let PLACES = [0xF0, 0xE8, 0xE0, 0xD8, 0xA0, 0x90, 0xD0, 0xC8, 0xC0, 0xB8, 0x78, 0x80, 0x88, 0xA8, 0xB0, -1, 0xF8, -1, -1, 0x98, -1, -1, -1, -1, -1, -1, -1];
private let NEXT = 0xF8;
private let FLAGS = 0x44;

private method(int) pages(size: int) { return ask("VirtualAlloc", [0, size, 0x3000, 4]); }
private method leavePages(at: int) { ask("VirtualFree", [at, 0, 0x8000]); }

// Ces mots sur une seule ligne, comme Windows les donne à un programme : chacun entre guillemets, et ceux qu'il contient précédés de « \ ».
private method(string) lineOf(words: string[]) {
    return words.map(w => {
        var line = "\"";
        var slashes = 0;            // ils ne comptent double que devant un guillemet
        for (let c in w) {
            if (c == '\\') { slashes++; line += "\\"; continue; }
            if (c == '"') { for (let i in 0..slashes) { line += "\\"; } }
            slashes = 0;
            line += "${c}";
        }
        for (let i in 0..<slashes) { line += "\\"; }
        return line + "\"";
    }).join(" ");
}

class Tracer {
    private let room: int;
    private var program: int = 0;           // de quoi le désigner ; 0 s'il n'est pas lancé, ou terminé
    private var end: int = 0;               // où il finit : au-delà, ce sont les bibliothèques
    private let kept: int[int] = [];        // ce que cache chaque point d'arrêt, par adresse
    private let known: bool[int] = [];      // partout où il y en a eu un : un fil a pu y arriver juste avant qu'on le retire
    private let handles: int[int] = [];     // de quoi désigner chaque fil
    private var count: int = 0;
    let threads: Thread[] = [];

    private var isHeld: bool = false;       // Windows attend notre réponse
    private var isFresh: bool = false;      // on n'a pas encore regardé ce qui est arrivé
    private var answer: int = ACCEPT;
    private var isAsleep: bool = false;

    constructor() { room = pages(ROOM); }

    // --- Lancer et arrêter ---

    // Lance ce programme, arrêté avant sa première instruction ; false s'il ne se lance pas.
    method(bool) launch(exe: string, args: string[]) {
        // Sinon, Windows surveillerait la mémoire des bibliothèques, et le programme serait bien plus lent que sans nous.
        let wide = pages(ROOM * 2);
        widen("_NO_DEBUG_HEAP", wide);
        widen("1", wide + 1024);
        askShort("SetEnvironmentVariableW", [wide, wide + 1024]);
        widen(lineOf([exe] + args), wide);
        let about = room + BYTES;           // 104 octets sur la façon de le lancer, puis 24 sur ce qui a été lancé
        fillBytes(about, 0, 136);
        poke4(about, 104);
        poke4(about + 60, 0x100);           // il lit et écrit là où nous lisons et écrivons
        for (let i, file in [-10, -11, -12]) {
            let handle = ask("GetStdHandle", [file]);
            askShort("SetHandleInformation", [handle, 1, 1]);
            poke(about + 80 + i * 8, handle);
        }
        // Ctrl-C s'adresse au programme, pas à celui qui le suit.
        askShort("SetConsoleCtrlHandler", [calledByWindows("ignoreStop"), 1]);
        let flags = 2 | (if (askShort("GetConsoleCP", []) == 0) 0x08000000 else 0);
        let isStarted = askShort("CreateProcessW", [0, wide, 0, 0, 1, flags, 0, 0, about, about + 104]) != 0;
        leavePages(wide);
        if (!isStarted) { return false; }
        askShort("CloseHandle", [peek(about + 104)]);
        askShort("CloseHandle", [peek(about + 112)]);
        // Windows charge ses bibliothèques, puis l'arrête une première fois.
        while (await(-1)) {
            let kind = peek4(room + NEWS);
            if (kind == ENDED) { release(); return false; }
            isFresh = false;
            if (kind == FAULT) { break; }
            learn(kind);
            release();
        }
        let header = PROGRAM + (number(PROGRAM + 0x3C) & 0xFFFFFFFF);
        end = PROGRAM + (number(header + 0x50) & 0xFFFFFFFF);
        halt();
        return true;
    }

    method kill() {
        if (program == 0) { return; }
        askShort("TerminateProcess", [program, 137]);
        if (isAsleep) { wake(null); }
        if (isHeld) { release(); }
        while (program != 0 && await(5000)) {
            if (peek4(room + NEWS) == ENDED) { program = 0; } else { learn(peek4(room + NEWS)); }
            release();
        }
        program = 0;
        threads.clear();
    }

    // --- Ce que raconte Windows ---

    // Attend au plus ces millisecondes, ou sans fin si -1, qu'il arrive quelque chose.
    private method(bool) await(time: int) {
        if (askShort("WaitForDebugEvent", [room + NEWS, time]) == 0) { return false; }
        isHeld = true;
        isFresh = true;
        answer = ACCEPT;
        return true;
    }

    private method release() {
        isHeld = false;
        isFresh = false;
        askShort("ContinueDebugEvent", [peek4(room + NEWS + 4), peek4(room + NEWS + 8), answer]);
    }

    // Retient ce qui change parmi les fils et les bibliothèques.
    private method learn(kind: int) {
        let about = room + NEWS + 16;
        let id = peek4(room + NEWS + 8);
        match (kind) {
            NEW_PROGRAM => {
                program = peek(about + 8);
                askShort("CloseHandle", [peek(about)]);
                addThread(id, peek(about + 16));
            }
            NEW_THREAD => addThread(id, peek(about));
            LOST_THREAD => {
                if (let t = threads.find(t => t.id == id)) { threads.removeAt(threads.indexOf(t)!); }
                handles.remove(id);
            }
            NEW_LIBRARY => { if (peek(about) != 0) { askShort("CloseHandle", [peek(about)]); } }
            else => {}
        }
    }

    private method addThread(id: int, handle: int) {
        threads.push(Thread { id: id, rank: count });
        count++;
        handles[id] = handle;
        if (walker != 0) { askShort("SuspendThread", [handle]); }
    }

    // --- Mémoire et registres ---

    // Les octets rangés là ; moins que demandé si la mémoire du programme s'arrête avant.
    method(int[]) read(at: int, count: int) {
        let found: int[] = [];
        while (found.length < count) {
            let from = at + found.length;
            var size = min(count - found.length, ROOM - BYTES);
            if (!copy(from, size)) {
                size = min(size, PAGE - (from & PAGE - 1));         // tout ou rien : on s'arrête à la dernière page lisible
                if (!copy(from, size)) { break; }
            }
            for (let i in 0..<size) { found.push(peek1(room + BYTES + i)); }
        }
        return found;
    }
    private method(bool) copy(at: int, size: int) { return askShort("ReadProcessMemory", [program, at, room + BYTES, size, 0]) != 0; }
    // Un nombre de 8 octets ; 0 si cette adresse n'existe pas.
    method(int) number(at: int) { return if (copy(at, 8)) peek(room + BYTES) else 0; }
    method(bool) isReadable(at: int) { return copy(at, 1); }

    private method writeCode(at: int, value: int) {
        poke1(room + BYTES, value);
        askShort("WriteProcessMemory", [program, at, room + BYTES, 1, 0]);
        askShort("FlushInstructionCache", [program, at, 1]);
    }

    // Tous les registres de ce fil sont alors dans room, à partir de STATE.
    private method loadState(t: Thread) {
        poke4(room + STATE + 0x30, 0x100003);
        askShort("GetThreadContext", [handles[t.id] ?? 0, room + STATE]);
    }
    private method saveState(t: Thread) { askShort("SetThreadContext", [handles[t.id] ?? 0, room + STATE]); }

    private method readRegisters(t: Thread) {
        loadState(t);
        t.registers = PLACES.map(p => if (p < 0) 0 else peek(room + STATE + p)).copy();
    }
    private method moveTo(t: Thread, at: int) {
        loadState(t);
        poke(room + STATE + NEXT, at);
        saveState(t);
        if (t.registers.length > 0) { t.registers[registerNext()] = at; }
    }

    // --- Points d'arrêt ---

    // Le programme s'arrêtera à ces adresses, et seulement là. Il doit être arrêté.
    method stopAt(wanted: int[]) {
        let isWanted: bool[int] = [];
        for (let at in wanted) { isWanted[at] = true; }
        for (let at in kept.keys()) {
            if (isWanted.contains(at)) { continue; }
            writeCode(at, kept[at]!);
            kept.remove(at);
        }
        for (let at in wanted) {
            if (kept.contains(at) || !copy(at, 1)) { continue; }
            kept[at] = peek1(room + BYTES);
            known[at] = true;
            writeCode(at, trap());
        }
    }

    // --- Avancer ---

    // Relance tous les fils.
    method resume() {
        for (let t in threads.copy()) { if (t.hasSeen && !isFresh && kept.contains(t.at())) { pass(t); } }
        for (let t in threads) { t.isStopped = false; t.hasSeen = false; t.signal = 0; }
        if (isAsleep) { wake(null); }
        if (isHeld && !isFresh) { release(); }
    }

    private method wake(except: Thread?) {
        isAsleep = false;
        for (let t in threads) { if (t != except) { askShort("ResumeThread", [handles[t.id] ?? 0]); } }
    }

    private var walker: int = 0;            // le seul fil qui avance, s'il n'y en a qu'un

    // Exécute l'instruction que cache un point d'arrêt, pendant que les autres fils attendent.
    private method pass(t: Thread) {
        let at = t.at();
        if (isAsleep) { askShort("ResumeThread", [handles[t.id] ?? 0]); isAsleep = false; }
        else { for (let o in threads) { if (o != t) { askShort("SuspendThread", [handles[o.id] ?? 0]); } } }
        walker = t.id;
        writeCode(at, kept[at]!);
        loadState(t);
        poke4(room + STATE + FLAGS, peek4(room + STATE + FLAGS) | 0x100);       // s'arrêter après une instruction
        saveState(t);
        if (isHeld) { release(); }
        while (await(-1)) {
            let kind = peek4(room + NEWS);
            if (kind == ENDED) { break; }
            if (kind != FAULT) { learn(kind); release(); continue; }
            let isOurs = peek4(room + NEWS + 8) == t.id;
            if (isOurs && peek4(room + NEWS + 16) == AFTER_ONE) { isFresh = false; break; }
            if (isOurs) { break; }                              // cette instruction a fait une faute : next le dira
            if (!stepBack()) { answer = REFUSE; }               // un autre fil venait d'arriver ailleurs : il y reviendra
            release();
        }
        writeCode(at, trap());
        walker = 0;
        wake(t);
    }

    // Ce fil vient de rencontrer un point d'arrêt, qui n'est peut-être plus là : il recommencera à cet endroit. Faux si ce n'est pas l'un des nôtres.
    private method(bool) stepBack() {
        let at = peek(room + NEWS + 32);
        if (peek4(room + NEWS + 16) != AT_TRAP || !known.contains(at)) { return false; }
        if (let t = threads.find(t => t.id == peek4(room + NEWS + 8))) { moveTo(t, at); }
        return true;
    }

    // Arrête tous les fils encore en route.
    method halt() {
        if (!isHeld && !isAsleep) {
            isAsleep = true;
            for (let t in threads) { askShort("SuspendThread", [handles[t.id] ?? 0]); }
        }
        for (let t in threads) { if (!t.isStopped) { t.isStopped = true; readRegisters(t); } }
    }

    // Ce qui est arrivé de plus ancien, sans attendre.
    method(Event) next() {
        while (true) {
            if (!isFresh && (isHeld || !await(0))) { return Event.Nothing; }
            isFresh = false;
            let kind = peek4(room + NEWS);
            if (kind == ENDED) {
                let code = peek4(room + NEWS + 16);
                program = 0;
                threads.clear();
                release();
                return Event.Ended(match (code) {
                    0xC0000005, 0xC00000FD => 139;      // les mêmes que pour un programme que l'on ne suit pas
                    0xC000001D => 132;
                    0xC0000006 => 135;
                    0xC000008E, 0xC0000094, 0xC0000095 => 136;
                    0xC000013A => 130;
                    else => if (code >> 28 == 0xC) 134 else code & 0xFF;
                });
            }
            if (kind != FAULT) { learn(kind); release(); continue; }
            let fault = peek4(room + NEWS + 16);
            let at = peek(room + NEWS + 32);
            let t = threads.find(t => t.id == peek4(room + NEWS + 8));
            if (stepBack()) {
                if (t == null || !kept.contains(at)) { release(); continue; }
                readRegisters(t);
                t.isStopped = true;
                t.hasSeen = true;
                return Event.Broke(t);
            }
            if (fault is AT_TRAP or AFTER_ONE) { release(); continue; }
            answer = REFUSE;
            // Une bibliothèque fait parfois exprès une faute, qu'elle rattrape : seules comptent celles du programme, et celles que rien n'a rattrapées.
            let isOurs = at >= PROGRAM && at < end || fault == IS_DEEP || peek4(room + NEWS + 168) == 0;
            let signal = match (fault) { 0xC0000005, 0xC00000FD => 11; 0xC000001D => 4; 0xC0000006 => 7; 0xC0000094, 0xC0000095 => 8; 0xC0000374 => 6; else => 0; };
            if (t == null || !isOurs || signal == 0) { release(); continue; }
            readRegisters(t);
            t.isStopped = true;
            return Event.Crashed(t, signal);
        }
    }

    // --- L'éditeur ---

    // Rejoint l'éditeur, qui attend sur ce port de cet ordinateur ; -1 si c'est impossible.
    method(int) open(port: int) {
        askShort("ws2_32.WSAStartup", [0x202, room + BYTES]);
        let editor = ask("ws2_32.socket", [2, 1, 6]);
        poke(room, 2 | (port & 255) << 24 | (port >> 8 & 255) << 16 | 0x0100007F << 32);       // 127.0.0.1
        poke(room + 8, 0);
        if (editor < 0 || askShort("ws2_32.connect", [editor, room, 16]) != 0) { return -1; }
        poke4(room, 1);
        askShort("ws2_32.setsockopt", [editor, 6, 1, room, 4]);         // chaque message part tout de suite, aussi court soit-il
        return editor;
    }

    // Attend que l'éditeur écrive, ou qu'il arrive quelque chose au programme. Est-ce l'éditeur ? Si le programme est arrêté ou terminé, n'attend qu'une
    // seconde. Windows ne sait pas attendre les deux ensemble : on regarde l'un, puis l'autre.
    method(bool) wait(editor: int) {
        if (program == 0 || isAsleep || isHeld && !isFresh) { return hasWritten(editor, 1); }
        while (!hasWritten(editor, 0)) { if (isFresh || await(10)) { return false; } }
        return true;
    }
    private method(bool) hasWritten(editor: int, seconds: int) {
        let about = room + BYTES;
        poke(about, 1);
        poke(about + 8, editor);
        poke(about + 16, seconds);
        return askShort("ws2_32.select", [0, about, 0, 0, about + 16]) > 0;
    }

    // Ce que l'éditeur vient d'écrire ; rien s'il est parti.
    method(int[]) receive(editor: int) {
        let got = askShort("ws2_32.recv", [editor, room + BYTES, ROOM - BYTES, 0]);
        let bytes: int[] = [];
        for (let i in 0..<max(got, 0)) { bytes.push(peek1(room + BYTES + i)); }
        return bytes;
    }
    method send(editor: int, text: string) {
        var at = addressOf(text) + TEXT;
        let end = at + peek4(addressOf(text) + LENGTH);
        while (at < end) {
            let done = askShort("ws2_32.send", [editor, at, end - at, 0]);
            if (done <= 0) { return; }
            at += done;
        }
    }
}

// Écrit là ce texte par groupes de 16 bits, comme les veut Windows.
private method widen(text: string, to: int) {
    let object = addressOf(text);
    let count = askShort("MultiByteToWideChar", [65001, 0, object + TEXT, peek4(object + LENGTH), to, ROOM - 1]);
    poke2(to + count * 2, 0);
}

test "écrit une ligne que Windows sait découper" {
    check(lineOf(["C:/a b/x.exe", "", "é \"où\"", "c:\\", "a\\\"b"]) == "\"C:/a b/x.exe\" \"\" \"é \\\"où\\\"\" \"c:\\\\\" \"a\\\\\\\"b\"");
}
