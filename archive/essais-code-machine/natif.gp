// Essai : traduit une petite partie de Gallop (int, bool, char, textes écrits, méthodes, if, while, for) en code machine.
import ast;
import checker;
import conversions;
import declarations;
import machine;
import modules;
import project;
import source;
import statements;
import type;
import typed;

exception Manque { quoi: string; }

let POOL = [0, 1, 6, 7, 8, 9, 10, 11];          // rax, rcx, rsi, rdi, r8 à r11 : les calculs en cours
let KEPT = [3, 12, 13, 14, 15];                 // rbx, r12 à r15 : les variables les plus utilisées
let GIVEN = [7, 6, 2, 1, 8, 9];                 // les paramètres, dans l'ordre

class Home { var weight: int = 0; var reg: int = -1; var offset: int = 0; }
class Loop { let next: int; let end: int; }

class Native {
    let m: Machine = Machine { };
    var homes: Home[] = [];
    var names: Variable[] = [];
    let loops: Loop[] = [];
    var kept: int[] = [];
    var depth: int = 0;
    var printInt: int = 0;
    let isFast: bool;

    method(int) startOf(s: MethodSymbol) { if (s.number == 0) { s.number = m.label() + 1; } return s.number - 1; }
    method(Home) homeOf(v: Variable) {
        if (v.number == 0) { homes.push(Home { }); names.push(v); v.number = homes.length; }
        return homes[v.number - 1];
    }

    // --- Les variables d'une méthode : où les ranger ---

    method count(v: Variable, times: int) { homeOf(v).weight += times; }
    method countIn(v: Value, times: int) {
        match (v.kind) {
            Local(variable) => count(variable, times);
            Binary(_, a, b) => { countIn(a, times); countIn(b, times); }
            Unary(_, a) => countIn(a, times);
            Call(_, _, args) => { for (let a in args) { countIn(a, times); } }
            Builtin(_, _, args) => { for (let a in args) { countIn(a, times); } }
            Insert(parts) => { for (let a in parts) { countIn(a, times); } }
            If(c, values) => { countIn(c, times); for (let a in values) { countIn(a, times); } }
            Adapt(a) => countIn(a, times);
            Convert(a) => countIn(a, times);
            else => { }
        }
    }
    method countIn(b: TypedBlock, times: int) { for (let s in b.statements) { countIn(s, times); } }
    method countIn(s: TypedStmt, times: int) {
        let more = if (times < 100000) times * 8 else times;
        match (s.kind) {
            Let(v, value) => { count(v, times); if (value != null) { countIn(value, times); } }
            Assign(a, _, b) => { countIn(a, times); countIn(b, times); }
            Evaluate(v) => countIn(v, times);
            Nested(b) => countIn(b, times);
            If(c, b, o) => { countIn(c, times); countIn(b, times); if (o != null) { countIn(o, times); } }
            While(c, b) => { countIn(c, more); countIn(b, more); }
            For(a, c, n, b) => { if (a != null) { countIn(a, times); } if (c != null) { countIn(c, more); } if (n != null) { countIn(n, more); } countIn(b, more); }
            ForRange(v, r, b) => { count(v, more * 2); countIn(r.first, times); countIn(r.last, more); countIn(b, more); }
            Return(v) => { if (v != null) { countIn(v, times); } }
            else => { }
        }
    }

    // --- Valeurs ---

    method(int?) numberOf(v: Value) {
        return match (v.kind) {
            Integer(n) => n; Character(c) => c; Boolean(b) => if (b) 1 else 0;
            Constant(c) => if (let known = c.value) numberOf(known) else null;
            Adapt(a) => numberOf(a);
            else => constantOf(v);
        };
    }
    method(bool) fits(n: int?) { return n != null && n >= -0x80000000 && n <= 0x7FFFFFFF; }

    method(bool) calls(v: Value) {
        return match (v.kind) {
            Integer, Boolean, Character, Local, Constant => false;
            Binary(_, a, b) => calls(a) || calls(b);
            Unary(_, a) => calls(a);
            Adapt(a) => calls(a);
            Convert(a) => calls(a);
            else => true;
        };
    }

