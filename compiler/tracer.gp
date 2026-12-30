// Tient un programme que l'on suit pas à pas, avec « ptrace », l'appel de Linux dont se sert tout débogueur : il l'arrête, lit sa mémoire et ses
// registres, et le relance. Ce fichier ne sait rien de Gallop : debugger.gp dit ce que veulent dire ces adresses.
//
// Un point d'arrêt remplace le début d'une instruction du programme par une autre, qui s'arrête (TRAP). Pour repartir de là, on la remet, on
// avance d'une seule instruction, et on la remplace de nouveau. Pendant ce temps, tous les fils du programme sont arrêtés.
//
// Le compilateur ne parle lui-même à Linux que dans ce fichier : les méthodes de ce bloc sont celles du moteur, voir runtime/engine/machine.gp.
import tracing;

extern "machine" {
    private method(int) peek(at: int);
    private method(int) peek4(at: int);
    private method(int) peek1(at: int);
    private method poke(at: int, value: int);
    private method poke4(at: int, value: int);
    private method poke2(at: int, value: int);
    private method poke1(at: int, value: int);
    private method fillBytes(at: int, value: int, count: int);
    private method(int) system(number: int, a: int, b: int, c: int);
    private method(int) systemLong(number: int, a: int, b: int, c: int, d: int, e: int, f: int);
    private method(int) addressOf(text: string);
}

private let ROOM = 65536;           // de quoi échanger avec Linux
private let TEXT = 24;              // où commencent les octets d'un texte, et leur nombre : voir runtime/engine/texts.gp
private let LENGTH = 16;
private let INTERRUPTED = -4;
private let EVERY_THREAD = 0x40000000;

let SIGNAL_STOP = 19;
let SIGNAL_TRAP = 5;

private let HERE = -100;            // un chemin qui part du dossier du programme
private let ALL_REGISTERS = 1;      // ceux que l'on demande

private method(int) pages(size: int) { return systemLong(callPages(), 0, size, 3, 0x22, -1, 0); }
private method(int) lengthOf(text: string) { return peek4(addressOf(text) + LENGTH); }

// Un des fils du programme.
class Thread {
    let id: int;
    let rank: int;                  // dans l'ordre où ils sont apparus : 0 est le programme principal
    var registers: int[] = [];      // connus seulement s'il est arrêté
    var isStopped: bool = false;
    var isHalting: bool = false;    // on lui a demandé de s'arrêter, et il ne l'a pas encore fait
    var signal: int = 0;            // à lui transmettre en le relançant
    var hasSeen: bool = false;      // on sait déjà qu'il est sur ce point d'arrêt : en le relançant, il ne doit pas y être arrêté de nouveau

    method(int) at() { return registers[registerNext()]; }
    method(int) stack() { return registers[registerStack()]; }
}

enum Event {
    Nothing,                        // rien de neuf
    Broke(thread: Thread),          // un fil est arrivé sur un point d'arrêt
    Crashed(thread: Thread, signal: int),
    Ended(code: int),
}

class Tracer {
    private let room: int;
    private var signals: int = -1;          // ce qui prévient qu'un fil s'est arrêté
    private var memory: int = -1;
    private let kept: int[int] = [];        // ce que cache chaque point d'arrêt, par adresse
    var program: int = 0;
    let threads: Thread[] = [];
    private var count: int = 0;

    constructor() { room = pages(ROOM); }

    // --- Lancer et arrêter ---

