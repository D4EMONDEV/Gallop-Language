// Traduit le programme entier en code machine : un exécutable écrit sans compilateur C.
//
// Rien n'est écrit d'avance. On part de la fonction qui lance le programme ; chaque fonction, chaque texte et chaque description de type
// dont elle a besoin reçoit un numéro, puis son tour vient. Ce dont personne ne se sert n'est donc pas dans l'exécutable, qu'il vienne du
// programme ou du moteur (runtime/engine/).
import bridge;
import carried;
import declarations;
import display;
import bytes;
import m_arm64;
import m_circles;
import m_copies;
import m_debug;
import m_elf;
import m_foreign;
import m_ir;
import m_json;
import m_layout;
import m_leaks;
import m_machine;
import m_optimize;
import m_pe;
import m_ranges;
import m_registers;
import m_select_arm64;
import m_select_x64;
import m_statements;
import m_types;
import m_writer;
import m_x64;
import risks;
import rows;
import source;
import target;
import type;
import typed;

// Une faute de Gallop lui-même : ce fichier et le moteur ne se correspondent plus.
exception EngineFault {
    what: string;
    method(string) toString() { return "Gallop s'est trompé, ton programme n'y est pour rien : ${what}"; }
}

// Le compteur de ce qui n'est jamais libéré. Il peut monter et descendre sans rien changer ; mais pas depuis plusieurs tâches à la fois, qui
// le reconnaissent donc à son signe et n'y touchent pas.
private let IMMORTAL = 0x40000000;
private let UNTOUCHED = 0x80000000;
private let ONE_WEAK = 256;
private let ENTRY = 0;                  // la fonction par où commence le programme
private let START = 1;                  // celle qu'elle appelle
private let ROUNDS = 1000;
private let ENGINE_ROOM = 8192;
private let COMMON_ROOM = 2048;
private let OWN_SIZE = 64;              // au début de ce qui appartient à un fil : voir runtime/engine/tasks.gp
private let SPARE_STACK = 524288;      // sous Windows, de quoi dire que la pile est pleine

// Une fonction qui attend d'être écrite.
private struct Task {
    id: int;
    name: string;
    write: (Routine) => void;
}

private class LambdaInfo {
    let layout: Layout;                 // où est rangé ce qu'elle garde
    let label: string;
    let code: int;
    let selfType: Type?;                // celui de « this », si elle le garde
    var type: int = NONE;
    var value: int = NONE;
}

class Generator {
    let program: Declarations;
    let typed: TypedProgram;
    let isLeakCheck: bool;
    let hasRows: bool;                  // une constante contient des tableaux extensibles : voir rows.gp
    let isTest: bool;                   // lance les tests au lieu de « main »
    let isDebug: bool;                  // pour gdb : voir m_debug.gp
    let target: Target;                 // la machine à laquelle le programme est destiné
    let isWindows: bool;                // écrit un .exe : voir m_pe.gp
    let isArm: bool;
    let showsCode: bool;                // une erreur d'exécution montre la ligne du programme, et pas seulement son numéro
    private let imports: Import[string] = [];       // les fonctions de Windows dont il se sert, par bibliothèque
    private let sites: Site[] = [];             // les appels écrits dans le programme : voir m_circles.gp
    private let fromC: bool[int] = [];              // les fonctions que le C appelle peut-être
    private let entries: int[int] = [];             // et celles qu'il appelle lui-même : la méthode du moteur, par son entrée
    let shown: Shown[] = [];            // les variables qu'il peut montrer
    let guards: Type[][] = [];          // ce qu'attrape chaque « try »
    private let thrownTypes: Type[] = [];
    var map: DebugMap? = null;          // de même, pour « gallop debug » : voir debugger.gp
    let carried: Carried[] = [];        // les fichiers à ajouter à la fin de l'exécutable, dans cet ordre
    private let writers: Writer[] = [];     // ceux qui écrivent la fonction en cours
    let files: SourceFile[];
    let layouts: Layouts = Layouts { };
    let classes: TypeSymbol[];
    let hasThrow: bool;
    let hasTasks: bool;                 // le programme lance des tâches : chacune a son propre exemplaire de ce qui peut changer
    let applied: Risk;                  // celui de n'importe quelle fonction rangée dans une valeur
    let texts: Risk;                    // et de n'importe quel « toString »
    let blocks: DataBlock[] = [];
    private let machine: Machine;
    private let x64: X64?;              // la même, si c'est un processeur x86-64
    private let arm: Arm64?;            // ou un ARM64
    private let cpu: Cpu;
    private var starts: int[] = [-1, -1];       // où commence chaque fonction
    private var tasks: Task[] = [];
    private let routines: Routine?[] = [];
    private let finals: Task[] = [];            // les fonctions qui dépendent de tout ce dont se sert le programme
    private let madeClasses: TypeSymbol[] = []; // celles dont il crée des objets
    private let functions: int[string] = [];
    private let methodNumbers: int[MethodSymbol] = [];
    private let bodies: TypedMethod[MethodSymbol] = [];
    private let types: TypedType[TypeSymbol] = [];
    private let classNumbers: int[TypeSymbol] = [];
    private let engines: MethodSymbol[string] = [];
    private let known: int[string] = [];        // les blocs, par ce qu'ils contiennent
    private let lambdas: LambdaInfo[Lambda] = [];
    private let statics: int[ConstantSymbol] = [];
    private let engineStatics: ConstantSymbol[string] = [];
    private let described: int[] = [];          // les descriptions des types dont on compte les objets
    private let linked: MethodSymbol[] = [];    // les fonctions et les variables des bibliothèques déjà compilées dont il se sert
    var hasLibraries: bool;                     // la bibliothèque du C se charge avec le programme
    let bridge: Bridge;                         // les blocs qui nomment un fichier .h ou .c
    private let makeBridge: (string) => int[];  // fait de ce code C une bibliothèque
    private let isTraced: bool = getEnv("GALLOP_TRACE") != null;     // pour chercher une faute : montre les instructions simples

    constructor(program: Declarations, typed: TypedProgram, isLeakCheck: bool, isTest: bool, isDebug: bool, target: Target, showsCode: bool, makeBridge: (string) => int[]) {
        this.makeBridge = makeBridge;
        this.program = program;
        this.typed = typed;
        this.isLeakCheck = isLeakCheck;
        this.isTest = isTest;
        this.isDebug = isDebug;
        this.target = target;
        isWindows = target is Windows;
        isArm = target is LinuxArm;
        if (isArm) {
            let m = Arm64 { };
            machine = m; arm = m; x64 = null;
            cpu = arm64Cpu();
        } else {
            let m = X64 { };
            machine = m; x64 = m; arm = null;
            cpu = x64Cpu();
        }
        this.showsCode = showsCode;
        files = program.modules.map(m => SourceFile {
            path: m.source.path, text: m.source.text, places: Places(m.source.text), isLibrary: m.isLibrary
        });
        classes = typed.types.map(t => t.symbol).filter(s => s.isClass());
        for (let c in classes) { markReplaced(c); }
        hasRows = RowKeeper { typed: typed, symbols: program.symbols }.run();
        if (!isDebug) { BytePacker { typed: typed, types: program.types }.run(); }      // gdb ne connaît que les tableaux ordinaires
        let risks = RiskFinder { typed: typed, finders: program.finders, hasTasks: program.hasTasks() };
        if (program.hasThrow) { risks.run(); }
        hasThrow = program.hasThrow;
        hasTasks = program.hasTasks();
        applied = risks.applied;
        texts = risks.texts;
        for (let i, c in classes) { classNumbers[c] = i + 1; }
        let isBridged = (s: TypeSymbol) => s.decl.header != null && !s.decl.header!.isShared() && !s.module.isLibrary;
        let foreignTypes = typed.types.map(t => t.symbol).filter(isBridged);
        bridge = Bridge {
            files: files,
            methods: typed.foreign.filter(m => !m.decl.header!.isShared() && !m.decl.header!.isMachine() && !m.module.isLibrary),
            structs: foreignTypes.filter(s => !s.isForeign()),
            objects: foreignTypes.filter(s => s.isForeign())
        };
        for (let m in program.modules) {
            if (m.isLibrary) { continue; }
            for (let e in m.tree.externs) { if (!e.isShared() && !e.isMachine()) { bridge.add(e, m.rank); } }
        }
        hasLibraries = bridge.externs.length > 0;
        for (let t in typed.types) {
            types[t.symbol] = t;
            for (let m in t.constructors + t.methods) { bodies[m.symbol] = m; }
        }
        for (let t in typed.tests) { bodies[t.symbol] = t; }
        for (let m in typed.methods) {
            bodies[m.symbol] = m;
            if (m.symbol.module.isLibrary) { engines[m.symbol.name()] = m.symbol; }
        }
        for (let t in program.symbols) {
            if (t.module.isLibrary) { for (let c in t.statics) { engineStatics[c.name()] = c; } }
        }
    }

    // L'exécutable, octet par octet.
    method(int[]) run() {
        try { return build(); }
        finally {
            tasks.clear();          // elles se servent de ce générateur : l'un retiendrait l'autre
            finals.clear();
        }
    }

