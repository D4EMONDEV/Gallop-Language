// Appelle les bibliothèques déjà compilées, comme extern "libz.so.1" { ... }, sans compilateur C.
//
// Chaque fonction annoncée est appelée par une petite fonction, qui range ses arguments comme le C les attend et rend son résultat à
// Gallop. Les règles sont celles de tous les programmes pour Linux. Avec un processeur x86-64 : six registres pour les entiers et les
// adresses, huit pour les nombres à virgule, le reste sur la pile. Une struct de 16 octets au plus voyage dans des registres, morceau par
// morceau ; une plus grande, sur la pile. Avec un ARM64 : huit registres de chaque sorte. Une struct faite d'un à quatre nombres à virgule de même
// taille en prend un pour chacun ; de même les autres, morceau par morceau, si elles ont 16 octets au plus ; et d'une plus grande, seule
// l'adresse voyage. Les fonctions de Gallop suivent déjà les mêmes règles pour le reste.
//
// Windows a les siennes : chacun des quatre premiers arguments a son registre, d'une sorte ou de l'autre selon ce qu'il contient, et les suivants vont
// sur la pile. Une struct de 1, 2, 4 ou 8 octets voyage dans un registre ordinaire, même faite de nombres à virgule ; de toute autre, seule
// l'adresse voyage.
//
// Un bloc qui nomme un fichier .h ou .c passe aussi par ici : le compilateur C en fait une telle bibliothèque. Voir bridge.gp.
import ast;
import externs;
import m_ir;
import m_layout;
import m_writer;
import type;

// Les fonctions de la bibliothèque du C dont se sert le moteur, dans l'ordre de runtime/engine/linux/libraries.gp ; celles qu'il lui faut en plus
// pour lancer des tâches ; puis celle qui lance un programme.
let NEEDED = ["dlopen", "dlsym", "dlerror", "exit", "fork", "fwrite", "fflush", "stdout"];
let NEEDED_BY_TASKS = ["pthread_create", "pthread_attr_init", "pthread_attr_setstacksize", "pthread_attr_setdetachstate"];
let STARTER = "__libc_start_main";

private let RESULTS = 32;       // rax, rdx, xmm0 et xmm1, l'un après l'autre
private let ARM_RESULTS = 48;   // x0, x1, puis d0 à d3

// Ce que contient un registre, quand une struct y voyage.
private struct Part {
    offset: int;
    size: int;
    isReal: bool;               // c'est un registre pour nombres à virgule
}

// Comment voyage une struct.
struct Travel {
    size: int;
    isInMemory: bool;           // sur la pile, ou là où l'appelant le demande
    parts: Part[];              // sinon, registre par registre
}

// Ce qui prend place dans les registres, puis sur la pile, du premier argument au dernier.
class Seats {
    let isArm: bool;
    let isWindows: bool;            // seul le rang compte : m_select_x64.gp en fait un registre ou une place sur la pile
    let registers: int[] = [];
    let stack: int[] = [];
    private var wholes: int = 0;
    private var reals: int = 0;

    method(bool) hasRoom(kinds: bool[]) {
        if (isWindows) { return true; }
        let count = kinds.filter(isReal => isReal).length;
        return reals + count <= 8 && wholes + kinds.length - count <= (if (isArm) 8 else 6);
    }

    // Cette struct n'a pas eu assez de registres. Sur un ARM64, ceux qui restaient ne servent alors plus à personne.
    method refuse(kinds: bool[]) {
        if (!isArm) { return; }
        if (kinds[0]) { reals = 8; } else { wholes = 8; }
    }

    method add(r: int, isReal: bool) {
        if (!hasRoom([isReal])) { stack.push(r); return; }
        registers.push(r);
        if (isReal) { reals++; } else { wholes++; }
    }
}

// Ce qui reste à faire d'un argument une fois l'appel terminé.
private struct Lent {
    list: int;                  // le tableau du programme
    copy: int;                  // ce que la bibliothèque a reçu à sa place
    count: int;
    old: int;                   // les struct du programme, retenues jusque-là ; ou NONE
}

class ForeignCode {
    let w: Writer;

    private method(TypeRef?) partRef(ref: TypeRef?, i: int) {
        return if (ref != null && ref.shape is Function(params, result)) (if (i < params.length) params[i] else result) else null;
    }