    // Lance ce programme, arrêté avant sa première instruction ; false s'il ne se lance pas.
    method(bool) launch(exe: string, args: string[]) {
        let environment = readBytes("/proc/self/environ") ?? [];
        let words = [exe] + args;
        let size = words.map(w => lengthOf(w) + 1).sum() + environment.length + (words.length + environment.filter(b => b == 0).length + 4) * 8;
        let list = pages(size + 8);
        var next = list;                        // les adresses des mots, puis celles des réglages, puis tous leurs octets
        var bytes = list + (words.length + environment.filter(b => b == 0).length + 3) * 8;
        for (let w in words) {
            poke(next, bytes);
            next += 8;
            for (let i in 0..<lengthOf(w)) { poke1(bytes, peek1(addressOf(w) + TEXT + i)); bytes++; }
            bytes++;
        }
        next += 8;
        let settings = next;
        var isNew = true;
        for (let b in environment) {
            if (isNew) { poke(next, bytes); next += 8; }
            poke1(bytes, b);
            bytes++;
            isNew = b == 0;
        }

        // Linux range « un fil s'est arrêté » dans un fichier, que l'on peut attendre en même temps que l'éditeur.
        poke(room, 1 << 16);
        systemLong(callHoldSignals(), 0, room, 0, 8, 0, 0);
        signals = systemLong(callSignalFile(), -1, room, 8, 0x80800, 0, 0);
        // Ctrl-C s'adresse au programme, pas à celui qui le suit.
        for (let s in [2, 3]) { setSignal(s, 1); }
        program = systemLong(callClone(), 17, 0, 0, 0, 0, 0);
        if (program == 0) {
            poke(room, 1 << 16);
            systemLong(callHoldSignals(), 1, room, 0, 8, 0, 0);
            for (let s in [2, 3]) { setSignal(s, 0); }
            trace(0, 0, 0, 0);
            system(callRun(), peek(list), list, settings);
            system(callQuit(), 127, 0, 0);
        }
        system(callReturnPages(), list, size + 8, 0);
        if (program < 0 || waitFor(program) < 0 || (peek4(room) & 127) != 127) { return false; }
        trace(0x4200, program, 0, 0x100008);       // suit aussi les fils qu'il lance ; et si nous disparaissons, lui aussi
        memory = openFile("/proc/${program}/mem", 0x80002);
        let main = addThread(program);
        main.isStopped = true;
        readRegisters(main);
        return memory >= 0;
    }

    private method setSignal(signal: int, handler: int) {
        fillBytes(room + 64, 0, 32);
        poke(room + 64, handler);
        systemLong(callSignal(), signal, room + 64, 0, 8, 0, 0);
    }

    // `what` et `data` : une adresse, ou un nombre, selon la demande.
    private method(int) trace(request: int, id: int, what: int, data: int) { return systemLong(callTrace(), request, id, what, data, 0, 0); }

    private method(int) openFile(path: string, how: int) { return systemLong(callOpen(), HERE, addressOf(path + "\0") + TEXT, how, 0, 0, 0); }

    // Attend que ce fil s'arrête ; ce qui lui est arrivé se lit ensuite dans room.
    private method(int) waitFor(id: int) {
        while (true) {
            let found = systemLong(callWait(), id, room, EVERY_THREAD, 0, 0, 0);
            if (found != INTERRUPTED) { return found; }
        }
    }

    private method(Thread) addThread(id: int) {
        let t = Thread { id: id, rank: count };
        count++;
        threads.push(t);
        return t;
    }

    method kill() {
        if (program <= 0) { return; }
        system(callKill(), program, 9, 0);
        while (waitFor(-1) > 0) {}
        program = 0;
        threads.clear();
    }

    // --- Mémoire et registres ---

    // Les octets rangés là ; moins que demandé si la mémoire du programme s'arrête avant.
    method(int[]) read(at: int, count: int) {
        let found: int[] = [];
        while (found.length < count) {
            let got = systemLong(callReadAt(), memory, room, min(count - found.length, ROOM), at + found.length, 0, 0);
            if (got <= 0) { break; }
            for (let i in 0..<got) { found.push(peek1(room + i)); }
        }
        return found;
    }
    // Un nombre de 8 octets ; 0 si cette adresse n'existe pas.
    method(int) number(at: int) { return if (systemLong(callReadAt(), memory, room, 8, at, 0, 0) == 8) peek(room) else 0; }
    method(bool) isReadable(at: int) { return systemLong(callReadAt(), memory, room, 1, at, 0, 0) == 1; }

    // Autant d'octets que l'instruction d'un point d'arrêt.
    private method(int) codeAt(at: int) {
        poke(room, 0);
        systemLong(callReadAt(), memory, room, trapSize(), at, 0, 0);
        return peek(room);
    }
    private method writeCode(at: int, value: int) {
        poke(room, value);
        systemLong(callWriteAt(), memory, room, trapSize(), at, 0, 0);
    }