    private method(int[]) build() {
        machine.hasOwner = (isWindows || isArm) && hasTasks;
        if (hasTasks) { add(DataBlock { bytes: [0; OWN_SIZE], isLocal: true, align: 16 }); }
        if (isWindows) { windowsEntry("faultLeft"); }
        var count = -1;
        var made = 0;
        var links = 0;
        var hadLibraries = hasLibraries;
        // Finir le programme peut demander d'autres champs « static », créer des objets d'une autre classe, ou appeler une autre bibliothèque.
        while (count != statics.length || made != madeClasses.length || links != linked.length || hadLibraries != hasLibraries) {
            count = statics.length;
            made = madeClasses.length;
            links = linked.length;
            hadLibraries = hasLibraries;
            translate(Task { id: START, name: "début", write: r => { if (isTest) { writeTests(r); } else { writeStart(r); } } });
            var next = 0;
            while (tasks.length > 0 || next < finals.length) {
                if (tasks.length > 0) { translate(tasks.pop()); continue; }
                translate(finals[next]);
                next++;
            }
        }
        if (bridge.externs.length > 0) {
            let bytes = makeBridge(bridge.text());
            let block = blocks[bridgeBlock()];
            block.bytes.pushLittleInt(bytes.length, 8);
            block.bytes.pushAll(bytes);
        }
        if (let m = arm) {
            m.hasSlot = hasTasks && hasLibraries;
            if (let entry = functions["fil, début"]) {
                m.pad();
                starts[entry] = m.code.length;
                m.beginThread(entries[entry]!);
            }
        }
        finish();
        starts[ENTRY] = machine.code.length;
        if (isWindows) {
            let m = x64!;
            m.raw([0x48, 0x83, 0xEC, 0x28]);                            // rsp devient un multiple de 16
            if (hasTasks) { m.address(OWNER, Memory { block: 0 }); m.code.pushAll(OWNER_TO_THREAD); }
            m.raw([0x31, 0xFF]);                                        // rien à donner : Windows a d'autres façons de donner les arguments
            m.call(START);
            // Un programme qui ouvre une fenêtre, par Gallop ou par une bibliothèque, comme SDL_CreateWindow.
            let hasWindow = functions["windows windowEvent"] != null || linked.any(f => f.name().contains("CreateWindow"));
            return windowsExecutable(machine, starts, blocks, ENTRY, windowsEntry("faultLeft"), imports.values(), hasWindow, base => draw(base));
        }
        if (hasTasks) { machine.openLocals(0); }
        if (hasLibraries) {
            machine.beginWithC(Memory { block: neededBlock(), offset: (neededNames().length - 1) * 8 }, START);
            let libraries = ["libc.so.6", "libdl.so.2"] + (if (hasTasks) ["libpthread.so.0"] else []);
            return executable(machine, starts, blocks, ENTRY, linked(isArm, neededNames(), libraries, neededBlock(), b => add(b)), describer());
        }
        machine.begin(START);
        return executable(machine, starts, blocks, ENTRY, null, describer());
    }
    private method(((int) => Section[])?) describer() {
        if (!isDebug) { return null; }
        return base => {
            draw(base);
            return DebugWriter { machine: machine, shown: shown, files: files, layouts: layouts, base: base }.run();
        };
    }
    // Ce qu'il faut à « gallop debug » pour suivre ce programme, une fois que tout y a sa place.
    private method draw(base: int) {
        if (!isDebug) { return; }
        let own = statics.keys().filter(c => !blocks[statics[c]!].isLocal);     // ceux d'une tâche ne sont pas à une adresse fixe
        let errors: Type[int] = [];
        for (let t in thrownTypes) { errors[blocks[errorType(t)].place] = t; }
        map = DebugMap {
            notes: machine.notes, shown: shown, guards: guards, files: files, layouts: layouts, code: machine.code, base: base,
            classes: classes, errors: errors, symbols: program.symbols,
            statics: own, places: own.map(c => blocks[statics[c]!].place)
        };
    }

    // Cette fonction traduit une méthode du programme, ou une fonction x => ..., écrite ici.
    private method locate(w: Writer, file: int, span: Span, result: Type) {
        if (!isDebug || w.file.isLibrary) { return; }
        if (!isVoid(result) && !isBig(result)) {
            w.r.shownResult = shown.length;
            shown.push(Shown { name: "", type: result, isParam: false, isInside: false, offset: 0 });
        }
        w.r.file = file;
        w.r.row = w.file.places.row(span) + 1;
        w.r.line = w.r.row;
    }

    // Écrit le code de toutes ces fonctions, du moins de celles dont le programme se sert encore une fois qu'elles sont améliorées.
    private method finish() {
        while (routines.length < starts.length) { routines.push(null); }
        let better = Optimizer { routines: routines, blocks: blocks };
        let isOpen = [false; starts.length];
        if (!isDebug) {
            better.run();
            let used: Routine?[] = [];
            for (let _ in starts) { used.push(null); }
            for (let r in reached(r => better.openLoops(r), isOpen)) { used[r.id] = r; }
            Ranger { routines: used, blocks: blocks, isOpen: isOpen }.run();
        }
        let order = reached(r => { if (!isDebug) { better.finish(r); } }, isOpen);
        keepCircles(order, starts.length, blocks);
        let block = DataBlock { isFixed: true, align: 16 };
        reals = RealNumbers { block: block, number: add(block) };
        for (let r in order) { write(r); }
        fillCircles();
    }

    // Les fonctions dont se sert le programme, une fois passées par `action`. `isOpen` retient celles que l'on n'appelle pas seulement par leur nom.
    private method(Routine[]) reached(action: (Routine) => void, isOpen: bool[]) {
        let isUsed = [false; starts.length];
        let isRead = [false; blocks.length];
        let waiting = [START];
        let note = (id: int) => { if (id >= 0 && !isUsed[id]) { isUsed[id] = true; waiting.push(id); } };
        let open = (id: int) => { note(id); if (id >= 0) { isOpen[id] = true; } };
        isUsed[START] = true;
        note(functions["windows faultLeft"] ?? NONE);
        let order: Routine[] = [];
        let read: int[] = [];
        while (waiting.length > 0) {
            let id = waiting.pop();
            open(entries[id] ?? NONE);
            let r = routines[id] ?? continue;       // écrite octet par octet : voir spawner et windowsEntry
            action(r);
            order.push(r);
            for (let x in r.code) {
                if (x.step is Call) { note(x.n); } else if (x.step is Function) { open(x.n); }
                let data = blockIn(x);
                if (data != NONE && !isRead[data]) { isRead[data] = true; read.push(data); }
            }
            while (read.length > 0) {
                for (let l in blocks[read.pop()].links) {
                    open(l.function);
                    if (l.base >= 0 && !isRead[l.base]) { isRead[l.base] = true; read.push(l.base); }
                }
            }
        }
        return order;
    }

    // --- Les méthodes qui s'appellent elles-mêmes : voir m_circles.gp ---

    method(int) addSite(s: Site) { sites.push(s); return sites.length; }

    // Le nombre d'appels, puis pour chacun, dans l'ordre : l'adresse où il revient, son endroit dans le programme, ce qu'il faut en dire, de quoi
    // les compter, et à quelle distance est le précédent. Sans endroit, il vient de la bibliothèque.
    method(int) circleBlock() { return blockOf("appels qui reviennent", () => add(DataBlock { bytes: [0; 8].copy() })); }
    private method fillCircles() {
        let table = blocks[circleBlock()];
        let calls = machine.holes.filter(h => h.site != 0);
        calls.sortBy(h => h.at);
        for (let b in 0..7) { table.bytes[b] = calls.length >> 8 * b & 0xFF; }
        for (let h in calls) {
            let at = table.bytes.length;
            table.links.push(Link { at: at, code: h.at + 4 });
            if (h.site != UNNAMED) {
                let site = sites[h.site - 1];
                table.links.push(Link { at: at + 8, base: literal(placeOf(site.file, site.span)) });
                table.links.push(Link { at: at + 16, base: literal("« ${site.name} » s'appelle elle-même trop de fois : il n'y a plus de place pour un appel de plus.\n"
                    + "Solution : prévois un cas où elle répond sans s'appeler, ou fais-en une boucle.") });
            }
            table.bytes.pushAll([0; 32]);
            table.bytes.pushLittleInt(h.depth, 8);
        }
    }

    private method translate(task: Task) {
        let r = Routine { name: task.name, id: task.id, isDebug: isDebug, isWindows: isWindows, hasOwner: machine.hasOwner };
        let write = task.write;
        // Ce qu'un Writer garde pour plus tard peut le désigner lui-même : s'il s'arrête en route, rien d'autre ne l'oublierait.
        try { write(r); }
        finally {
            for (let w in writers) { w.temps.clear(); w.locals.clear(); }
            writers.clear();
        }
        r.finish();
        while (routines.length <= task.id) { routines.push(null); }
        routines[task.id] = r;
    }