    // --- La forme des valeurs en C ---

    private method(int) sizeInC(type: Type, ref: TypeRef?) {
        let written = writtenSize(ref);
        if (written != null) { return abs(written); }
        return match (type.shape) {
            Bool => 1;
            Char, Float => 4;
            Struct => roundUp(layoutInC(type.symbol!).size, layoutInC(type.symbol!).align);
            Fixed(element, count) => sizeInC(element, elementRef(ref)) * count;
            else => 8;
        };
    }
    private method(int) alignInC(type: Type, ref: TypeRef?) {
        return match (type.shape) {
            Struct => layoutInC(type.symbol!).align;
            Fixed(element, _) => alignInC(element, elementRef(ref));
            else => sizeInC(type, ref);
        };
    }
    private method(Layout) layoutInC(s: TypeSymbol) {
        let l = Layout { };
        for (let f in s.fields) { l.add(sizeInC(f.type, f.decl.type), alignInC(f.type, f.decl.type)); }
        return l;
    }

    private method(Travel) travelOf(type: Type) {
        let size = sizeInC(type, null);
        if (w.gen.isWindows) {
            let isSmall = size is 1 or 2 or 4 or 8;
            return Travel { size: size, isInMemory: !isSmall, parts: if (isSmall) [Part { offset: 0, size: 8, isReal: false }] else [] };
        }
        let inside: Part[] = [];
        if (w.gen.isArm || size <= 16) { findParts(type, null, 0, inside); }
        let isSame = inside.length > 0 && inside.length <= 4 && inside.all(p => p.isReal && p.size == inside[0].size);
        if (w.gen.isArm && isSame) { return Travel { size: size, isInMemory: false, parts: inside }; }
        if (size > 16) { return Travel { size: size, isInMemory: true, parts: [] }; }
        // Un seul nombre entier, ou une adresse, et le morceau entier voyage dans un registre ordinaire.
        let parts: Part[] = [];
        for (var at = 0; at < size; at += 8) {
            parts.push(Part { offset: at, size: 8, isReal: !w.gen.isArm && inside.all(p => p.offset / 8 != at / 8 || p.isReal) });
        }
        return Travel { size: size, isInMemory: false, parts: parts };
    }
    // Les nombres et les adresses qui sont dans cette struct, l'un après l'autre.
    private method findParts(type: Type, ref: TypeRef?, at: int, all: Part[]) {
        match (type.shape) {
            Struct => {
                let l = layoutInC(type.symbol!);
                for (let i, f in type.symbol!.fields) { findParts(f.type, f.decl.type, at + l.offsets[i], all); }
            }
            Fixed(element, count) => {
                let size = sizeInC(element, elementRef(ref));
                for (let i in 0..<count) { findParts(element, elementRef(ref), at + i * size, all); }
            }
            else => all.push(Part { offset: at, size: sizeInC(type, ref), isReal: isReal(type) });
        }
    }

    // --- D'une valeur de Gallop à celle du C ---

    // Un nombre que l'on range dans moins de 8 octets.
    private method checkFit(v: int, ref: TypeRef?, what: string, where: int) {
        let size = writtenSize(ref);
        if (size == null || size == 8) { return; }
        let r = w.r;
        let bits = abs(size) * 8;
        let rest = if (size > 0) r.applyNumber(Step.ShiftZero, v, bits) else extended(v, size);
        w.panicIf(Test.NotEqual, rest, if (size > 0) r.number(0) else v, () => w.run("panicFit", [v, r.number(size), w.literal(what), where]));
    }

    // Les `size` premiers octets de ce registre ; négatif : avec leur signe.
    private method(int) extended(v: int, size: int) {
        let r = w.r;
        let rest = 64 - abs(size) * 8;
        if (rest == 0) { return v; }
        let up = r.applyNumber(Step.ShiftLeft, v, rest);
        return r.applyNumber(if (size < 0) Step.ShiftRight else Step.ShiftZero, up, rest);
    }

    // L'adresse d'un texte, ou celle d'un objet du C, pour le C ; `mayBeNull` : elle vaut peut-être 0.
    private method(int) textInC(p: int, mayBeNull: bool) {
        let r = w.r;
        if (!mayBeNull) { return r.applyNumber(Step.Add, p, TEXT_DATA); }
        let to = r.copyOf(r.number(0));
        let end = r.label();
        r.branchNumber(Test.Equal, p, 0, end);
        r.applyTo(to, Step.Add, p, r.number(TEXT_DATA));
        r.place(end);
        return to;
    }