    method write(v: Value, d: int) {        // le résultat va dans POOL[d]
        let to = POOL[d];
        if (let n = numberOf(v)) { m.set(to, n); return; }
        match (v.kind) {
            Local(variable) => { let h = homeOf(variable); if (h.reg >= 0) { m.move(to, h.reg); } else { m.load(to, h.offset); } }
            Adapt(a) => write(a, d);
            Convert(a) => write(a, d);
            Unary(op, a) => {
                if (op == Op.Not) { m.applyNumber(0, to, 0); writeTruth(v, to); }
                else { write(a, d); if (op == Op.Negate) { m.negate(to); } else { m.invert(to); } }
            }
            Binary(op, a, b) => writeBinary(v, op, a, b, d);
            Call(_, target, args) => { writeCall(target, args); m.move(to, RAX); }
            If(c, values) => {
                let no = m.label(); let end = m.label();
                jump(c, no, false); write(values[0], d); m.jump(end); m.place(no); write(values[1], d); m.place(end);
            }
            else => throw Manque { quoi: "une valeur" };
        }
    }

    method writeTruth(v: Value, to: int) {
        let no = m.label(); let end = m.label();
        jump(v, no, false); m.set(to, 1); m.jump(end); m.place(no); m.set(to, 0); m.place(end);
    }

    method writeCall(target: MethodSymbol, args: Value[]) {
        if (args.length == 1) { write(args[0], 0); m.move(GIVEN[0], RAX); }
        else {
            for (let a in args) { write(a, 0); m.push(RAX); }
            for (let i in args.length - 1..0 by -1) { m.pop(GIVEN[i]); }
        }
        m.call(startOf(target));
    }

    // Applique l'opération à POOL[d] et à la deuxième valeur, sans passer par un registre de plus si possible.
    method combine(op: int, b: Value, d: int) {
        let to = POOL[d];
        let n = numberOf(b);
        if (fits(n)) { m.applyNumber(op, to, n!); return; }
        match (b.kind) {
            Local(variable) => {
                let h = homeOf(variable);
                if (h.reg >= 0) { m.apply(op, to, h.reg); } else { m.applySlot(op, to, h.offset); }
                return;
            }
            else => { }
        }
        writeBeside(b, d);
        m.apply(op, to, POOL[d + 1]);
    }

    // Calcule b dans POOL[d + 1], en gardant POOL[d].
    method writeBeside(b: Value, d: int) {
        if (!calls(b)) { write(b, d + 1); return; }
        m.push(POOL[d]); write(b, d); m.move(POOL[d + 1], POOL[d]); m.pop(POOL[d]);
    }

    method writeBinary(v: Value, op: Op, a: Value, b: Value, d: int) {
        let to = POOL[d];
        let code = match (op) { Add => 0x01; Subtract => 0x29; BitAnd => 0x21; BitOr => 0x09; BitXor => 0x31; else => 0; };
        if (code != 0) { write(a, d); combine(code, b, d); return; }
        match (op) {
            Multiply => {
                write(a, d);
                match (b.kind) {
                    Local(variable) => { let h = homeOf(variable); if (h.reg >= 0) { m.multiply(to, h.reg); } else { m.multiplySlot(to, h.offset); } }
                    else => { writeBeside(b, d); m.multiply(to, POOL[d + 1]); }
                }
            }
            Divide, Modulo => {
                let n = numberOf(b);
                write(a, d);
                if (n == null || n == 0 || n == -1) { writeBeside(b, d); } else { m.set(POOL[d + 1], n); }
                // rax et rdx servent au processeur ; rdx n'est dans POOL nulle part
                let by = if (d == 0) POOL[1] else RBP;
                if (d > 0) { m.push(RAX); m.push(POOL[d + 1]); m.move(RAX, to); m.raw([0x48, 0x99, 0x48, 0xF7, 0x3C, 0x24]); m.pop(POOL[d + 1]); m.move(to, if (op == Op.Divide) RAX else RDX); m.pop(RAX); }
                else {
                    if (n == null) { m.test(by); m.jumpIf(EQUAL, panic); }
                    m.divide(by);
                    if (op == Op.Modulo) { m.move(RAX, RDX); }
                }
            }
            ShiftLeft => { write(a, d); m.shift(4, to, numberOf(b)!); }
            ShiftRight => { write(a, d); m.shift(7, to, numberOf(b)!); }
            ShiftRightZero => { write(a, d); m.shift(5, to, numberOf(b)!); }
            else => writeTruth(v, to);
        }
    }
    var panic: int = 0;

    method(int?) conditionOf(op: Op) {
        return match (op) { Equal => EQUAL; NotEqual => NOT_EQUAL; Less => LESS; LessEqual => LESS_EQUAL; Greater => GREATER; GreaterEqual => GREATER_EQUAL; else => null; };
    }