    // Tous les registres sont alors dans room, à partir de 64.
    private method exchangeRegisters(request: int, t: Thread) {
        poke(room, room + 64);
        poke(room + 8, registers() * 8);
        trace(request, t.id, ALL_REGISTERS, room);
    }
    private method readRegisters(t: Thread) {
        exchangeRegisters(0x4204, t);
        t.registers = [];
        for (let i in 0..<registers()) { t.registers.push(peek(room + 64 + i * 8)); }
    }
    private method moveTo(t: Thread, at: int) {
        exchangeRegisters(0x4204, t);
        poke(room + 64 + registerNext() * 8, at);
        exchangeRegisters(0x4205, t);
        t.registers[registerNext()] = at;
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
            if (kept.contains(at)) { continue; }
            kept[at] = codeAt(at);
            writeCode(at, trap());
        }
    }

    // --- Avancer ---

    // Relance tous les fils.
    method resume() {
        for (let t in threads.copy()) { if (t.isStopped && t.hasSeen && kept.contains(t.at())) { pass(t); } }
        for (let t in threads) { if (t.isStopped) { goOn(t, t.signal); } }
    }
    private method goOn(t: Thread, signal: int) {
        t.isStopped = false;
        t.hasSeen = false;
        t.signal = 0;
        trace(7, t.id, 0, signal);
    }

    // Exécute l'instruction que cache un point d'arrêt.
    private method pass(t: Thread) {
        let at = t.at();
        writeCode(at, kept[at]!);
        while (t.isStopped && t.at() == at) {
            trace(9, t.id, 0, t.signal);
            t.signal = 0;
            if (waitFor(t.id) < 0) { break; }
            let state = peek4(room);
            if ((state & 127) != 127) { forget(t, state); break; }
            let signal = state >> 8 & 255;
            if (signal == SIGNAL_STOP && t.isHalting) { t.isHalting = false; } else if (signal != SIGNAL_TRAP) { t.signal = signal; }
            readRegisters(t);
            if (t.signal != 0) { break; }
        }
        writeCode(at, trap());
    }

    // Ce fil a disparu. Le programme se termine avec le premier de tous.
    private var ending: int = -1;
    private method forget(t: Thread, state: int) {
        t.isStopped = false;
        threads.removeAt(threads.indexOf(t)!);
        if (t.id == program) { ending = if ((state & 127) == 0) state >> 8 & 255 else 128 + (state & 127); }
    }

    // Arrête tous les fils encore en route.
    method halt() {
        for (let t in threads) {
            if (t.isStopped || t.isHalting) { continue; }
            t.isHalting = system(callKillThread(), program, t.id, SIGNAL_STOP) == 0;
        }
        for (let t in threads.copy()) {
            while (!t.isStopped) {
                if (waitFor(t.id) < 0) { threads.removeAt(threads.indexOf(t)!); break; }
                let state = peek4(room);
                if ((state & 127) != 127) { forget(t, state); break; }
                let signal = state >> 8 & 255;
                if (state >> 16 != 0) { note(t, state); continue; }
                t.isStopped = true;
                readRegisters(t);
                if (signal == SIGNAL_STOP && t.isHalting) { t.isHalting = false; }
                else if (signal == SIGNAL_TRAP) { if (kept.contains(t.at() - afterTrap())) { moveTo(t, t.at() - afterTrap()); } }      // il y reviendra
                else { t.signal = signal; }
            }
        }
        if (threads.any(t => !t.isStopped)) { halt(); }     // un fil vient d'en lancer un autre
    }

    // Linux prévient d'autre chose que d'un arrêt : un fil vient d'en lancer un autre.
    private method note(t: Thread, state: int) {
        if (state >> 16 == 3) {
            trace(0x4201, t.id, 0, room);
            let id = peek(room);
            if (!threads.any(o => o.id == id)) { addThread(id).isHalting = true; }      // il commence arrêté
        }
        trace(7, t.id, 0, 0);
    }

    // Ce qui est arrivé de plus ancien, sans attendre.
    method(Event) next() {
        while (true) {
            if (ending >= 0) { program = 0; return Event.Ended(ending); }
            let id = systemLong(callWait(), -1, room, EVERY_THREAD | 1, 0, 0, 0);
            if (id == INTERRUPTED) { continue; }
            if (id <= 0) { return Event.Nothing; }
            let state = peek4(room);
            var t = threads.find(o => o.id == id);
            if (t == null) {                                    // on n'a pas encore appris qu'il a été lancé
                if ((state & 127) != 127) { continue; }
                t = addThread(id);
                t.isHalting = true;
            }
            if ((state & 127) != 127) { forget(t, state); continue; }
            if (state >> 16 != 0) { note(t, state); continue; }
            let signal = state >> 8 & 255;
            if (signal == SIGNAL_STOP && t.isHalting) { t.isHalting = false; goOn(t, 0); continue; }
            readRegisters(t);
            if (signal == SIGNAL_TRAP) {
                if (!kept.contains(t.at() - afterTrap())) { goOn(t, 0); continue; }
                moveTo(t, t.at() - afterTrap());
                t.isStopped = true;
                t.hasSeen = true;
                return Event.Broke(t);
            }
            if ([4, 6, 7, 8, 11].contains(signal)) {
                t.isStopped = true;
                t.signal = signal;
                return Event.Crashed(t, signal);
            }
            // Ctrl-Z arrête le programme deux fois : quand le signal arrive, puis quand il a fait son effet.
            goOn(t, if (trace(0x4202, t.id, 0, room + 1024) == 0) signal else 0);
        }
    }

    // --- L'éditeur ---

    // Attend l'éditeur sur cette adresse, un fichier d'une sorte à part ; -1 si c'est impossible.
    method(int) open(path: string) {
        let door = system(callSocket(), 1, 0x80001, 0);
        if (door < 0 || lengthOf(path) > 100) { return -1; }
        fillBytes(room, 0, 112);
        poke2(room, 1);
        let ready = path + "\0"; let early = path + "~\0";         // elle ne porte son nom qu'une fois prête
        for (let i in 0..<lengthOf(early)) { poke1(room + 2 + i, peek1(addressOf(early) + TEXT + i)); }
        if (system(callBind(), door, room, 110) != 0 || system(callListen(), door, 1, 0) != 0) { return -1; }
        if (systemLong(callRename(), HERE, addressOf(early) + TEXT, HERE, addressOf(ready) + TEXT, 0, 0) != 0) { return -1; }
        while (true) {
            let editor = systemLong(callAccept(), door, 0, 0, 0x80000, 0, 0);
            if (editor == INTERRUPTED) { continue; }
            system(callClose(), door, 0, 0);
            system(callRemove(), HERE, addressOf(ready) + TEXT, 0);
            return editor;
        }
    }

    // Attend que l'éditeur écrive, ou qu'un fil du programme s'arrête. Est-ce l'éditeur ? Si le programme est terminé, n'attend qu'une seconde.
    method(bool) wait(editor: int) {
        poke4(room, editor); poke4(room + 4, 1);
        poke4(room + 8, signals); poke4(room + 12, 1);
        let isEnded = signals >= 0 && program <= 0;
        let count = if (signals >= 0 && !isEnded) 2 else 1;
        poke(room + 64, 1); poke(room + 72, 0);     // une seconde
        if (systemLong(callWatch(), room, count, if (isEnded) room + 64 else 0, 0, 0, 0) <= 0) { return false; }
        let hasNews = (i: int) => peek4(room + 8 * i + 4) >>> 16 != 0;       // la moitié haute : ce qui est arrivé
        let isEditor = hasNews(0);
        if (count == 2 && hasNews(1)) { system(callRead(), signals, room, 1024); }
        return isEditor;
    }

    // Ce que l'éditeur vient d'écrire ; rien s'il est parti.
    method(int[]) receive(editor: int) {
        let got = system(callRead(), editor, room, ROOM);
        let bytes: int[] = [];
        for (let i in 0..<max(got, 0)) { bytes.push(peek1(room + i)); }
        return bytes;
    }
    method send(editor: int, text: string) {
        var at = addressOf(text) + TEXT;
        let end = at + lengthOf(text);
        while (at < end) {
            let done = systemLong(callSend(), editor, at, end - at, 0x4000, 0, 0);      // si l'éditeur est parti, une erreur plutôt qu'un signal
            if (done == INTERRUPTED) { continue; }
            if (done <= 0) { return; }
            at += done;
        }
    }
}