    // Une valeur simple, prête à voyager dans un registre.
    private method(int) toC(type: Type, ref: TypeRef?, got: Got, what: string, where: int) {
        if (underlying(type).shape is String) { return textInC(got.r, isNullable(type)); }
        checkFit(got.r, ref, what, where);
        return got.r;
    }

    // Range à cette place, comme le C, une valeur de Gallop.
    private method store(type: Type, ref: TypeRef?, got: Got, at: Spot, what: string, where: int) {
        let r = w.r;
        match (type.shape) {
            Struct => r.call(NONE, w.gen.structToC(type.symbol!), [r.address(got.at), r.address(at)]);
            Fixed(element, count) => eachItem(count, (i) => {
                let from = w.loadFrom(w.elementAt(r.address(got.at), i, w.sizeOf(element)), element);
                store(element, elementRef(ref), from, w.elementAt(r.address(at), i, sizeInC(element, elementRef(ref))), what, where);
            });
            else => r.store(at, toC(type, ref, got, what, where), sizeInC(type, ref));
        }
    }

    private method eachItem(count: int, action: (int) => void) { eachOf(w.r.number(count), action); }
    // Fait cette action pour chaque indice de 0 à count - 1.
    private method eachOf(count: int, action: (int) => void) {
        let r = w.r;
        let i = r.copyOf(r.number(0));
        let end = r.label();
        r.depth++;
        let top = r.label();
        r.place(top);
        r.branch(Test.GreaterEqual, i, count, end);
        action(i);
        r.applyTo(i, Step.Add, i, r.number(1));
        r.jump(top);
        r.depth--;
        r.place(end);
    }

    // (valeur, place) : range cette struct comme le C.
    method writeStructToC(s: TypeSymbol) {
        let from = param(false);
        let to = param(false);
        let l = layoutInC(s);
        w.clear(Spot { base: to }, roundUp(l.size, l.align));       // y compris les octets qui ne servent pas, entre deux champs
        for (let i, f in s.fields) {
            let got = w.loadFrom(Spot { base: from, offset: w.sizes().offset(s, f) }, f.type);
            store(f.type, f.decl.type, got, Spot { base: to, offset: l.offsets[i] }, "« ${s.name()}.${f.decl.name.text} »", w.where(f.decl.name.span));
        }
        w.r.leave(NONE);
    }

    // --- D'une valeur du C à celle de Gallop ---

    // Une valeur simple arrivée dans un registre. Celle que l'on obtient tient ses propres références.
    private method(Got) fromC(type: Type, ref: TypeRef?, v: int, what: string, where: int) {
        let r = w.r;
        let base = underlying(type);
        match (base.shape) {
            Bool => return Got { r: r.applyNumber(Step.And, v, 0xFF) };
            Int => return Got { r: extended(v, writtenSize(ref) ?? 8) };
            Char => return Got { r: extended(v, 4) };
            Float, Double => return Got { r: v };
            Struct => {     // l'adresse d'une struct, ou null
                let at = w.slot(w.sizeOf(type));
                w.clear(at, w.sizeOf(type));
                let end = r.label();
                r.branchNumber(Test.Equal, v, 0, end);
                r.call(NONE, w.gen.structFromC(base.symbol!), [v, r.address(at)]);
                r.storeNumber(at.plus(w.sizes().presence(type)), 1, 1);
                r.place(end);
                return Got { at: at };
            }
            else => {}
        }
        if (!isNullable(type)) { w.panicIf(Test.Equal, v, r.number(0), () => w.run("panic", [w.literal(what), where])); }
        if (!(base.shape is String)) { return Got { r: v }; }
        let to = r.copyOf(r.number(0));
        let end = r.label();
        if (isNullable(type)) { r.branchNumber(Test.Equal, v, 0, end); }
        r.copy(to, w.engine("textFromC", [v]));
        r.place(end);
        return Got { r: to };
    }