    private var reals: RealNumbers? = null;
    private method write(r: Routine) {
        r.isFromC = fromC[r.id] ?? false;
        if (isTraced) { eprintln(r.toText()); }
        let al = Allocator { r: r, cpu: cpu, windows: WINDOWS.copy() };
        al.run();
        machine.pad();
        starts[r.id] = machine.code.length;
        let note = if (!isDebug) null else FunctionNote {
            name: r.name, file: r.file, row: r.row, result: r.shownResult, isFirst: r.id == START || r.name == "workInThread", empty: cpu.returnRoom, start: machine.code.length
        };
        if (let m = x64) { X64Selector { machine: m, m: m, r: r, al: al, cpu: cpu, blocks: blocks, reals: reals!, note: note }.run(); }
        if (let m = arm) {
            let at = m.code.length;
            let count = m.holes.length;
            try { Arm64Selector { machine: m, m: m, r: r, al: al, cpu: cpu, blocks: blocks, reals: reals!, note: note }.run(); }
            catch (e: TooFar) {
                m.cut(at, count);
                m.isFar = true;
                note?.forget();
                Arm64Selector { machine: m, m: m, r: r, al: al, cpu: cpu, blocks: blocks, reals: reals!, note: note }.run();
                m.isFar = false;
            }
        }
        if (note != null) { note.end = machine.code.length; machine.notes.push(note); }
        if (isTraced) { eprintln("=> ${(0x401000 + starts[r.id]).toHex()} ${r.name}"); }
    }

    // Le numéro de cette fonction, qui sera écrite plus tard si c'est la première fois qu'on la demande.
    private method(int) function(key: string, name: string, write: (Routine) => void) {
        let known = functions[key];
        if (known != null) { return known; }
        let id = starts.length;
        starts.push(-1);
        functions[key] = id;
        tasks.push(Task { id: id, name: name, write: write });
        return id;
    }

    // De même, mais elle est écrite en dernier, et de nouveau à chaque tour : voir build.
    private method(int) finalFunction(key: string, name: string, write: (Routine) => void) {
        let known = functions[key];
        if (known != null) { return known; }
        let id = starts.length;
        starts.push(-1);
        functions[key] = id;
        finals.push(Task { id: id, name: name, write: write });
        return id;
    }

    // Lance un fil : `spawn` de runtime/engine/tasks.gp reçoit le haut de sa pile, où Linux écrira 0 quand il aura disparu, la fonction à
    // appeler, son argument, et la taille de la pile. Celle-ci est rendue à Linux si la fonction renvoie son adresse.
    method(int) spawner() {
        let known = functions["fil"];
        if (known != null) { return known; }
        machine.pad();
        functions["fil"] = starts.length;
        starts.push(machine.code.length);
        machine.spawn();
        return starts.length - 1;
    }

    // Par où commence un fil, sur un processeur ARM64 : le registre qui dit où est ce qui lui appartient doit être rempli avant tout le reste.
    method(int) threadEntry() {
        let called = engine("workInThread");
        let known = functions["fil, début"];
        if (known != null) { return known; }
        functions["fil, début"] = starts.length;
        entries[starts.length] = called;
        starts.push(0);         // écrite à la fin : on ne sait pas encore si le programme aura des bibliothèques
        return starts.length - 1;
    }

    // L'adresse que l'on donne à Windows pour qu'il appelle cette méthode du moteur. Il ne range pas ses arguments au même endroit, et veut
    // retrouver certains registres comme il les a laissés.
    method(int) windowsEntry(name: string) {
        let called = engine(name);
        let known = functions["windows ${name}"];
        if (known != null) { return known; }
        machine.pad();
        functions["windows ${name}"] = starts.length;
        entries[starts.length] = called;
        starts.push(machine.code.length);
        let m = x64!;
        let kept = [RDI, RSI, RBX, OWNER];
        for (let q in kept) { m.push(q); }
        m.applyNumber(0x29, RSP, 168);
        for (let i in 0..9) { m.at(0, false, 0x0F11, 6 + i, Memory { base: RSP, offset: i * 16 }, false); }
        if (hasTasks) {         // un fil reçoit sa propre place, et la garde là où il la retrouvera
            if (name == "workInThread") { m.move(OWNER, RCX); m.code.pushAll(OWNER_TO_THREAD); }
            else { m.findOwner(); }
        }
        for (let i, q in WINDOWS) { m.move(cpu.given[i], q); }
        m.move(RBX, RSP);
        let isTaken = Memory { block: if (name == "faultFound") add(DataBlock { empty: 8, align: 8 }) else NONE };
        if (name == "faultFound") {
            // La pile est peut-être pleine : s'il en reste moins de 32 Kio (le début de la pile est en gs:0x1478), en prendre une autre, et le
            // dire à Windows, qui en retient les deux bouts en gs:8 et gs:16. Il n'y en a qu'une : un autre fil dans le même cas attend qu'elle soit rendue.
            m.code.pushAll([0x48, 0x8D, 0x84, 0x24, 0x00, 0x80, 0xFF, 0xFF, 0x65, 0x48, 0x3B, 0x04, 0x25, 0x78, 0x14, 0x00, 0x00]);
            skipIf(0x77, () => {
                let again = m.code.length;
                m.set(RAX, 1);
                m.exchange(isTaken, RAX);
                m.pair(0, false, 0x85, RAX, RAX, false);
                skipIf(0x74, () => { m.code.pushAll([0xF3, 0x90, 0xEB]); m.code.push(again - m.code.length - 1 & 0xFF); });
                m.address(RSP, Memory { block: add(DataBlock { empty: SPARE_STACK, align: 16 }), offset: SPARE_STACK });
                m.code.pushAll([0x65, 0xFF, 0x34, 0x25, 8, 0, 0, 0, 0x65, 0xFF, 0x34, 0x25, 16, 0, 0, 0]);
                m.code.pushAll([0x48, 0x8D, 0x44, 0x24, 16, 0x65, 0x48, 0x89, 0x04, 0x25, 8, 0, 0, 0]);
                m.code.pushAll([0x48, 0x8D, 0x84, 0x24]);
                m.code.pushLittleInt(16 - SPARE_STACK, 4);
                m.code.pushAll([0x65, 0x48, 0x89, 0x04, 0x25, 16, 0, 0, 0]);
            });
        }
        m.call(called);
        if (name == "faultFound") {
            m.pair(0, true, 0x39, RBX, RSP, false);
            skipIf(0x74, () => {
                m.code.pushAll([0x65, 0x8F, 0x04, 0x25, 16, 0, 0, 0, 0x65, 0x8F, 0x04, 0x25, 8, 0, 0, 0]);
                m.move(RSP, RBX);
                m.storeNumber(isTaken, 0, 4);
            });
        }
        m.move(RSP, RBX);
        for (let i in 0..9) { m.at(0, false, 0x0F10, 6 + i, Memory { base: RSP, offset: i * 16 }, false); }
        m.applyNumber(0x01, RSP, 168);
        for (let i in 3..0 by -1) { m.pop(kept[i]); }
        m.byte(0xC3);
        return functions["windows ${name}"]!;
    }

    // Quelques instructions d'un x86-64, et le petit saut qui passe par-dessus à cette condition.
    private method skipIf(jump: int, body: () => void) {
        let code = machine.code;
        code.pushAll([jump, 0]);
        let start = code.length;
        body();
        code[start - 1] = code.length - start;
    }

    private method(int) numberOf(m: MethodSymbol) {
        methodNumbers[m] ??= methodNumbers.length + 1;
        return methodNumbers[m]!;
    }

    method(Writer) writer(r: Routine, rank: int) { return writer(r, files[rank]); }
    private method(Writer) writer(r: Routine, file: SourceFile) {
        let w = Writer { gen: this, r: r, file: file };
        writers.push(w);
        return w;
    }
    private method(TypeWriter) typeWriter(r: Routine) { return TypeWriter { w: writer(r, 0) }; }

    // --- Méthodes ---

    // La fonction à appeler pour cette méthode : son corps, ou celle qui crée l'objet avant de lancer son constructeur.
    method(int) callee(m: MethodSymbol) {
        if (!m.decl.isConstructor || !m.owner!.isInFamily()) { return body(m); }
        return function("création ${numberOf(m)}", "création de ${m.name()}", r => writeCreator(r, m));
    }

    method(int) body(m: MethodSymbol) {
        let owner = m.owner;
        let name = (if (owner != null) owner.name() + "." else "") + m.name();
        return function("corps ${numberOf(m)}", name, r => writeMethod(r, bodies[m]!));
    }

    method(int) engine(name: string) {
        let m = engines[name] ?? throw EngineFault { what: "« ${name} » manque dans runtime/engine" };
        return body(m);
    }

    method(bool) isMachine(m: MethodSymbol) { return m.decl.header?.isMachine() ?? false; }

    // La fonction à appeler pour cette méthode d'un objet de type `from`.
    method(int) chosen(target: MethodSymbol, from: TypeSymbol) {
        if (target.decl.isPrivate || !isChosenLater(target)) { return body(target); }
        if (from.isClass() && !target.decl.isAbstract) {
            // La classe est connue : il n'y a de choix à faire que si une autre, qui en hérite, remplace la méthode.
            let isReplaced = from.hasHeirs && classes.any(c => c.isKindOf(from) && implementationOf(c, target) != target);
            if (!isReplaced) { return body(target); }
        }
        return finalFunction("choix ${numberOf(target)}", "choix de ${target.name()}", r => writeChoice(r, target));
    }