    // Va à cette étiquette si la condition vaut `when`.
    method jump(c: Value, label: int, when: bool) {
        match (c.kind) {
            Boolean(b) => { if (b == when) { m.jump(label); } return; }
            Unary(op, a) => { if (op == Op.Not) { jump(a, label, !when); return; } }
            Binary(op, a, b) => {
                if (op == Op.And || op == Op.Or) {
                    if ((op == Op.Or) == when) { jump(a, label, when); jump(b, label, when); }
                    else { let skip = m.label(); jump(a, skip, !when); jump(b, label, when); m.place(skip); }
                    return;
                }
                if (let condition = conditionOf(op)) {
                    match (a.kind) {
                        Local(variable) => {
                            let h = homeOf(variable);
                            if (h.reg >= 0 && fits(numberOf(b))) { m.applyNumber(0x39, h.reg, numberOf(b)!); m.jumpIf(if (when) condition else condition ^ 1, label); return; }
                        }
                        else => { }
                    }
                    write(a, 0);
                    combine(0x39, b, 0);
                    m.jumpIf(if (when) condition else condition ^ 1, label);
                    return;
                }
            }
            else => { }
        }
        write(c, 0);
        m.test(RAX);
        m.jumpIf(if (when) NOT_EQUAL else EQUAL, label);
    }

    // --- Instructions ---

    method write(b: TypedBlock) { for (let s in b.statements) { write(s); } }

    method keep(v: Variable) { let h = homeOf(v); if (h.reg >= 0) { m.move(h.reg, RAX); } else { m.store(h.offset, RAX); } }
    method writeInto(v: Variable, value: Value) {
        let h = homeOf(v);
        if (h.reg >= 0 && numberOf(value) != null) { m.set(h.reg, numberOf(value)!); return; }
        write(value, 0); keep(v);
    }

    method write(s: TypedStmt) {
        match (s.kind) {
            Let(v, value) => { if (value != null) { writeInto(v, value); } }
            Assign(target, op, value) => {
                let v = match (target.kind) { Local(variable) => variable; else => null; };
                if (v == null) { throw Manque { quoi: "ce que l'on change" }; }
                let h = homeOf(v);
                let code = match (op) { Add => 0x01; Subtract => 0x29; BitAnd => 0x21; BitOr => 0x09; BitXor => 0x31; else => 0; };
                if (op == null) { writeInto(v, value); }
                else if (code != 0 && h.reg >= 0 && fits(numberOf(value))) { m.applyNumber(code, h.reg, numberOf(value)!); }
                else if (code != 0 && h.reg >= 0) { write(value, 0); m.apply(code, h.reg, RAX); }
                else { writeBinary(target, op, target, value, 0); keep(v); }
            }
            Evaluate(v) => match (v.kind) {
                Call(_, target, args) => writeCall(target, args);
                Builtin(_, name, args) => { if (name != "println") { throw Manque { quoi: name }; } print(args[0]); say("\n"); }
                else => throw Manque { quoi: "une expression seule" };
            }
            Nested(b) => write(b);
            If(c, b, o) => {
                let no = m.label();
                jump(c, no, false); write(b);
                if (o == null) { m.place(no); } else { let end = m.label(); m.jump(end); m.place(no); write(o); m.place(end); }
            }
            While(c, b) => loop(c, null, b);
            For(first, c, next, b) => { if (first != null) { write(first); } loop(c, next, b); }
            ForRange(v, r, b) => {
                let step = if (r.step == null) 1 else numberOf(r.step!) ?? 0;
                if (step == 0 || numberOf(r.last) == null && calls(r.last)) { throw Manque { quoi: "cette suite" }; }
                writeInto(v, r.first);
                let here = newValue(r.span, r.type, ValueKind.Local(v));
                let op = if (step > 0) (if (r.isExclusive) Op.Less else Op.LessEqual) else if (r.isExclusive) Op.Greater else Op.GreaterEqual;
                let next = TypedStmt { span: r.span, ends: false, kind: TypedStmtKind.Assign(here, Op.Add, newValue(r.span, r.type, ValueKind.Integer(step))) };
                loop(newValue(r.span, r.type, ValueKind.Binary(op, here, r.last)), next, b);
            }
            Return(v) => { if (v != null) { write(v, 0); } m.jump(end); }
            Break => m.jump(loops[loops.length - 1].end);
            Continue => m.jump(loops[loops.length - 1].next);
            else => throw Manque { quoi: "une instruction" };
        }
    }
    var end: int = 0;

    // Le test est à la fin : un seul saut par tour.
    method loop(c: Value?, next: TypedStmt?, b: TypedBlock) {
        let l = Loop { next: m.label(), end: m.label() };
        let start = m.label(); 
        if (c != null) { jump(c, l.end, false); }
        m.place(start);
        loops.push(l); write(b); loops.pop();
        m.place(l.next);
        if (next != null) { write(next); }
        if (c != null) { jump(c, start, true); } else { m.jump(start); }
        m.place(l.end);
    }