    // La valeur que le C a rangée à cette place.
    private method(Got) load(type: Type, ref: TypeRef?, at: Spot, what: string, where: int) {
        let r = w.r;
        match (type.shape) {
            Struct => {
                let to = w.slot(w.sizeOf(type));
                r.call(NONE, w.gen.structFromC(type.symbol!), [r.address(at), r.address(to)]);
                return Got { at: to };
            }
            Fixed(element, count) => {
                let to = w.slot(w.sizeOf(type));
                eachItem(count, (i) => {
                    let got = load(element, elementRef(ref), w.elementAt(r.address(at), i, sizeInC(element, elementRef(ref))), what, where);
                    w.storeTo(w.elementAt(r.address(to), i, w.sizeOf(element)), got, element);
                });
                return Got { at: to };
            }
            else => {
                let size = writtenSize(ref) ?? sizeInC(type, ref);
                return fromC(type, null, r.load(at, size, isReal(type)), what, where);
            }
        }
    }

    // (place, valeur) : l'inverse de writeStructToC.
    method writeStructFromC(s: TypeSymbol) {
        let from = param(false);
        let to = param(false);
        let l = layoutInC(s);
        for (let i, f in s.fields) {
            let what = "Le C a donné null au champ « ${f.decl.name.text} » de « ${s.name()} ».\nSolution : donne-lui le type « ${typeName(f.type)}? ».";
            let mark = w.markSlots();
            let got = load(f.type, f.decl.type, Spot { base: from, offset: l.offsets[i] }, what, w.where(f.decl.name.span));
            w.storeTo(Spot { base: to, offset: w.sizes().offset(s, f) }, got, f.type);
            w.freeSlots(mark);
        }
        w.r.leave(NONE);
    }

    // --- Appeler le C ---

    private method(int) param(isReal: bool) {
        let p = w.r.register(isReal);
        w.r.params.push(p);
        return p;
    }

    // Une place pour cette struct, telle que le C la range : un nombre entier de morceaux.
    private method(Spot) roomFor(travel: Travel) { return w.slot(max(roundUp(travel.size, 8), 8)); }

    // Une struct trop grande, dont seule l'adresse voyage.
    private method(bool) isLent(travel: Travel) { return (w.gen.isArm || w.gen.isWindows) && travel.isInMemory; }
    private method(Seats) newSeats() { return Seats { isArm: w.gen.isArm, isWindows: w.gen.isWindows }; }

    private method seat(seats: Seats, at: Spot, travel: Travel) {
        let r = w.r;
        if (isLent(travel)) { seats.add(r.address(at), false); return; }
        let kinds = travel.parts.map(p => p.isReal);
        if (!travel.isInMemory && seats.hasRoom(kinds)) {
            for (let p in travel.parts) { seats.add(r.load(at.plus(p.offset), p.size, p.isReal), p.isReal); }
            return;
        }
        if (!travel.isInMemory) { seats.refuse(kinds); }
        for (var i = 0; i < travel.size; i += 8) { seats.stack.push(r.load(at.plus(i))); }
    }

    private method(int) resultRoom() { return if (w.gen.isArm) ARM_RESULTS else RESULTS; }

    // Range les registres où le C a mis une struct.
    private method(Spot) gather(results: Spot, travel: Travel) {
        let at = roomFor(travel);
        var wholes = 0; var reals = 0;
        for (let p in travel.parts) {
            let from = results.plus(if (p.isReal) 16 + reals * 8 else wholes * 8);
            if (p.isReal) { reals++; } else { wholes++; }
            w.r.store(at.plus(p.offset), w.r.load(from, p.size), p.size);
        }
        return at;
    }
    // L'inverse, avant de rendre une struct au C.
    private method scatter(at: Spot, travel: Travel, results: Spot) {
        w.clear(results, resultRoom());
        var wholes = 0; var reals = 0;
        for (let p in travel.parts) {
            let to = results.plus(if (p.isReal) 16 + reals * 8 else wholes * 8);
            if (p.isReal) { reals++; } else { wholes++; }
            w.r.store(to, w.r.load(at.plus(p.offset), p.size), p.size);
        }
    }

