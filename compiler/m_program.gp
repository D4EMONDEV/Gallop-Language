// Traduit le programme entier en code machine : un exécutable pour Linux et les processeurs x86-64, écrit sans compilateur C.
//
// Rien n'est écrit d'avance. On part de la fonction qui lance le programme ; chaque fonction, chaque texte et chaque description de type
// dont elle a besoin reçoit un numéro, puis son tour vient. Ce dont personne ne se sert n'est donc pas dans l'exécutable, qu'il vienne du
// programme ou du moteur (runtime/engine/).
import declarations;
import display;
import m_elf;
import m_foreign;
import m_ir;
import m_json;
import m_layout;
import m_registers;
import m_select;
import m_statements;
import m_types;
import m_writer;
import m_x64;
import c_program;
import c_risks;
import externs;
import ownership;
import source;
import type;
import typed;

// Ce que ce générateur ne sait pas encore traduire.
exception NotYet {
    what: string;
    where: string;
    method(string) toString() { return "pas encore en code machine : ${what} (${where})"; }
}

private let IMMORTAL = 0x40000000;      // le compteur de ce qui n'est jamais libéré : il peut monter et descendre sans rien changer
private let ONE_WEAK = 256;
private let ENTRY = 0;                  // la fonction par où commence le programme
private let START = 1;                  // celle qu'elle appelle
private let ROUNDS = 1000;
private let ENGINE_ROOM = 8192;

// Une fonction qui attend d'être écrite.
private struct Task {
    id: int;
    name: string;
    asked: string = "";                 // la ligne du programme qui l'a demandée, directement ou non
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
    let isTest: bool;                   // lance les tests au lieu de « main »
    let files: SourceFile[];
    let layouts: Layouts = Layouts { };
    let classes: TypeSymbol[];
    let hasThrow: bool;
    let applied: Risk;                  // celui de n'importe quelle fonction rangée dans une valeur
    let texts: Risk;                    // et de n'importe quel « toString »
    let blocks: DataBlock[] = [];
    private let machine: Machine = Machine { };
    private var starts: int[] = [-1, -1];       // où commence chaque fonction
    private var tasks: Task[] = [];
    var asked: string = "";                     // la ligne du programme que l'on traduit
    private var testRunner: int = NONE;         // la fonction qui lance un test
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
    private let shared: MethodSymbol[];         // les fonctions et les variables des bibliothèques déjà compilées
    private let hasLibraries: bool;
    private let isTraced: bool = getEnv("GALLOP_TRACE") != null;     // pour chercher une faute : montre les instructions simples

    constructor(program: Declarations, typed: TypedProgram, isLeakCheck: bool, isTest: bool) {
        this.program = program;
        this.typed = typed;
        this.isLeakCheck = isLeakCheck;
        this.isTest = isTest;
        files = program.modules.map(m => SourceFile {
            path: m.source.path, text: m.source.text, places: Places(m.source.text), isLibrary: m.isLibrary
        });
        classes = typed.types.map(t => t.symbol).filter(s => s.isClass());
        for (let c in classes) { markReplaced(c); }
        let risks = RiskFinder { typed: typed, hasTasks: false };
        if (program.hasThrow) { risks.run(); }
        hasThrow = program.hasThrow;
        applied = risks.applied;
        texts = risks.texts;
        for (let i, c in classes) { classNumbers[c] = i + 1; }
        shared = typed.foreign.filter(m => m.decl.header!.isShared());
        hasLibraries = program.modules.any(m => m.tree.externs.any(e => e.isShared()));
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
        catch (e: NotYet) {
            tasks.clear();          // elles se servent de ce générateur : l'un retiendrait l'autre
            throw e;
        }
    }

    private method(int[]) build() {
        var count = -1;
        while (count != statics.length) {       // finir le programme peut demander d'autres champs « static »
            count = statics.length;
            translate(Task { id: START, name: "début", write: r => { if (isTest) { writeTests(r); } else { writeStart(r); } } });
            while (tasks.length > 0) { translate(tasks.pop()); }
        }
        starts[ENTRY] = machine.code.length;
        if (hasLibraries) {
            writeEntry();
            return executable(machine, starts, blocks, ENTRY, linked(NEEDED.copy(), ["libc.so.6", "libdl.so.2"], neededBlock(), b => add(b)));
        }
        machine.raw([0x48, 0x89, 0xE7, 0x48, 0x83, 0xE4, 0xF0]);        // rdi = rsp, puis rsp devient un multiple de 16
        machine.call(START);
        return executable(machine, starts, blocks, ENTRY, null);
    }