    // Les classes dont un objet peut être une valeur de ce type : voir c_writer.gp.
    method(TypeSymbol[]) classesOf(s: TypeSymbol) {
        if (s.isClass() && !s.isInFamily()) { return [s]; }
        return classes.filter(c => c.isKindOf(s) && canBeMade(c));
    }
    private method(bool) canBeMade(c: TypeSymbol) { return !c.decl.isAbstract || c.constructors.length > 0; }
    method(int) numberOf(c: TypeSymbol) { return classNumbers[c]!; }

    // Déclare un paramètre de ce type.
    private method(Got) receive(w: Writer, type: Type, isAddress: bool) {
        let p = w.r.register(!isAddress && isReal(type));
        w.r.params.push(p);
        return if (isAddress || isBig(type)) Got { at: Spot { base: p } } else Got { r: p };
    }

    private method receiveResult(w: Writer, type: Type) {
        w.result = if (isVoid(type)) null else type;
        if (isBig(type)) { w.resultAt = receive(w, program.types.intType, false).r; }
    }

    private method writeMethod(r: Routine, m: TypedMethod) {
        let s = m.symbol;
        let owner = s.owner;
        let isConstructor = s.decl.isConstructor;
        let w = writer(r, s.module.rank);
        locate(w, s.module.rank, s.decl.name.span, s.result);
        w.inConstructor = isConstructor;
        w.isPart = isConstructor && owner!.isInFamily();
        w.owner = owner;
        w.selfType = s.host ?? owner?.type;
        w.isChanging = s.changedAt != null;
        if (!isConstructor) { receiveResult(w, s.result); }
        if (s.host != null || owner != null && (!isConstructor || w.isPart) && !s.decl.isStatic) {
            w.self = receive(w, w.selfType!, w.isChanging);
            w.show("this", w.selfType!, true, Home { got: w.self });
        }
        for (let x in m.params) { w.house(x, Home { got: receive(w, x.type, false) }); }
        if (w.isPart) { if (owner!.needsSuper()) { w.done = r.copyOf(r.number(0)); } }
        else if (isConstructor && owner != null) {
            writeNewObject(w, owner);
            w.show("this", owner.type, false, Home { got: w.self });
        }
        let ends = StatementWriter { w: w }.writeBlock(m.body);
        if (ends) { return; }
        if (isConstructor) { w.become(); }
        r.leave(if (!isConstructor) NONE else if (w.isPart) r.number(0) else w.self.r);
    }

    // Les champs partent de zéro, ce que les affectations peuvent relâcher sans risque.
    private method writeNewObject(w: Writer, owner: TypeSymbol) {
        let size = layouts.objectSize(owner);
        let object = w.allocate(size, w.typeBlock(owner.type));
        w.self = Got { r: object };
        w.clear(Spot { base: object, offset: HEAD }, size - HEAD);
        for (let f in owner.fields) {
            if (f.decl.value == null) { continue; }
            w.storeTo(Spot { base: object, offset: layouts.offset(owner, f) }, w.writeDefault(f), f.type);
        }
    }

    // Crée un objet dont la classe hérite d'une autre, ou dont d'autres héritent, puis appelle son constructeur, qui n'en remplit qu'une
    // part : voir c_program.gp.
    private method writeCreator(r: Routine, m: MethodSymbol) {
        let owner = m.owner!;
        let source = sourceOf(m);
        let w = writer(r, owner.module.rank);
        w.inConstructor = true;
        w.owner = owner;
        w.selfType = owner.type;
        let given = m.params.map(p => receive(w, p, false));
        writeNewObject(w, owner);
        let object = w.self.r;
        let args = [object];
        for (let i, got in given) { args.push(w.given(got, m.params[i])); }
        let done = r.register();
        r.call(done, body(source), args);
        if (source.risk.isReal && hasThrow) {
            let failed = r.label();
            r.branchNumber(Test.NotEqual, r.load(thrown()), 0, failed);
            r.away(failed, () => {
                w.run("undo", [object, w.typeBlock(owner.type), done]);
                r.leave(r.number(0));
            });
        }
        if (source != m) { w.run("become", [object, w.typeBlock(owner.type)]); }
        r.leave(object);
    }

    // Appelle la méthode qu'a la classe de l'objet, dont la description donne le numéro.
    private method writeChoice(r: Routine, m: MethodSymbol) {
        let s = m.owner!;
        let w = writer(r, m.module.rank);
        receiveResult(w, m.result);
        let object = receive(w, s.type, false).r;
        let given = r.params.copy();
        for (let p in m.params) { given.push(w.given(receive(w, p, false), p)); }
        // Une classe dont le programme ne crée aucun objet n'a pas besoin de ses méthodes : on ne sait lesquelles qu'à la fin.
        let all = madeClasses.filter(c => c.isKindOf(s) && canBeMade(c));
        all.sortBy(c => numberOf(c));
        if (all.length == 0) { r.stop(); return; }
        let number = r.load(Spot { base: r.load(Spot { base: object, offset: 8 }), offset: TYPE_NUMBER });
        writeChoices(w, m, all, number, given);
    }

    private method writeChoices(w: Writer, m: MethodSymbol, all: TypeSymbol[], number: int, given: int[]) {
        let r = w.r;
        let bodies = all.map(c => implementationOf(c, m)!);
        if (bodies.all(b => b == bodies[0])) {
            if (bodies[0].decl.isAbstract) {        // n'arrive que si la construction d'un objet échoue, et que son destructeur l'appelle
                w.run("panic", [w.literal("« ${m.name()} » est appelée sur un objet « ${all[0].label} » dont la création a échoué."),
                    w.where(m.decl.name.span)]);
                r.stop();
                return;
            }
            if (isVoid(m.result) || isBig(m.result)) {
                r.call(NONE, body(bodies[0]), given);
                r.leave(NONE);
                return;
            }
            let to = r.register(isReal(m.result));
            r.call(to, body(bodies[0]), given);
            r.leave(to);
            return;
        }
        let middle = all.length / 2;
        let next = r.label();
        r.branchNumber(Test.GreaterEqual, number, numberOf(all[middle]), next);
        writeChoices(w, m, all.slice(0, middle), number, given);
        r.place(next);
        writeChoices(w, m, all.slice(middle), number, given);
    }

    // --- Valeurs de départ ---

    // Une fonction qui renvoie cette valeur.
    private method writeValue(r: Routine, rank: int, type: Type, value: Value) {
        let w = writer(r, rank);
        receiveResult(w, type);
        let got = w.writeOwned(value);
        if (isBig(type)) {
            w.copyBytes(Spot { base: w.resultAt }, got.at, w.sizeOf(type));
            w.releaseTemps(0);
            r.leave(NONE);
            return;
        }
        w.releaseTemps(0);
        r.leave(got.r);
    }

    method(int) defaultOf(f: FieldSymbol) {
        let owner = f.owner!;
        let name = "${owner.label}.${f.decl.name.text}";
        return function("défaut ${owner.type.id} ${f.index}", name, r => writeValue(r, owner.module.rank, f.type, types[owner]!.defaults[f.index]!));
    }

    private method(int) startOf(c: ConstantSymbol) {
        return function("départ ${staticBlock(c)}", "départ de ${c.label()}", r => writeValue(r, c.module.rank, c.type, c.value!));
    }

    // --- Bibliothèques déjà compilées : voir m_foreign.gp ---

    private method(ForeignCode) foreignCode(r: Routine, rank: int) { return ForeignCode { w: writer(r, rank) }; }

    // La fonction de Gallop qui appelle celle-ci, ou qui lit cette variable.
    method(int) foreign(m: MethodSymbol) { return function("C ${numberOf(m)}", "${m.name()} en C", r => foreignCode(r, m.module.rank).writeForeign(m)); }

    // Où est rangée l'adresse que lui donne la bibliothèque.
    method(Spot) linkOf(m: MethodSymbol) {
        let known = linked.indexOf(m);
        if (known == null) { linked.push(m); hasLibraries = true; }
        let place = known ?? linked.length - 1;
        let block = blockOf("liens", () => add(DataBlock { }));
        blocks[block].empty = linked.length * 8;
        return Spot { base: blockBase(block), offset: place * 8 };
    }

    // Où le pont donne l'adresse de cette fonction-ci.
    method(Spot) bridgeOf(w: Writer, place: int) { return Spot { base: w.r.load(Spot { base: blockBase(bridgeLink()) }), offset: place * 8 }; }
    private method(int) bridgeLink() { return blockOf("adresses du pont", () => add(DataBlock { empty: 8 })); }
    private method(int) bridgeBlock() { return blockOf("pont", () => add(DataBlock { })); }

    method(int) structToC(s: TypeSymbol) {
        return function("vers le C ${s.type.id}", "${s.name()} vers le C", r => foreignCode(r, s.module.rank).writeStructToC(s));
    }
    method(int) structFromC(s: TypeSymbol) {
        return function("depuis le C ${s.type.id}", "${s.name()} depuis le C", r => foreignCode(r, s.module.rank).writeStructFromC(s));
    }

    method(int) openToC(id: int) { fromC[id] = true; return id; }