    // La fonction de Gallop qui appelle celle de la bibliothèque, ou qui lit sa variable.
    method writeForeign(m: MethodSymbol) {
        let r = w.r;
        let type = m.result;
        let where = w.where(m.decl.name.span);
        let resultAt = if (isBig(type)) param(false) else NONE;
        let given = m.params.map(p => if (isBig(p)) Got { at: Spot { base: param(false) } } else Got { r: param(isReal(p)) });
        let name = m.name();
        let isValue = m.decl.isValue;
        let what = "« ${name} » ${if (isValue) "vaut" else "a renvoyé"} null, et son type ne le permet pas.\nSolution : "
            + "écris « ${typeName(type)}? » au lieu de « ${typeName(type)} ».";
        let isBridged = !m.decl.header!.isShared();
        var code = r.load(if (isBridged) w.gen.bridgeOf(w, w.gen.bridge.methods.indexOf(m)!) else w.gen.linkOf(m));
        if (m.decl.header!.isFound) { code = findAddress(m, code, resultAt); }
        if (isValue && !isBridged) { finish(type, resultAt, load(type, m.decl.result, Spot { base: code }, what, where)); return; }

        let seats = newSeats();
        let lent: Lent?[] = [];
        let travel = if (type.shape is Struct) travelOf(type) else null;
        let returned = if (travel != null) roomFor(travel) else Spot { base: NONE };
        // Où ranger une grande struct : c'est le premier argument, ou un registre à part.
        var asked = NONE;
        if (travel != null && travel.isInMemory) {
            asked = r.address(returned);
            if (!w.gen.isArm) { seats.add(asked, false); asked = NONE; }
        }
        for (let i, p in m.params) { lent.push(give(m, i, given[i], seats, where)); }
        let results = if (travel != null && !travel.isInMemory) w.slot(resultRoom()) else Spot { base: NONE };
        let to = if (isVoid(type) || travel != null) NONE else r.register(isReal(type));
        r.callC(to, code, seats.registers, seats.stack, if (results.base == NONE) NONE else slotOf(results.base), asked);
        // Le résultat peut désigner un élément d'un tableau : il est converti avant que le reste ne disparaisse.
        var got = Got { };
        if (travel != null) { got = load(type, null, if (travel.isInMemory) returned else gather(results, travel), what, where); }
        else if (to != NONE) { got = fromC(type, m.decl.result, to, what, where); }
        for (let i, l in lent) { if (l != null) { takeBack(l, elementOf(m.params[i]), elementRef(m.decl.params[i].type), where); } }
        for (let i, l in lent) { if (l != null) { forget(l, elementOf(m.params[i]), elementRef(m.decl.params[i].type)); } }
        finish(type, resultAt, got);
    }

    // extern find { ... } : au premier appel, « find » donne l'adresse de cette fonction, qui est ensuite rangée avec celles des bibliothèques.
    // Deux tâches peuvent la chercher en même temps : elles trouvent la même.
    private method(int) findAddress(m: MethodSymbol, known: int, resultAt: int) {
        let r = w.r;
        let block = m.decl.header!;
        let finder = w.gen.program.finders[block]!;
        let code = r.copyOf(known);
        let missing = r.label();
        let end = r.label();
        r.branchNumber(Test.Equal, code, 0, missing);
        r.place(end);
        w.result = if (isVoid(m.result)) null else m.result;        // si « find » lance une erreur, elle sort d'ici
        w.resultAt = resultAt;
        r.away(missing, () => {
            let name = w.literal(m.name());
            let call = r.copyOf(r.load(w.gen.called()));            // l'appel que l'on prépare ; « find » en fera peut-être d'autres
            let isForeign = finder.decl.header != null;
            if (isForeign) { r.store(w.gen.called(), w.block(w.gen.callNote(w.gen.placeOf(w.file, block.file.span), finder.name()))); }
            let found = r.register();
            r.call(found, if (isForeign) w.gen.foreign(finder) else w.gen.callee(finder), [name]);
            w.checkThrown(finder.risk);
            r.store(w.gen.called(), call);
            let isFound = r.label();
            r.branchNumber(Test.NotEqual, found, 0, isFound);
            w.run("panicNotFound", [w.literal(finder.name()), name, r.load(Spot { base: call })]);
            r.stop();
            r.place(isFound);
            r.store(w.gen.linkOf(m), found);
            r.copy(code, found);
            r.jump(end);
        });
        return code;
    }

    private method finish(type: Type, resultAt: int, got: Got) {
        if (isBig(type)) { w.copyBytes(Spot { base: resultAt }, got.at, w.sizeOf(type)); w.r.leave(NONE); return; }
        w.r.leave(if (isVoid(type)) NONE else got.r);
    }