    private method translate(task: Task) {
        asked = task.asked;
        let r = Routine { name: task.name, id: task.id };
        let write = task.write;
        write(r);
        r.finish();
        if (isTraced) { eprintln(r.toText()); }
        let al = Allocator { r: r };
        al.run();
        while (machine.code.length % 16 != 0) { machine.byte(0xCC); }
        starts[task.id] = machine.code.length;
        Selector { m: machine, r: r, al: al }.run();
        if (isTraced) { eprintln("=> ${(0x401000 + starts[task.id]).toHex()} ${task.name}"); }
    }

    // Le numéro de cette fonction, qui sera écrite plus tard si c'est la première fois qu'on la demande.
    private method(int) function(key: string, name: string, write: (Routine) => void) {
        let known = functions[key];
        if (known != null) { return known; }
        let id = starts.length;
        starts.push(-1);
        functions[key] = id;
        tasks.push(Task { id: id, name: name, asked: asked, write: write });
        return id;
    }

    private method(int) numberOf(m: MethodSymbol) {
        methodNumbers[m] ??= methodNumbers.length + 1;
        return methodNumbers[m]!;
    }

    method(Writer) writer(r: Routine, rank: int) { return Writer { gen: this, r: r, file: files[rank] }; }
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
        let m = engines[name];
        if (m == null) { throw NotYet { what: "« ${name} » manque au moteur", where: "runtime/engine/" }; }
        return body(m);
    }

    method(bool) isMachine(m: MethodSymbol) { return m.module.isLibrary && m.decl.header != null && m.decl.header!.file.text == "machine.h"; }

    // La fonction à appeler pour cette méthode d'un objet de type `from`.
    method(int) chosen(target: MethodSymbol, from: TypeSymbol) {
        if (target.decl.isPrivate || !isChosenLater(target)) { return body(target); }
        if (from.isClass() && !target.decl.isAbstract) {
            // La classe est connue : il n'y a de choix à faire que si une autre, qui en hérite, remplace la méthode.
            let isReplaced = from.hasHeirs && classes.any(c => c.isKindOf(from) && implementationOf(c, target) != target);
            if (!isReplaced) { return body(target); }
        }
        return function("choix ${numberOf(target)}", "choix de ${target.name()}", r => writeChoice(r, target));
    }

    // Les classes dont un objet peut être une valeur de ce type : voir c_writer.gp.
    method(TypeSymbol[]) classesOf(s: TypeSymbol) {
        if (s.isClass() && !s.isInFamily()) { return [s]; }
        return classes.filter(c => c.isKindOf(s) && (!c.decl.isAbstract || c.constructors.length > 0));
    }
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
        w.follow(s.decl.name.span);
        w.inConstructor = isConstructor;
        w.isPart = isConstructor && owner!.isInFamily();
        w.owner = owner;
        w.selfType = s.host ?? owner?.type;
        w.isChanging = s.changedAt != null;
        if (!isConstructor) { receiveResult(w, s.result); }
        if (s.host != null || owner != null && (!isConstructor || w.isPart) && !s.decl.isStatic) {
            w.self = receive(w, w.selfType!, w.isChanging);
        }
        for (let x in m.params) { w.homes[x] = Home { got: receive(w, x.type, false) }; }
        if (w.isPart) { if (owner!.needsSuper()) { w.done = r.copyOf(r.number(0)); } }
        else if (isConstructor && owner != null) { writeNewObject(w, owner); }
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
        let all = classesOf(s);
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
                w.run("panic", [w.literal("« ${m.name()} » est appelée sur un objet « ${all[0].label} » dont la création a échoué"),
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
        return Spot { base: blockBase(blockOf("liens", () => add(DataBlock { empty: shared.length * 8 }))), offset: shared.indexOf(m)! * 8 };
    }

    method(int) structToC(s: TypeSymbol) {
        return function("vers le C ${s.type.id}", "${s.name()} vers le C", r => foreignCode(r, s.module.rank).writeStructToC(s));
    }
    method(int) structFromC(s: TypeSymbol) {
        return function("depuis le C ${s.type.id}", "${s.name()} depuis le C", r => foreignCode(r, s.module.rank).writeStructFromC(s));
    }

    // La fonction donnée au C pour ce paramètre, à la place de `code`.
    method(int) callback(code: int, target: MethodSymbol, i: int, where: string) {
        let type = underlying(target.params[i]);
        let ref = target.decl.params[i].type!;
        return function("rappel ${code} ${numberOf(target)} ${i}", "fonction donnée à ${target.name()}", r => foreignCode(r, 0).writeCallback(code, type, ref, where));
    }

    private method(int) neededBlock() {
        return blockOf("bibliothèque du C", () => {
            let block = DataBlock { };
            fill(block, NEEDED.length * 8, 0);
            return add(block);
        });
    }

    // Charge les bibliothèques, avant quoi que ce soit d'autre.
    private method writeLibraries(r: Routine) {
        if (!hasLibraries) { return; }
        writer(r, 0).run("openLibraries", [writer(r, 0).block(neededBlock())]);
        for (let m in program.modules) {
            let w = writer(r, m.rank);
            for (let e in m.tree.externs) {
                if (!e.isShared()) { continue; }
                let name = w.literal(e.file.text);
                let library = w.engine("loadLibrary", [name, w.where(e.file.span)]);
                for (let f in shared) {
                    if (f.decl.header! != e) { continue; }
                    r.store(linkOf(f), w.engine("findSymbol", [library, name, w.literal(f.name()), w.where(f.decl.name.span)]));
                }
            }
        }
    }

    // Le début d'un programme lancé par ld.so. Comme le font ceux du compilateur C, il laisse la bibliothèque du C se préparer ; c'est elle qui
    // appelle ensuite la suite, avec le nombre d'arguments dans rdi et leur liste dans rsi, à 8 octets de ce que Linux a donné.
    private method writeEntry() {
        let m = machine;
        m.raw([0x31, 0xED, 0x49, 0x89, 0xD1, 0x5E, 0x48, 0x89, 0xE2]);  // rbp = 0, r9 = rdx, rsi = le nombre d'arguments, rdx = leur liste
        m.raw([0x48, 0x83, 0xE4, 0xF0, 0x50, 0x54]);                    // la pile devient un multiple de 16, et son adresse est le septième argument
        m.raw([0x45, 0x31, 0xC0, 0x31, 0xC9]);                          // r8 = 0, rcx = 0 : rien à lancer avant ni après
        m.raw([0x48, 0x8D, 0x3D, 8, 0, 0, 0]);                          // rdi = la suite, 8 octets après cette instruction
        m.raw([0xFF, 0x14, 0x25]);                                      // appelle __libc_start_main
        m.holes.push(Hole { at: m.code.length, block: neededBlock(), offset: (NEEDED.length - 1) * 8 });
        m.four(0);
        m.byte(0xF4);
        m.raw([0x48, 0x8D, 0x7E, 0xF8, 0x48, 0x83, 0xEC, 8]);           // rdi = rsi - 8, et rsp redevient un multiple de 16
        m.call(START);
    }

    // --- Champs « static » ---

    method(int) staticBlock(c: ConstantSymbol) {
        let known = statics[c];
        if (known != null) { return known; }
        let block = DataBlock { };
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

    method(Spot) textTop() { return engineSpot("textTop"); }    // la fin du texte en construction

    // De la place à zéro pour le moteur.
    method(int) engineRoom() { return blockOf("moteur", () => add(DataBlock { empty: ENGINE_ROOM })); }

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
                let step = layouts.size(elementOf(type));
                for (let i, e in elements) { putValue(block, at + i * step, elementOf(type), e); }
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

    // --- Blocs de données ---

    private method(int) add(block: DataBlock) { blocks.push(block); return blocks.length - 1; }
    private method fill(block: DataBlock, size: int, value: int) { while (block.bytes.length < size) { block.bytes.push(value); } }
    private method put(block: DataBlock, at: int, value: int, size: int) { for (let i in 0..<size) { block.bytes[at + i] = value >> 8 * i & 0xFF; } }

    // Le début d'un objet qui fait partie de l'exécutable.
    private method(DataBlock) fixedObject(type: int, size: int) {
        let block = DataBlock { };
        fill(block, size, 0);
        put(block, 0, IMMORTAL, 4);
        put(block, 4, ONE_WEAK, 4);
        block.links.push(Link { at: 8, base: type });
        return block;
    }

    method(int) textType() {
        return blockOf("type string", () => describe("string", NONE, 0));
    }

    // Un bloc que l'on n'écrit qu'une fois.
    private method(int) blockOf(key: string, make: () => int) {
        let found = known[key];
        if (found != null) { return found; }
        let made = make();
        known[key] = made;
        return made;
    }

    // Un texte écrit dans le programme.
    method(int) literal(text: string) {
        return blockOf("texte ${text}", () => {
            let bytes = text.toBytes();
            let block = fixedObject(textType(), TEXT_DATA + bytes.length + 1);
            put(block, TEXT_LENGTH, bytes.length, 8);
            put(block, TEXT_CHARS, text.length, 8);
            for (let i, b in bytes) { block.bytes[TEXT_DATA + i] = b; }
            return add(block);
        });
    }

    method(int) constant(c: ConstantSymbol) {
        return blockOf("constante ${c.module.rank} ${c.label()}", () => {
            let block = DataBlock { };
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
        fill(block, TYPE_SIZE + 8, 0);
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
            match (type.shape) {
                List => return describe(typeName(type), function("vide ${type.id}", "fin de ${typeName(type)}", r => typeWriter(r).writeDropList(type)), 0);
                Map => return describe(typeName(type), function("vide ${type.id}", "fin de ${typeName(type)}", r => typeWriter(r).writeDropMap(type)), 0);
                Enum => return describe(typeName(type), function("vide ${type.id}", "fin de ${typeName(type)}", r => typeWriter(r).writeDropCases(type.symbol!)), 0);
                else => return classBlock(type.symbol!);
            }
        });
    }

    private method(int) classBlock(s: TypeSymbol) {
        let isInFamily = s.isInFamily();
        let own = s.ownFields();
        var part = NONE;
        if (own.any(f => f.isWeak() || hasRefs(f.type)) || !isInFamily && s.hasRefs) {
            part = function("vide ${s.type.id}", "fin de ${s.name()}",
                r => typeWriter(r).writeDropFields(own, f => layouts.offset(s, f)));
        }
        let drop = if (!s.hasRefs) NONE else if (isInFamily) engine("dropParts") else part;
        let at = describe(typeName(s.type), drop, numberOf(s));
        let links = blocks[at].links;
        put(blocks[at], TYPE_SIZE, layouts.objectSize(s), 8);
        known["type ${s.type.id}"] = at;        // elle peut se contenir
        let owner = s.line().find(c => c.cleanup != null);
        if (owner != null) {
            let cleanup = owner.cleanup!;
            let file = files[owner.module.rank];
            links.push(Link { at: TYPE_DESTRUCTOR, function: if (isInFamily) engine("finishParts") else body(cleanup) });
            links.push(Link { at: TYPE_WHERE, base: literal("${file.path}:${file.places.row(cleanup.decl.name.span) + 1}") });
        }
        if (isInFamily) {
            if (let parent = s.parent) { links.push(Link { at: TYPE_PARENT, base: typeBlock(parent.type) }); }
            if (part != NONE) { links.push(Link { at: TYPE_DROP_PART, function: part }); }
            if (let cleanup = s.cleanup) { links.push(Link { at: TYPE_FINISH_PART, function: body(cleanup) }); }
        }
        if (s.line().any(c => c.isCopied)) {
            links.push(Link { at: TYPE_TWIN, function: function("copie ${s.type.id}", "copie de ${s.name()}", r => typeWriter(r).writeTwin(s)) });
        }
        return at;
    }

    // La boîte où vit une variable partagée avec une fonction x => ...
    method(int) boxType(x: Variable) {
        return blockOf("boîte ${x.type.id} ${x.isWeak} ${x.name}", () => {
            let isCounted = x.isWeak || hasRefs(x.type);
            let drop = if (!isCounted) NONE else function("boîte ${x.type.id} ${x.isWeak}", "fin de variable",
                r => typeWriter(r).writeDropValue(x.type, HEAD, x.isWeak));
            return describe("variable ${x.name}", drop, 0);
        });
    }

    // L'objet qui transporte une erreur lancée.
    method(int) errorType(type: Type) {
        return blockOf("erreur ${type.id}", () => {
            let drop = if (!hasRefs(type)) NONE else function("erreur ${type.id}", "fin de ${typeName(type)}",
                r => typeWriter(r).writeDropValue(type, ERROR_VALUE, false));
            let at = describe(typeName(type), drop, 0);
            blocks[at].links.push(Link { at: TYPE_SHOW, function: function("montre erreur ${type.id}", "texte de ${typeName(type)}",
                r => typeWriter(r).writeShowError(type)) });
            return at;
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
        let result = elementOf(v.type);
        let number = lambdas.length;
        let code = function("fonction ${number}", label, r => {
            let inner = Writer { gen: this, r: r, file: file };
            inner.owner = owner;
            inner.selfType = selfType;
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
        return info.type;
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
        for (let x in l.variables) { w.homes[x] = Home { got: receive(w, x.type, false) }; }
        // Ce qu'elle garde est emprunté à la fonction elle-même, que l'appelant garde en vie.
        var i = 0;
        let next = () => { i++; return Spot { base: kept, offset: layout.offsets[i - 1] }; };
        if (l.usesThis) { w.self = w.loadFrom(next(), w.selfType!); }
        for (let c in l.captures) {
            let at = next();
            w.homes[c] = if (c.isShared) Home { got: Got { r: r.load(at) }, isBox: true } else Home { got: w.loadFrom(at, c.type) };
        }
        let block = l.statements;
        if (block != null) {
            if (!StatementWriter { w: w }.writeBlock(block)) { r.leave(NONE); }
            return;
        }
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
        order.sortBy(c => -c.span.start);
        for (let c in order) {
            let at = Spot { base: object, offset: layout.offsets[l.captures.indexOf(c)! + skipped] };
            if (c.isShared) { w.releaseAddress(r.load(at)); }
            else if (hasRefs(c.type)) { w.release(c.type, w.loadFrom(at, c.type)); }
        }
        if (let selfType = info.selfType) { w.release(selfType, w.loadFrom(Spot { base: object, offset: layout.offsets[0] }, selfType)); }
        r.leave(NONE);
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
        var code = r.copyOf(r.number(0));
        r.call(if (isInt(main.result)) code else NONE, body(main), args);
        if (main.risk.isReal && hasThrow) {
            let fine = r.label();
            r.branchNumber(Test.Equal, r.load(thrown()), 0, fine);
            w.run("reportUncaught", [r.number(0)]);
            r.copy(code, r.number(101));
            r.place(fine);
        }
        for (let list in args) { w.releaseAddress(list); }
        writeEnd(w, used);
        if (isLeakCheck) { writeLeakReport(w); }
        w.run("leaveProgram", [code]);
        r.stop();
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
        // Les champs « static » qui servent ne sont connus qu'à la fin : cette fonction est écrite de nouveau à chaque tour, voir build.
        if (testRunner == NONE) {
            testRunner = starts.length;
            starts.push(-1);
        }
        tasks.insert(0, Task { id: testRunner, name: "lance un test", write: r => writeTest(r) });
        w.run("leaveProgram", [w.engine("runTests", [w.block(table), r.number(typed.tests.length), r.function(testRunner)])]);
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
        writeEnd(w, used);
        if (isLeakCheck) { writeLeakReport(w); }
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
                w.run("panic", [w.literal("les destructeurs rangent sans fin de nouveaux objets dans les champs « static »"),
                    w.literal("${file.path}:${file.places.row(c.decl.name.span) + 1}")]);
                r.place(fine);
            }
            r.branch(Test.NotEqual, r.load(engineSpot("destroyed")), before, top);
            r.depth--;
        }
        for (let c in all) { w.release(c.type, w.loadFrom(spotOf(c), c.type), c.isWeak()); }
    }

    // Les objets jamais libérés, type par type. La liste des types s'allonge jusqu'à la fin : voir run.
    private method writeLeakReport(w: Writer) {
        let table = blockOf("types", () => add(DataBlock { }));
        let block = blocks[table];
        block.links.clear();
        block.bytes.clear();
        fill(block, described.length * 8 + 8, 0);
        for (let i, type in described) { block.links.push(Link { at: i * 8, base: type }); }
        w.run("reportLeaks", [w.block(table)]);
    }
}