    // La fonction donnée au C pour ce paramètre, à la place de `code`.
    method(int) callback(code: int, target: MethodSymbol, i: int, where: string) {
        let type = underlying(target.params[i]);
        let ref = target.decl.params[i].type!;
        return openToC(function("rappel ${code} ${numberOf(target)} ${i}", "fonction donnée à ${target.name()}", r => foreignCode(r, 0).writeCallback(code, type, ref, where)));
    }

    private method(int) neededBlock() {
        return blockOf("bibliothèque du C", () => {
            let block = DataBlock { };
            fill(block, neededNames().length * 8, 0);
            return add(block);
        });
    }
    // Où Windows range l'adresse de cette fonction, qui est dans kernel32 si rien d'autre n'est dit.
    method(Spot) windowsLink(asked: string) {
        let at = asked.indexOf('.') ?? -1;
        let library = if (at < 0) "kernel32" else asked.substring(0, at);
        let name = asked.substring(at + 1);
        let from = imports[library] ?? Import { library: "${library}.dll", slots: add(DataBlock { }) };
        imports[library] = from;
        if (from.names.indexOf(name) == null) {
            from.names.push(name);
            blocks[from.slots].bytes.pushAll([0; 8]);
        }
        return Spot { base: blockBase(from.slots), offset: from.names.indexOf(name)! * 8 };
    }

    private method(string[]) neededNames() { return NEEDED.copy() + (if (hasTasks) NEEDED_BY_TASKS.copy() else []) + [STARTER]; }

    // Charge les bibliothèques, avant quoi que ce soit d'autre : celles dont le programme se sert, avec les seules fonctions qu'il appelle.
    private method writeLibraries(r: Routine) {
        if (!hasLibraries) { return; }
        r.call(NONE, finalFunction("bibliothèques", "chargement des bibliothèques", l => { writeLoading(l); l.leave(NONE); }), []);
    }
    private method writeLoading(r: Routine) {
        if (!isWindows) { writer(r, 0).run("openLibraries", [writer(r, 0).block(neededBlock())]); }
        if (bridge.externs.length > 0) {
            r.store(Spot { base: blockBase(bridgeLink()) }, writer(r, 0).engine("loadBridge", [writer(r, 0).block(bridgeBlock())]));
        }
        for (let m in program.modules) {
            let w = writer(r, m.rank);
            for (let e in m.tree.externs) {
                if (e.isFound) { continue; }            // chacune est cherchée au premier appel : voir m_foreign.gp
                let used = linked.filter(f => f.decl.header! == e);
                if (used.length == 0) { continue; }
                let name = w.literal((e.nameOn(isWindows) ?? e.file).text);
                let library = w.engine("loadLibrary", [name, w.where(e.file.span)]);
                for (let f in used) {
                    r.store(linkOf(f), w.engine("findSymbol", [library, name, w.literal(f.name()), w.where(f.decl.name.span)]));
                }
            }
        }
    }

    // --- Champs « static » ---

    // Est-ce un champ de cette classe du moteur ? Ceux d'Engine sont propres à chaque tâche, et ceux de Shared communs à toutes.
    private method(bool) isOfEngine(c: ConstantSymbol, name: string) { return c.module.isLibrary && c.owner?.name() == name; }

    method(int) staticBlock(c: ConstantSymbol) {
        let known = statics[c];
        if (known != null) { return known; }
        let block = DataBlock { isLocal: hasTasks && !isOfEngine(c, "Shared") };
        fill(block, layouts.size(c.type), 0);
        if (isFixedValue(c.value!)) { putValue(block, 0, c.type, c.value!); }
        if (block.links.length == 0 && !block.bytes.any(b => b != 0)) {
            block.empty = block.bytes.length;
            block.bytes.clear();
        }
        statics[c] = add(block);
        return blocks.length - 1;
    }
    private method(Spot) engineSpot(name: string) { return Spot { base: blockBase(staticBlock(engineStatics[name]!)) }; }

    method(Spot) thrown() { return engineSpot("thrown"); }      // l'erreur en cours
    method(Spot) site() { return engineSpot("site"); }          // la ligne qui appelle ce que le langage fournit

    method(Spot) called() { return engineSpot("called"); }      // la fonction du C appelée en dernier
    // Ce qu'il faut dire de cet appel s'il s'arrête en route : son endroit, et le nom de la fonction.
    method(int) callNote(place: string, name: string) {
        return blockOf("appel ${place} ${name}", () => {
            let block = DataBlock { };
            fill(block, 16, 0);
            block.links.push(Link { at: 0, base: literal(place) });
            block.links.push(Link { at: 8, base: literal(name) });
            return add(block);
        });
    }

    method(Spot) isLost() { return engineSpot("isLost"); }      // une adresse du C n'a pas pu être recopiée
    // Ce qui sort d'une tâche que l'on arrête. Aucun « catch » ne l'attrape : voir tryStop dans runtime/engine/tasks.gp.
    method(int) stoppedBlock() {
        return blockOf("arrêt", () => add(fixedObject(blockOf("type arrêt", () => describe("arrêt d'une tâche", NONE, 0)), ERROR_VALUE)));
    }

    method(Spot) textTop() { return engineSpot("textTop"); }    // la fin du texte en construction

    // De la place à zéro pour le moteur.
    method(int) engineRoom() { return blockOf("moteur", () => add(DataBlock { empty: ENGINE_ROOM, isLocal: hasTasks })); }
    // De même, mais toutes les tâches ont la même.
    method(int) commonRoom() { return blockOf("en commun", () => add(DataBlock { empty: COMMON_ROOM, align: 64 })); }

    // Peut-on ranger cette valeur dans l'exécutable, sans rien calculer au départ ?
    private method(bool) isFixedValue(v: Value) {
        return match (v.kind) {
            Integer, Decimal, Boolean, Character, Text, Null => true;
            Constant(symbol) => symbol.reader == null && symbol.value != null && isFixedValue(symbol.value!);
            Case(_, args) => args.length == 0;
            List(elements) => v.type.shape is Fixed && elements.all(e => isFixedValue(e));
            Repeat(value, _) => v.type.shape is Fixed && isFixedValue(value);
            Adapt(value) => isFixedValue(value);
            else => false;
        };
    }

    // Range cette valeur connue d'avance dans un bloc de données.
    private method putValue(block: DataBlock, at: int, type: Type, v: Value) {
        let size = layouts.size(type);
        match (v.kind) {
            Integer(value) => put(block, at, value, size);
            Boolean(value) => put(block, at, if (value) 1 else 0, size);
            Character(code) => put(block, at, code, size);
            Decimal(value) => {
                let bits: int[] = [];
                bits.pushLittleDouble(value, size);
                for (let i, b in bits) { block.bytes[at + i] = b; }
            }
            Text(value) => block.links.push(Link { at: at, base: literal(value) });
            Constant(symbol) => putValue(block, at, type, symbol.value!);
            Case(which, _) => {
                if (hasRefs(v.type)) { block.links.push(Link { at: at, base: caseBlock(v.type, which) }); }
                else { put(block, at, which.index, size); }
            }
            List(elements) => {
                if (isList(type)) { block.links.push(Link { at: at, base: fixedList(type, elements) }); }
                else { putAll(block, at, elementOf(type), elements); }
            }
            Repeat(value, count) => {
                let step = layouts.size(elementOf(type));
                for (let i in 0..<size / step) { putValue(block, at + i * step, elementOf(type), value); }
            }
            Adapt(value) => {
                putValue(block, at, value.type, value);
                if (isOptional(type) && !(isNull(value))) { put(block, at + layouts.presence(type), 1, 1); }
            }
            else => {}      // null : tout reste à zéro
        }
    }

    private method putAll(block: DataBlock, at: int, element: Type, values: Value[]) {
        let step = layouts.size(element);
        for (let i, v in values) { putValue(block, at + i * step, element, v); }
    }

    // Un tableau qui fait partie de l'exécutable : une ligne d'une constante.
    private method(int) fixedList(type: Type, elements: Value[]) {
        let block = fixedObject(typeBlock(type), LIST_SIZE);
        put(block, LIST_LENGTH, elements.length, 8);
        put(block, LIST_ROOM, elements.length, 8);
        if (elements.length > 0) {
            let items = DataBlock { };
            fill(items, elements.length * layouts.size(elementOf(type)), 0);
            block.links.push(Link { at: LIST_DATA, base: add(items) });
            putAll(items, 0, elementOf(type), elements);
        }
        return add(block);
    }

    // --- Blocs de données ---

    private method(int) add(block: DataBlock) { blocks.push(block); return blocks.length - 1; }
    private method fill(block: DataBlock, size: int, value: int) { while (block.bytes.length < size) { block.bytes.push(value); } }
    private method put(block: DataBlock, at: int, value: int, size: int) { for (let i in 0..<size) { block.bytes[at + i] = value >> 8 * i & 0xFF; } }

    // Le début d'un objet qui fait partie de l'exécutable.
    private method(DataBlock) fixedObject(type: int, size: int) {
        let block = DataBlock { };
        fill(block, size, 0);
        put(block, 0, if (hasTasks) UNTOUCHED else IMMORTAL, 4);
        put(block, 4, ONE_WEAK, 4);
        block.links.push(Link { at: 8, base: type });
        return block;
    }