    private method(Lent?) give(m: MethodSymbol, i: int, got: Got, seats: Seats, where: int) {
        let r = w.r;
        let type = m.params[i];
        let ref = m.decl.params[i].type;
        let base = underlying(type);
        match (base.shape) {
            Struct => {
                let travel = travelOf(base);
                let at = roomFor(travel);
                if (!isNullable(type)) {
                    store(base, null, got, at, "", where);
                    seat(seats, at, travel);
                    return null;
                }
                let p = r.copyOf(r.number(0));
                let end = r.label();
                r.branchNumber(Test.Equal, w.presence(type, got), 0, end);
                store(base, null, w.content(type, got), at, "", where);
                r.copy(p, r.address(at));
                r.place(end);
                seats.add(p, false);
                return null;
            }
            List(element) => {
                let written = writtenSize(elementRef(ref));
                let list = got.r;
                if (written != null && written != 8) {
                    let count = r.copyOf(r.load(Spot { base: list, offset: LIST_LENGTH }));
                    let copy = w.engine("narrowItems", [list, r.number(written), w.literal("« ${m.name()} »"), where]);
                    seats.add(copy, false);
                    return Lent { list: list, copy: copy, count: count, old: NONE };
                }
                if (!(element.shape is Struct)) { seats.add(r.load(Spot { base: list, offset: LIST_DATA }), false); return null; }
                // Le C peut déplacer les éléments : leurs textes restent là jusqu'à la fin.
                let count = r.copyOf(r.load(Spot { base: list, offset: LIST_LENGTH }));
                let copy = w.engine("takeItems", [count, r.number(sizeInC(element, null))]);
                let old = w.engine("takeItems", [count, r.number(w.sizeOf(element))]);
                eachOf(count, (i) => {
                    let mine = w.elementAt(old, i, w.sizeOf(element));
                    w.copyBytes(mine, w.elementAt(r.load(Spot { base: list, offset: LIST_DATA }), i, w.sizeOf(element)), w.sizeOf(element));
                    w.retain(element, Got { at: mine });
                    store(element, null, Got { at: mine }, w.elementAt(copy, i, sizeInC(element, null)), "", where);
                });
                seats.add(copy, false);
                if (!m.decl.header!.isShared()) { seats.add(count, false); }        // le pont en fait à son tour une copie : voir bridge.gp
                return Lent { list: list, copy: copy, count: count, old: old };
            }
            Foreign => {
                if (w.gen.hasTasks && !isNullable(type)) {
                    w.panicIf(Test.Equal, got.r, r.number(0), () => w.run("panicLost", [w.literal(typeName(base))]));
                }
                seats.add(got.r, false);
                return null;
            }
            else => {
                seats.add(toC(type, ref, got, "« ${m.name()} »", where), isReal(type));
                return null;
            }
        }
    }

    // Ce que le C a changé dans la copie d'un tableau revient dans celui du programme.
    private method takeBack(l: Lent, element: Type, ref: TypeRef?, where: int) {
        let r = w.r;
        if (l.old == NONE) { w.run("widenItems", [l.list, l.copy, l.count, r.number(writtenSize(ref)!)]); return; }
        let end = r.label();
        eachOf(l.count, (i) => {
            r.branch(Test.GreaterEqual, i, r.load(Spot { base: l.list, offset: LIST_LENGTH }), end);
            let mark = w.markSlots();
            let new = load(element, null, w.elementAt(l.copy, i, sizeInC(element, null)), "", where);
            let place = w.elementAt(r.load(Spot { base: l.list, offset: LIST_DATA }), i, w.sizeOf(element));
            let before = w.copied(Got { at: place }, element);
            w.storeTo(place, new, element);
            w.release(element, before);
            w.freeSlots(mark);
        });
        r.place(end);
    }

    private method forget(l: Lent, element: Type, ref: TypeRef?) {
        let r = w.r;
        if (l.old != NONE) {
            if (hasRefs(element)) { eachOf(l.count, (i) => w.release(element, Got { at: w.elementAt(l.old, i, w.sizeOf(element)) })); }
            w.run("giveItems", [l.old, l.count, r.number(w.sizeOf(element))]);
        }
        w.run("giveItems", [l.copy, l.count, r.number(sizeInC(element, ref))]);
    }