    method print(v: Value) {
        match (v.kind) {
            Text(t) => say(t);
            Insert(parts) => { for (let p in parts) { print(p); } }
            else => { if (typeName(v.type) != "int") { throw Manque { quoi: "afficher un ${typeName(v.type)}" }; } write(v, 0); m.move(RDI, RAX); m.call(printInt); }
        }
    }
    method say(t: string) { let n = m.text(RSI, t); m.set(RDX, n); m.set(RDI, 1); m.set(RAX, 1); m.system(); }

    // --- Programme ---

    method write(t: TypedMethod) {
        homes = [];
        names = [];
        for (let p in t.params) { count(p, 1); }
        countIn(t.body, 1);
        let sorted = names.copy();
        sorted.sortBy(v => -homeOf(v).weight);
        kept = [];
        var size = 0;
        for (let i, v in sorted) {
            let h = homeOf(v);
            if (isFast && i < KEPT.length) { h.reg = KEPT[i]; kept.push(KEPT[i]); }
            else { size += 8; h.offset = -size - 8 * (if (isFast) min(KEPT.length, sorted.length) else 0); }
        }
        end = m.label();
        m.place(startOf(t.symbol));
        m.push(RBP); m.move(RBP, RSP);
        for (let r in kept) { m.push(r); }
        if (size > 0) { m.applyNumber(0x29, RSP, size); }
        for (let i, p in t.params) { let h = homeOf(p); if (h.reg >= 0) { m.move(h.reg, GIVEN[i]); } else { m.store(h.offset, GIVEN[i]); } }
        write(t.body);
        m.place(end);
        for (let i, r in kept) { m.load(r, -8 * (i + 1)); }
        m.leave();
    }

    // Affiche rdi en décimal : le nombre s'écrit de droite à gauche sur la pile.
    method writePrintInt() {
        m.place(printInt);
        m.push(RBP); m.move(RBP, RSP); m.applyNumber(0x29, RSP, 48);
        let digits = m.label(); let positive = m.label(); let done = m.label();
        m.move(RAX, RDI); m.move(R8, RBP); m.set(RCX, 10);
        m.test(RAX); m.jumpIf(GREATER_EQUAL, positive); m.negate(RAX); m.place(positive);
        m.place(digits);
        m.zero(RDX); m.raw([0x48, 0xF7, 0xF1]);                 // div rcx, sans signe : -2^63 convient aussi
        m.applyNumber(0x01, RDX, 48); m.applyNumber(0x29, R8, 1);
        m.raw([0x41, 0x88, 0x10]);                              // mov [r8], dl
        m.test(RAX); m.jumpIf(NOT_EQUAL, digits);
        m.test(RDI); m.jumpIf(GREATER_EQUAL, done);
        m.applyNumber(0x29, R8, 1); m.raw([0x41, 0xC6, 0x00, 0x2D]);    // « - »
        m.place(done);
        m.move(RSI, R8); m.move(RDX, RBP); m.apply(0x29, RDX, R8); m.set(RDI, 1); m.set(RAX, 1); m.system();
        m.leave();
    }

    method(int[]) program(typed: TypedProgram, main: MethodSymbol) {
        let start = m.label();
        panic = m.label();
        for (let t in typed.methods) { if (!t.symbol.module.isLibrary) { write(t); } }
        m.place(start);
        m.call(startOf(main));
        m.zero(RDI); m.set(RAX, 60); m.system();
        m.place(panic);
        say("erreur d'exécution : division par zéro\n"); m.set(RDI, 101); m.set(RAX, 60); m.system();
        writePrintInt();
        return m.program(start, 0);
    }
}

method(int) main(args: string[]) {
    let source = Source { path: args[0], text: readFile(args[0]) ?? "" };
    let program = Declarations(Loader(source, plainProject(folderOf(args[0]), source.report), [], false).run());
    let checker = Checker(program);
    program.run();
    let typed = checker.run();
    if (!source.report.print() || source.report.errors > 0) { return 1; }
    let n = Native { isFast: args.length < 3 };
    n.printInt = n.m.label();
    try {
        let file = n.program(typed, program.main!);
        writeBytes(args[1], file);
        runProgram("chmod", ["755", args[1]]);
        println("${args[1]} : ${file.length} octets");
    } catch (e: Manque) { eprintln("l'essai ne sait pas encore traduire ${e.quoi}"); return 1; }
    return 0;
}