    method(int) textType() {
        return blockOf("type string", () => describe("string", NONE, 0));       // la taille d'un texte n'est pas la même pour tous
    }

    // Un bloc que l'on n'écrit qu'une fois.
    private method(int) blockOf(key: string, make: () => int) {
        let found = known[key];
        if (found != null) { return found; }
        let made = make();
        known[key] = made;
        return made;
    }

    // Un fichier emporté par « inside » : son nom, où est son contenu, et sa taille.
    method(int) carriedFile(path: string, name: string) {
        return blockOf("fichier ${path}", () => {
            let size = fileSize(path) ?? 0;             // effacé depuis qu'il a été vérifié : on le verra en l'ajoutant
            let content = add(DataBlock { carried: Carried { path: path, size: size } });
            carried.push(Carried { path: path, size: size });
            let block = DataBlock { isFixed: true };
            fill(block, 24, 0);
            block.links.push(Link { at: 0, base: literal(name) });
            block.links.push(Link { at: 8, base: content });
            put(block, 16, size, 8);
            return add(block);
        });
    }

    // Ce que montrera une erreur d'exécution à cet endroit : jeu.gp:8. Avec « gallop run » et « gallop test », sa ligne suit, et ce qui la
    // souligne : voir runtime/engine/frame.gp.
    method(string) placeOf(file: SourceFile, span: Span) {
        let row = file.places.row(span);
        if (!showsCode || file.isLibrary) { return "${file.path}:${row + 1}"; }
        return "${file.path}:${row + 1}:${span.start - file.places.start(span) + 1}\n" + excerptOf(file.text, span).join("\n");
    }

    // Un texte écrit dans le programme.
    method(int) literal(text: string) {
        return blockOf("texte ${text}", () => {
            let bytes = text.toBytes();
            let block = fixedObject(textType(), TEXT_DATA + bytes.length + 1);
            put(block, TEXT_LENGTH, bytes.length, 4);
            put(block, TEXT_CHARS, text.length, 4);
            for (let i, b in bytes) { block.bytes[TEXT_DATA + i] = b; }
            return add(block);
        });
    }

    method(int) constant(c: ConstantSymbol) {
        return blockOf("constante ${c.module.rank} ${c.label()}", () => {
            let block = DataBlock { isConstant: true };
            fill(block, layouts.size(c.type), 0);
            let at = add(block);
            putValue(block, 0, c.type, c.value!);
            return at;
        });
    }

    method(int) caseBlock(type: Type, which: CaseSymbol) {
        return blockOf("cas ${type.id} ${which.index}", () => {
            let block = fixedObject(typeBlock(type), CASE_DATA);
            put(block, CASE_TAG, which.index, 8);
            return add(block);
        });
    }

    // --- Descriptions des types ---

    // `drop` : la fonction qui relâche ce que contient un objet de ce type, ou NONE.
    private method(int) describe(name: string, drop: int, number: int) {
        let block = DataBlock { };
        fill(block, if (isLeakCheck) TYPE_HELD + 8 else if (hasTasks) TYPE_DEEP + 8 else TYPE_SIZE + 8, 0);
        let at = add(block);
        described.push(at);
        if (drop != NONE) { block.links.push(Link { at: TYPE_DROP, function: drop }); }
        put(block, TYPE_NUMBER, number, 8);
        // Le nom est lui-même un objet de type « string ».
        block.links.push(Link { at: TYPE_NAME, base: if (name == "string") nameOfText(at) else literal(name) });
        return at;
    }
    private method(int) nameOfText(type: int) {
        known["type string"] = type;
        return literal("string");
    }

    method(int) typeBlock(type: Type) {
        return blockOf("type ${type.id}", () => {
            let name = typeName(type);
            let made = (drop: (TypeWriter) => void) => describe(name, function("vide ${type.id}", "fin de ${name}", r => drop(typeWriter(r))), 0);
            match (type.shape) {
                List(element) => {
                    let at = made(t => t.writeDropList(type));
                    if (hasTasks) {
                        put(blocks[at], TYPE_ITEM, layouts.size(element), 8);
                        put(blocks[at], TYPE_DEEP, if (!needsCopy(element)) 0 else if (isOneObject(element)) 2 else 1, 8);
                    }
                    return describeCopy(at, LIST_SIZE, "${type.id}", c => c.writeList(type), h => h.writeList(type));
                }
                Map => return describeCopy(made(t => t.writeDropMap(type)), MAP_SIZE, "${type.id}", c => c.writeMap(type), h => h.writeMap(type));
                Enum => {
                    let s = type.symbol!;
                    return describeCopy(made(t => t.writeDropCases(s)), layouts.objectSize(s), "${type.id}", c => c.writeCases(s), h => h.writeCases(s));
                }
                else => return classBlock(type.symbol!);
            }
        });
    }

    // Ce qu'il faut savoir d'un objet de ce type pour le recopier dans une autre tâche. `write` : la fonction qui remplace ce que contient la
    // copie par d'autres copies ; null s'il n'y a rien à remplacer. `hold` : avec --leak-check, celle qui dit ce qu'il retient. Renvoie `at`.
    private method(int) describeCopy(at: int, size: int, key: string, write: ((CopyCode) => void)?, hold: ((HeldCode) => void)?) {
        if (isLeakCheck && hold != null) {
            blocks[at].links.push(Link { at: TYPE_HELD, function: function("tient ${key}", "ce que tient ${key}", r => hold(HeldCode { w: writer(r, 0) })) });
        }
        if (!hasTasks) { return at; }
        put(blocks[at], TYPE_SIZE, size, 8);
        if (write != null) {
            blocks[at].links.push(Link { at: TYPE_COPY, function: function("recopie ${key}", "recopie de ${key}", r => write(CopyCode { w: writer(r, 0) })) });
        }
        return at;
    }

    // De même pour une struct ou un tableau de taille fixe, rangés dans un autre objet.
    method(int) innerCopy(type: Type) {
        return function("recopie ${type.id}", "recopie de ${typeName(type)}", r => CopyCode { w: writer(r, 0) }.writeInner(type));
    }

    // Ce que devient la copie d'un objet auquel il manque une adresse du C : son destructeur ne doit pas y toucher.
    method(int) lostBlock(s: TypeSymbol) {
        let at = blockOf("perdu ${s.type.id}", () => describe(typeName(s.type), NONE, numberOf(s)));
        let block = blocks[at];
        if (block.links.length == 1) { fillClass(at, s, false); }
        return at;
    }

    private method(int) classBlock(s: TypeSymbol) {
        let at = describe(typeName(s.type), NONE, numberOf(s));
        known["type ${s.type.id}"] = at;        // elle peut se contenir
        madeClasses.push(s);
        fillClass(at, s, true);
        return at;
    }

    // `isWhole` : ses objets ont leur destructeur, s'il y en a un.
    private method fillClass(at: int, s: TypeSymbol, isWhole: bool) {
        let isInFamily = s.isInFamily();
        let own = s.ownFields();
        var part = NONE;
        if (own.any(f => f.isWeak() || hasRefs(f.type)) || !isInFamily && s.hasRefs) {
            part = function("vide ${s.type.id}", "fin de ${s.name()}",
                r => typeWriter(r).writeDropFields(own, f => layouts.offset(s, f)));
        }
        let drop = if (!s.hasRefs) NONE else if (isInFamily) engine("dropParts") else part;
        let links = blocks[at].links;
        if (drop != NONE) { links.push(Link { at: TYPE_DROP, function: drop }); }
        describeCopy(at, layouts.objectSize(s), "${s.type.id}", if (s.fields.any(f => f.isWeak() || needsCopy(f.type))) c => c.writeClass(s) else null,
            if (s.hasRefs) h => h.writeClass(s) else null);
        let owner = s.line().find(c => c.cleanup != null);
        if (owner != null && isWhole) {
            let cleanup = owner.cleanup!;
            let file = files[owner.module.rank];
            links.push(Link { at: TYPE_DESTRUCTOR, function: if (isInFamily) engine("finishParts") else body(cleanup) });
            links.push(Link { at: TYPE_WHERE, base: literal(placeOf(file, cleanup.decl.name.span)) });
        }
        if (isInFamily) {
            if (let parent = s.parent) { links.push(Link { at: TYPE_PARENT, base: typeBlock(parent.type) }); }
            if (part != NONE) { links.push(Link { at: TYPE_DROP_PART, function: part }); }
            if (let cleanup = s.cleanup) { links.push(Link { at: TYPE_FINISH_PART, function: body(cleanup) }); }
        }
        if (s.line().any(c => c.isCopied)) {
            links.push(Link { at: TYPE_TWIN, function: function("copie ${s.type.id}", "copie de ${s.name()}", r => typeWriter(r).writeTwin(s)) });
        }
    }