    // --- Être appelé par le C ---

    // La fonction que reçoit le C à la place de `code`, qui est de Gallop. `where` : la ligne qui la donne.
    method writeCallback(code: int, type: Type, ref: TypeRef, place: string) {
        let r = w.r;
        let params = if (type.shape is Function(params, _)) params else [];
        let result = elementOf(type);
        let where = w.literal(place);
        let travel = if (result.shape is Struct) travelOf(result) else null;
        let seats = newSeats();
        let isAsked = travel != null && travel.isInMemory;      // le C dit où ranger la struct qu'il attend
        let asked = if (isAsked) r.register() else NONE;
        r.isAsked = isAsked && w.gen.isArm;
        if (r.isAsked) { r.params.push(asked); } else if (isAsked) { seats.add(asked, false); }
        // D'abord ce qui arrive, puis ce que l'on en fait.
        let arrived: int[][] = [];
        let areStacked: bool[] = [];        // pour chaque struct
        for (let p in params) {
            if (!(p.shape is Struct)) {
                let v = r.register(isReal(p));
                seats.add(v, isReal(p));
                arrived.push([v]);
                continue;
            }
            let how = travelOf(p);
            let kinds = if (isLent(how)) [false] else how.parts.map(p => p.isReal);
            let isStacked = how.isInMemory && !isLent(how) || !seats.hasRoom(kinds);
            if (isStacked && !how.isInMemory) { seats.refuse(kinds); }
            let all = if (isStacked && !isLent(how)) [0; (how.size + 7) / 8].map(n => r.register()) else kinds.map(isReal => r.register(isReal));
            for (let i, v in all) { if (isStacked) { seats.stack.push(v); } else { seats.add(v, kinds[i]); } }
            areStacked.push(isStacked);
            arrived.push(all);
        }
        r.params.pushAll(seats.registers);
        r.params.pushAll(seats.stack);
        r.stacked = seats.stack.length;

        let given: int[] = [];
        let gots: Got[] = [];
        let room = if (isBig(result)) w.slot(w.sizeOf(result)) else Spot { base: NONE };
        if (isBig(result)) { given.push(r.address(room)); }
        given.push(r.number(0));        // elle ne garde aucune variable
        for (let i, p in params) {
            let what = "Le C a donné null à une fonction qui attend un « ${typeName(p)} ».\nSolution : écris « ${typeName(p)}? ».";
            var got = Got { };
            if (p.shape is Struct) {
                let how = travelOf(p);
                let isStacked = areStacked.removeAt(0);
                var at = Spot { base: arrived[i][0] };
                if (!isLent(how)) {
                    at = roomFor(how);
                    for (let k, piece in arrived[i]) { if (isStacked) { r.store(at.plus(k * 8), piece); } else { r.store(at.plus(how.parts[k].offset), piece, how.parts[k].size); } }
                }
                got = load(p, null, at, what, where);
            } else { got = fromC(p, partRef(ref, i), arrived[i][0], what, where); }
            gots.push(got);
            given.push(w.given(got, p));
        }
        let to = if (isVoid(result) || isBig(result)) NONE else r.register(isReal(result));
        let caller = r.copyOf(r.load(w.gen.called()));          // celle qui nous appelle travaille encore après
        r.call(to, code, given);
        r.store(w.gen.called(), caller);
        for (let i, p in params) { w.release(p, gots[i]); }
        if (w.gen.hasThrow) {
            let label = r.label();
            r.branchNumber(Test.NotEqual, r.load(w.gen.thrown()), 0, label);
            r.away(label, () => { w.run("stopInC", []); r.stop(); });
        }
        if (travel == null) {
            r.leave(if (isVoid(result)) NONE else toC(result, partRef(ref, params.length), Got { r: to }, "la fonction donnée au C", where));
            return;
        }
        if (travel.isInMemory) {
            store(result, null, Got { at: room }, Spot { base: asked }, "", where);
            r.leave(asked);
            return;
        }
        let at = roomFor(travel);
        store(result, null, Got { at: room }, at, "", where);
        let results = w.slot(resultRoom());
        scatter(at, travel, results);
        r.leaveBlock(slotOf(results.base));
    }
}