    // La boîte où vit une variable partagée avec une fonction x => ...
    method(int) boxType(x: Variable) {
        return blockOf("boîte ${x.type.id} ${x.isWeak} ${x.name}", () => {
            let isCounted = x.isWeak || hasRefs(x.type);
            let drop = if (!isCounted) NONE else function("boîte ${x.type.id} ${x.isWeak}", "fin de variable",
                r => typeWriter(r).writeDropValue(x.type, HEAD, x.isWeak));
            return describeCopy(describe("variable ${x.name}", drop, 0), HEAD + roundUp(layouts.size(x.type), 8), "variable ${x.type.id} ${x.isWeak}",
                if (x.isWeak || needsCopy(x.type)) c => c.writeValue(x.type, HEAD, x.isWeak) else null,
                if (isCounted) h => h.writeValue(x.type, HEAD, x.isWeak) else null);
        });
    }

    // L'objet qui transporte une erreur lancée.
    method(int) errorType(type: Type) {
        return blockOf("erreur ${type.id}", () => {
            thrownTypes.push(type);
            let drop = if (!hasRefs(type)) NONE else function("erreur ${type.id}", "fin de ${typeName(type)}",
                r => typeWriter(r).writeDropValue(type, ERROR_VALUE, false));
            let at = describe(typeName(type), drop, 0);
            blocks[at].links.push(Link { at: TYPE_SHOW, function: function("montre erreur ${type.id}", "texte de ${typeName(type)}",
                r => typeWriter(r).writeShowError(type)) });
            return describeCopy(at, ERROR_VALUE + roundUp(layouts.size(type), 8), "erreur ${type.id}",
                if (needsCopy(type)) c => c.writeValue(type, ERROR_VALUE, false) else null,
                if (hasRefs(type)) h => h.writeValue(type, ERROR_VALUE, false) else null);
        });
    }

    // --- Fonctions que demande un type ---

    // Combien de références contient une valeur de ce type, au plus.
    method(int) countRefs(type: Type) {
        if (!hasRefs(type)) { return 0; }
        return match (type.shape) {
            Struct => type.symbol!.fields.map(f => if (f.isWeak()) 1 else countRefs(f.type)).sum();
            Fixed(element, count) => count * countRefs(element);
            Nullable(base) => countRefs(base);
            else => 1;
        };
    }

    method(int) references(type: Type, isKept: bool) {
        return function("références ${type.id} ${isKept}", "références de ${typeName(type)}", r => typeWriter(r).writeReferences(type, isKept));
    }
    method(int) equality(type: Type) {
        return function("égalité ${type.id}", "égalité de ${typeName(type)}", r => typeWriter(r).writeEquality(type));
    }
    method(int) hash(type: Type) { return function("résumé ${type.id}", "résumé de ${typeName(type)}", r => typeWriter(r).writeHash(type)); }
    method(int) show(type: Type) { return function("montre ${type.id}", "texte de ${typeName(type)}", r => typeWriter(r).writeShow(type)); }

    method(int) mapSearch(key: Type) {
        if (isStruct(key)) { return function("cherche ${key.id}", "cherche ${typeName(key)}", r => typeWriter(r).writeSearch(key)); }
        return engine(if (isText(key)) "findText" else if (isObject(key)) "findObject" else "findInt");
    }
    method(int) mapPlace(key: Type) {
        if (isStruct(key)) { return function("place ${key.id}", "place de ${typeName(key)}", r => typeWriter(r).writePlace(key)); }
        return engine(if (isText(key)) "placeText" else if (isObject(key)) "placeObject" else "placeInt");
    }

    // Lire ou écrire en JSON une valeur de ce type : voir m_json.gp.
    method(int) jsonReader(type: Type) {
        return function("lit ${type.id}", "lecture de ${typeName(type)}", r => JsonCode { w: writer(r, 0) }.writeReader(type));
    }
    method(int) jsonWriter(type: Type) {
        return function("écrit ${type.id}", "écriture de ${typeName(type)}", r => JsonCode { w: writer(r, 0) }.writeWriter(type));
    }
    // Ces noms, l'un après l'autre.
    method(int) nameTable(names: string[]) {
        return blockOf("noms ${names.join("\n")}", () => {
            let block = DataBlock { };
            fill(block, names.length * 8, 0);
            for (let i, name in names) { block.links.push(Link { at: i * 8, base: literal(name) }); }
            return add(block);
        });
    }

    // --- Fonctions x => ... ---

    // Où cette fonction range ce qu'elle garde ; la traduit si c'est la première fois.
    method(Layout) lambda(l: Lambda, v: Value, w: Writer) {
        let known = lambdas[l];
        if (known != null) { return known.layout; }
        let layout = Layout { size: CAPTURES };
        let selfType = w.selfType;
        if (l.usesThis) { layout.add(layouts.size(selfType!), layouts.align(selfType!)); }
        for (let c in l.captures) { if (c.isShared) { layout.add(8, 8); } else { layout.add(layouts.size(c.type), layouts.align(c.type)); } }
        layout.size = roundUp(layout.size, 8);
        let label = "fonction (${w.file.path}:${w.file.places.row(v.span) + 1})";
        let file = w.file;
        let owner = w.owner;
        let rank = w.r.file;
        let isWrapped = w.isWrapped;
        let result = elementOf(v.type);
        let number = lambdas.length;
        let code = function("fonction ${number}", label, r => {
            let inner = writer(r, file);
            inner.owner = owner;
            inner.selfType = selfType;
            inner.isWrapped = isWrapped;
            locate(inner, rank, v.span, result);
            writeLambdaCode(inner, l, layout, result);
        });
        lambdas[l] = LambdaInfo { layout: layout, label: label, code: code, selfType: if (l.usesThis) selfType else null };
        return layout;
    }

    method(int) lambdaCode(l: Lambda) { return lambdas[l]!.code; }

    method(int) lambdaType(l: Lambda) {
        let info = lambdas[l]!;
        if (info.type != NONE) { return info.type; }
        let kept = l.captures.filter(c => c.isShared || hasRefs(c.type));
        let hasDrop = kept.length > 0 || info.selfType != null && hasRefs(info.selfType!);
        info.type = describe(info.label, if (hasDrop) function("fonction ${info.code} fin", "fin de ${info.label}", r => writeLambdaDrop(r, l, info)) else NONE, 0);
        let isDeep = l.captures.any(c => c.isShared || needsCopy(c.type)) || info.selfType != null && needsCopy(info.selfType!);
        return describeCopy(info.type, info.layout.size, info.label + " ${info.code}", if (isDeep) c => c.writeLambda(l, info.layout, info.selfType) else null,
            if (hasDrop) h => h.writeLambda(l, info.layout, info.selfType) else null);
    }

    // La seule valeur d'une fonction qui ne garde rien.
    method(int) functionBlock(l: Lambda) {
        let info = lambdas[l]!;
        if (info.value != NONE) { return info.value; }
        let block = fixedObject(lambdaType(l), CAPTURES);
        block.links.push(Link { at: CODE, function: info.code });
        info.value = add(block);
        return info.value;
    }

    private method writeLambdaCode(w: Writer, l: Lambda, layout: Layout, result: Type) {
        let r = w.r;
        receiveResult(w, result);
        let kept = receive(w, program.types.intType, false).r;
        for (let x in l.variables) { w.house(x, Home { got: receive(w, x.type, false) }); }
        // Ce qu'elle garde est emprunté à la fonction elle-même, que l'appelant garde en vie.
        var i = 0;
        let next = () => { i++; return Spot { base: kept, offset: layout.offsets[i - 1] }; };
        if (l.usesThis) {
            w.self = w.loadFrom(next(), w.selfType!);
            w.show("this", w.selfType!, false, Home { got: w.self });
        }
        for (let c in l.captures) {
            let at = next();
            w.house(c, if (c.isShared) Home { got: Got { r: r.load(at) }, isBox: true } else Home { got: w.loadFrom(at, c.type) });
        }
        let block = l.statements;
        if (block != null) {
            if (!StatementWriter { w: w }.writeBlock(block)) { r.leave(NONE); }
            return;
        }
        w.line(l.value!.span);
        if (isVoid(result)) {
            w.write(l.value!, true);
            w.releaseTemps(0);
            r.leave(NONE);
            return;
        }
        let got = w.writeOwned(l.value!);
        if (isBig(result)) { w.copyBytes(Spot { base: w.resultAt }, got.at, w.sizeOf(result)); }
        let value = if (isBig(result)) NONE else if (w.temps.length > 0) r.copyOf(got.r) else got.r;
        w.releaseTemps(0);
        r.leave(value);
    }

    // La dernière variable déclarée d'abord, comme à la fin d'un bloc.
    private method writeLambdaDrop(r: Routine, l: Lambda, info: LambdaInfo) {
        let w = writer(r, 0);
        let layout = info.layout;
        let object = receive(w, program.types.intType, false).r;
        let skipped = if (l.usesThis) 1 else 0;
        let order = l.captures.copy();
        order.sortDownBy(c => c.span.start);
        for (let c in order) {
            let at = Spot { base: object, offset: layout.offsets[l.captures.indexOf(c)! + skipped] };
            if (c.isShared) { w.releaseAddress(r.load(at)); }
            else if (hasRefs(c.type)) { w.release(c.type, w.loadFrom(at, c.type)); }
        }
        if (let selfType = info.selfType) { w.release(selfType, w.loadFrom(Spot { base: object, offset: layout.offsets[0] }, selfType)); }
        r.leave(r.number(0));
    }

    // --- Lancer le programme ---

    private method writeStart(r: Routine) {
        let main = program.main!;
        let w = writer(r, main.module.rank);
        w.run("begin", [receive(w, program.types.intType, false).r]);
        writeLibraries(r);
        let used = writeStarts(w);
        let args: int[] = [];
        if (main.params.length > 0) { args.push(w.engine("programArgs", [w.typeBlock(main.params[0])])); }
        let code = r.copyOf(r.number(0));
        r.call(if (isInt(main.result)) code else NONE, body(main), args);
        if (main.risk.isReal && hasThrow) {
            let fine = r.label();
            r.branchNumber(Test.Equal, r.load(thrown()), 0, fine);
            w.run("reportUncaught", [r.number(0)]);
            if (hasTasks) { w.run("leaveProgram", [r.number(101)]); r.stop(); } else { r.copy(code, r.number(101)); }
            r.place(fine);
        }
        for (let list in args) { w.releaseAddress(list); }
        writeClosing(w, used);
        w.run("endProgram", [code]);
        r.stop();
    }

    // Ce qui suit « main », ou un test.
    private method writeClosing(w: Writer, used: ConstantSymbol[]) {
        if (hasTasks) {
            w.run("finishTasks", []);
            w.r.call(NONE, staticsEnd(), []);
        } else { writeEnd(w, used); }
        if (isLeakCheck) { writeLeakReport(w); }
    }

    // --- Les champs « static » d'une tâche ---

    // Chaque tâche a les siens, qui partent d'une copie de ceux de la tâche qui la lance, et les vide quand elle est finie.
    private method(ConstantSymbol[]) copiedStatics() {
        return typed.statics.filter(c => statics.contains(c) && !c.module.isLibrary);
    }
    private method(Layout) staticsLayout() {
        let layout = Layout { };
        for (let c in copiedStatics()) { layout.add(layouts.size(c.type), layouts.align(c.type)); }
        return layout;
    }

    // Renvoie l'adresse de la copie, ou 0 s'il n'y a rien à copier.
    method(int) staticsCopy() {
        return finalFunction("copie des champs static", "copie des champs static", r => {
            let layout = staticsLayout();
            if (layout.size == 0) { r.leave(r.number(0)); return; }
            let copies = CopyCode { w: writer(r, 0) };
            let to = copies.w.engine("take", [r.number(layout.size)]);
            for (let i, c in copiedStatics()) { copies.copyFrom(spotOf(c), Spot { base: to, offset: layout.offsets[i] }, c.type, c.isWeak()); }
            r.leave(to);
        });
    }
    // Range cette copie à la place des champs de la tâche qui commence.
    method(int) staticsPlace() {
        return finalFunction("départ des champs static", "départ des champs static", r => {
            let w = writer(r, 0);
            let from = receive(w, program.types.intType, false).r;
            let layout = staticsLayout();
            for (let i, c in copiedStatics()) { w.copyBytes(spotOf(c), Spot { base: from, offset: layout.offsets[i] }, layouts.size(c.type)); }
            w.run("give", [from, r.number(layout.size)]);
            r.leave(NONE);
        });
    }
    method(int) staticsEnd() {
        return finalFunction("fin des champs static", "fin des champs static", r => { writeEnd(writer(r, 0), copiedStatics()); r.leave(NONE); });
    }

    // Donne leur valeur de départ aux champs « static » dont le programme se sert.
    private method(ConstantSymbol[]) writeStarts(w: Writer) {
        let used = typed.statics.filter(c => statics.contains(c));
        for (let c in used) { if (!isFixedValue(c.value!)) { w.storeTo(spotOf(c), writeStartValue(w, c), c.type); } }
        return used;
    }

    // Avec « gallop test » : voir runtime/engine/tests.gp.
    private method writeTests(r: Routine) {
        let w = writer(r, 0);
        w.run("begin", [receive(w, program.types.intType, false).r]);
        writeLibraries(r);
        let isSingle = typed.tests.all(t => t.symbol.module.rank == 0);
        let table = blockOf("tests", () => add(DataBlock { }));
        let block = blocks[table];
        block.links.clear();
        fill(block, typed.tests.length * 24, 0);
        for (let i, t in typed.tests) {
            block.links.push(Link { at: i * 24, base: literal(t.symbol.decl.name.text) });
            if (!isSingle) { block.links.push(Link { at: i * 24 + 8, base: literal(files[t.symbol.module.rank].path) }); }
            block.links.push(Link { at: i * 24 + 16, function: body(t.symbol) });
        }
        let run = finalFunction("lance un test", "lance un test", r => writeTest(r));
        w.run("endProgram", [w.engine("runTests", [w.block(table), r.number(typed.tests.length), r.function(run)])]);
        r.stop();
    }

    // Un test a son propre processus : il part de champs « static » tout neufs.
    private method writeTest(r: Routine) {
        let w = writer(r, 0);
        let test = receive(w, program.types.intType, false).r;
        let used = writeStarts(w);
        r.callAt(NONE, r.load(Spot { base: test, offset: 16 }), []);
        if (hasThrow) {
            let fine = r.label();
            r.branchNumber(Test.Equal, r.load(thrown()), 0, fine);
            w.run("reportUncaught", [r.number(0)]);
            r.place(fine);
        }
        writeClosing(w, used);
        r.leave(NONE);
    }
    private method(Spot) spotOf(c: ConstantSymbol) { return Spot { base: blockBase(staticBlock(c)) }; }

    private method(Got) writeStartValue(w: Writer, c: ConstantSymbol) {
        let got = w.finishCall(c.type, Risk { }, [], (to, all) => w.r.call(to, startOf(c), all));
        if (got.key != 0) { w.disown(got.key); }
        return got with { key: 0 };
    }

    // Quand « main » est terminé, les objets que gardent les champs « static » disparaissent : voir c_program.gp.
    private method writeEnd(w: Writer, used: ConstantSymbol[]) {
        let r = w.r;
        let all = used.filter(c => c.isWeak() || hasRefs(c.type));
        all.reverse();
        let kept = all.filter(c => !c.isWeak() && mayHoldObject(c.type, []));
        if (kept.length > 0 && typed.types.any(t => t.symbol.cleanup != null)) {
            let rounds = r.copyOf(r.number(0));
            r.depth++;
            let top = r.label();
            r.place(top);
            let before = r.load(engineSpot("destroyed"));
            r.applyTo(rounds, Step.Add, rounds, r.number(1));
            for (let c in kept) {
                let old = w.copied(w.loadFrom(spotOf(c), c.type), c.type);
                w.storeTo(spotOf(c), writeStartValue(w, c), c.type);
                w.release(c.type, old);
                let fine = r.label();
                r.branchNumber(Test.NotEqual, rounds, ROUNDS, fine);
                r.branch(Test.Equal, r.load(engineSpot("destroyed")), before, fine);
                let file = files[c.module.rank];
                w.run("panic", [w.literal("Les destructeurs rangent sans fin de nouveaux objets dans les champs « static »."),
                    w.literal(placeOf(file, c.decl.name.span))]);
                r.place(fine);
            }
            r.branch(Test.NotEqual, r.load(engineSpot("destroyed")), before, top);
            r.depth--;
        }
        for (let c in all) { w.release(c.type, w.loadFrom(spotOf(c), c.type), c.isWeak()); }
    }

    // Les objets jamais libérés, type par type. La liste des types s'allonge jusqu'à la fin : voir run.
    private method writeLeakReport(w: Writer) {
        w.run("endCaches", []);
        let table = blockOf("types", () => add(DataBlock { }));
        let block = blocks[table];
        block.links.clear();
        block.bytes.clear();
        fill(block, described.length * 8 + 8, 0);
        for (let i, type in described) { block.links.push(Link { at: i * 8, base: type }); }
        w.run("reportLeaks", [w.block(table)]);
    }
}

// Note les méthodes que cette classe remplace, dans celles dont elle hérite.
method markReplaced(c: TypeSymbol) {
    for (let m in c.methods) { if (m.decl.isAbstract) { m.isReplaced = true; } }
    for (let parent in c.line().slice(1)) {
        for (let m in parent.methods) {
            if (!m.decl.isPrivate && !m.decl.isStatic && implementationOf(c, m) != m) { m.isReplaced = true; }
        }
    }
}

// Une valeur de ce type peut-elle garder un objet en vie ? `seen` : les types déjà examinés.
method(bool) mayHoldObject(type: Type, seen: Type[]) {
    if (!hasRefs(type) || seen.contains(type)) { return false; }
    seen.push(type);
    let symbol = type.symbol;
    return match (type.shape) {
        Class, Interface, Function => true;
        Struct => symbol!.fields.any(f => !f.isWeak() && mayHoldObject(f.type, seen));
        Enum => symbol!.cases.any(c => c.fields.any(f => mayHoldObject(f.type, seen)));
        Nullable(base) => mayHoldObject(base, seen);
        List(element) => mayHoldObject(element, seen);
        Fixed(element, _) => mayHoldObject(element, seen);
        Map(value, key) => mayHoldObject(value, seen) || mayHoldObject(key, seen);
        else => false;
    };
}
