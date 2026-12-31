// Traduit les instructions du programme en instructions simples (m_ir.gp). Les règles sont celles de c_statements.gp.
import ast;
import declarations;
import m_ir;
import m_layout;
import m_writer;
import m_machine;
import ownership;
import source;
import type;
import typed;

// Un court texte, rangé dans un nombre.
private struct Word { bits: int; count: int; }

class StatementWriter {
    let w: Writer;

    // --- Blocs ---

    // Écrit les instructions et ferme le bloc ouvert par enter. Le code inaccessible n'est pas écrit.
    method(bool) writeAll(block: TypedBlock) {
        var ends = false;
        for (let s in block.statements) {
            write(s);
            if (s.ends) { ends = true; break; }
        }
        w.leave(ends);
        return ends;
    }

    // Renvoie true si la fin est inaccessible.
    method(bool) writeBlock(block: TypedBlock) {
        w.enter();
        return writeAll(block);
    }

    method write(s: TypedStmt) {
        let mark = w.temps.length;
        let slots = w.markSlots();
        let outer = w.keepSlots(slots);
        w.line(s.span);
        match (s.kind) {
            Let(variable, value) => writeLet(variable, value!);
            Assign(target, op, value) => writeAssign(s, target, op, value);
            Evaluate(value) => w.write(value, true);
            Super(target, args) => writeSuper(target, args);
            Nested(block) => writeBlock(block);
            If(condition, body, otherwise) => writeIf(condition, body, otherwise);
            While(condition, body) => writeLoop(s, null, condition, null, body);
            For(first, condition, step, body) => writeLoop(s, first, condition, step, body);
            ForEach(variable, second, values, body) => writeForEach(variable, second, values, body);
            ForRange(variable, range, body) => writeForRange(variable, range, body);
            Match(choice) => writeMatch(s, choice);
            Return(value) => writeReturn(value, mark);
            Give(value) => writeGive(value);
            Throw(value) => writeThrow(s, value, mark);
            Try(body, handlers, last) => writeTry(s, body, handlers, last);
            Break => writeJump(true);
            Continue => writeJump(false);
            Invalid => {}
        }
        w.releaseTemps(mark);
        w.freeSlots(slots);
        w.keepSlots(outer);
    }

    // --- Variables ---

    method writeLet(x: Variable, value: Value) {
        if (!x.isVar && w.isLasting(value)) {
            w.house(x, Home { got: w.settle(x.type, w.write(value, true), false) with { key: 0 } });
            return;
        }
        let got = if (x.isWeak) w.writeWeak(value) else w.writeOwned(value);
        if (!x.isShared) {
            declare(x, got);
            return;
        }
        let box = newBox(x);
        let home = Home { got: Got { r: box }, isBox: true };
        w.storeTo(w.boxAt(home), got, x.type);
        w.house(x, home);
        w.locals.push(Kept { key: w.newKey(), got: home.got, type: x.type, isBox: true });
    }

    // Donne une place à la variable, qui détient désormais cette valeur.
    method declare(x: Variable, got: Got) {
        let home = w.settle(x.type, got, x.isVar || x.isChanged);
        w.house(x, Home { got: home });
        w.track(home, x.type, x.isWeak);
    }

    method(int) newBox(x: Variable) {
        let to = w.allocate(HEAD + roundUp(w.sizeOf(x.type), 8), w.block(w.gen.boxType(x)));
        w.vary(to);
        return to;
    }

    // Chaque tour d'un for a sa propre variable : une fonction créée pendant un tour garde celle de ce tour. Sans effet visible si aucune
    // fonction n'a été gardée.
    method writeFreshBox(x: Variable) {
        let r = w.r;
        let home = w.homes[x]!;
        let box = home.got.r;
        let end = r.label();
        r.branchNumber(Test.LessEqual, r.load(Spot { base: box }, 4), 1, end);
        let fresh = newBox(x);
        let got = w.loadFrom(w.boxAt(home), x.type);
        w.storeTo(Spot { base: fresh, offset: HEAD }, got, x.type);
        if (x.isWeak) { w.run("weakRetain", [got.r]); } else { w.retain(x.type, got); }
        w.releaseAddress(box);
        r.copy(box, fresh);
        r.place(end);
    }

    method writeAssign(s: TypedStmt, target: Value, op: Op?, value: Value) {
        if (op != null && op == Op.Otherwise) { writeFill(target, value); return; }
        if (target.kind is Index(base, index) && isMap(base.type)) {
            if (writeTextInMap(target, base, index, value) || writeNumberInMap(target, base, index, value)) { return; }
            let map = w.write(base, isSimple(index) && isSimple(value)).r;
            let key = w.write(index, isSimple(value));
            w.storeInMap(base.type, map, key, w.writeOwned(value));
            return;
        }
        // Ordre : l'objet cible, puis la valeur, puis la lecture-modification-écriture.
        let type = target.type;
        if (op == null && isText(type) && !isWeakPlace(target) && let added = addedTo(target, value, null)) {
            writeAssign(s, target, Op.Add, added);
            return;
        }
        let place = w.placeOf(target, !isSimple(value));
        let isWeak = isWeakPlace(target);
        if (op == null) { store(place, type, isWeak, value); return; }
        if (isText(type)) {
            let append = appendOf(value);
            if (place.r != NONE) { w.r.copy(place.r, append(place.r)); return; }
            let at = keptSpot(place.spot());
            w.r.store(at, append(w.r.load(at)));
            return;
        }
        let got = w.write(value, true);
        if (place.r != NONE) { writeInto(place.r, op, type, got.r, s.span); return; }
        let at = place.spot();
        let n = w.r.small(got.r);
        if (isInt(type) && n != null && op is Add or Subtract && !w.isSure()) { w.r.addNumber(at, if (op == Op.Add) n else -n, 8); return; }
        let kept = keptSpot(at);
        let old = w.loadFrom(kept, type);
        w.storeTo(kept, Got { r: w.writeArithmetic(op, type, old.r, got.r, s.span) }, type);
    }

    // Calcule ce texte ou ce caractère, et renvoie ce qui l'ajoute à la fin d'un texte.
    private method((int) => int) appendOf(added: Value) {
        if (let word = wordOf(added)) { return s => w.engine("appendShort", [s, w.r.number(word.bits), w.r.number(word.count)]); }
        let got = w.write(added, true);
        return s => w.engine(if (isChar(added.type)) "appendChar" else "appendText", [s, got.r]);
    }

    // Un texte connu d'avance, d'au plus 7 octets tous simples, rangé dans un nombre.
    private method(Word?) wordOf(v: Value) {
        let text = knownText(v) ?? return null;
        if (text.length > 7 || text == "" || !text.all(c => c < '\u{80}')) { return null; }
        var bits = 0;
        for (let i, c in text) { bits |= int(c) << 8 * i; }
        return Word { bits: bits, count: text.length };
    }

    // d[k] = d[k]! + x, ou d[k] = (d[k] ?? "") + x : la clé est cherchée une fois, et x ajouté au texte qui est déjà là.
    private method(bool) writeTextInMap(target: Value, base: Value, index: Value, value: Value) {
        if (!isText(elementOf(base.type)) || !isSimple(index)) { return false; }
        let added = addedTo(target, value, v => match (v.kind) {
            Unwrap(operand) => isSameReading(target, operand);
            Otherwise(_, known, _) => known.kind is Unwrap(operand) && isSameReading(target, operand) || isSameReading(target, known);
            Builtin(receiver, name, args) => name == "get" && isSameReading(base, receiver!) && isSameReading(index, args[0]);
            else => false;
        });
        if (added == null) { return false; }
        let r = w.r;
        let map = w.write(base, true).r;
        let i = w.findInMap(base.type, map, w.write(index, true));
        let absent = r.label();
        let end = r.label();
        r.branchNumber(Test.Less, i, 0, absent);
        r.away(absent, () => {
            let mark = w.temps.length;
            w.storeInMap(base.type, map, w.write(index, true), w.writeOwned(value));
            w.releaseTemps(mark);
            r.jump(end);
        });
        let append = appendOf(added);
        let at = keptSpot(w.valueAt(base.type, map, i));
        r.store(at, append(r.load(at)));
        r.place(end);
        return true;
    }

    // d[k] = (d[k] ?? 0) + x, d[k] = d.get(k, 0) + x ou d[k] = d[k]! + x : là encore, la clé n'est cherchée qu'une fois.
    private method(bool) writeNumberInMap(target: Value, base: Value, index: Value, value: Value) {
        let type = elementOf(base.type);
        if (!isNumeric(type) || value.type != type || !isSimple(index)) { return false; }
        if (value.kind is Binary(op, old, by)) {
            if (op == Op.Otherwise || old.type != type || by.type != type || !isSimple(by)) { return false; }
            let start: Value? = match (old.kind) {
                Unwrap => null;
                Otherwise(_, _, values) => values[1];
                Builtin(_, name, args) => if (name == "get" && args.length == 2) args[1] else null;
                else => null;
            };
            let isRead = match (old.kind) {
                Unwrap(operand) => isSameReading(target, operand);
                Otherwise(_, known, _) => isSameReading(target, known);
                Builtin(receiver, name, args) => name == "get" && isSameReading(base, receiver!) && isSameReading(index, args[0]);
                else => false;
            };
            if (!isRead || start != null && !isAlone(start)) { return false; }
            let r = w.r;
            let map = w.write(base, true).r;
            let key = w.write(index, true);
            let i = w.findInMap(base.type, map, key);
            let absent = r.label();
            let end = r.label();
            r.branchNumber(Test.Less, i, 0, absent);
            r.away(absent, () => {
                let first = if (start != null) Value { span: value.span, type: type, kind: ValueKind.Binary(op, start, by) } else value;
                w.storeInMap(base.type, map, key, w.write(first, true));
                r.jump(end);
            });
            let got = w.write(by, true);
            let at = w.valueAt(base.type, map, i);
            let n = r.small(got.r);
            if (isInt(type) && n != null && op is Add or Subtract && !w.isSure()) { r.addNumber(at, if (op == Op.Add) n else -n, 8); }
            else {
                let kept = keptSpot(at);
                w.storeTo(kept, Got { r: w.writeArithmetic(op, type, w.loadFrom(kept, type).r, got.r, value.span) }, type);
            }
            r.place(end);
            return true;
        }
        return false;
    }

    // variable += valeur, sans passer par un autre registre.
    private method writeInto(to: int, op: Op, type: Type, by: int, span: Span) {
        let step = match (op) {
            Add => Step.Add; Subtract => Step.Subtract; Multiply => Step.Multiply; BitAnd => Step.And; BitOr => Step.Or; BitXor => Step.Xor;
            else => Step.Nothing;
        };
        if (isInt(type) && op is Add or Subtract or Multiply) { w.writeSure(to, op, to, by, span); return; }
        if (isInt(type) && !(step is Nothing)) { w.r.applyTo(to, step, to, by); return; }
        w.r.copy(to, w.writeArithmetic(op, type, to, by, span));
    }

    // Une adresse calculée une seule fois, si l'on s'en sert deux fois.
    private method(Spot) keptSpot(at: Spot) {
        return if (at.index == NONE) at else Spot { base: w.r.address(at), about: if (at.about is Head) About.Any else aboutPart(at.about) };
    }

    // cible ??= valeur : la cible est calculée une fois, et la valeur seulement si elle contient null.
    method writeFill(target: Value, value: Value) {
        let r = w.r;
        let end = r.label();
        if (target.kind is Index(base, index) && isMap(base.type)) {
            let type = base.type;
            let element = elementOf(type);
            let map = w.write(base, false).r;
            let key = w.write(index, false);
            let i = w.findInMap(type, map, key);
            let empty = r.label();
            r.branchNumber(Test.Less, i, 0, empty);
            if (isNullable(element)) { r.branchNumber(Test.Equal, w.presence(element, w.loadFrom(w.valueAt(type, map, i), element)), 0, empty); }
            r.jump(end);
            r.place(empty);
            let mark = w.temps.length;
            w.storeInMap(type, map, key, w.writeOwned(value));
            w.releaseTemps(mark);
            r.place(end);
            return;
        }
        let place = w.placeOf(target, true);
        let isWeak = isWeakPlace(target);
        var current = if (place.r != NONE) Got { r: place.r } else w.loadFrom(place.spot(), target.type);
        if (isWeak) { current = w.own(target.type, Got { r: w.engine("weakLoad", [current.r]) }); }     // l'objet a pu disparaître
        r.branchNumber(Test.NotEqual, w.presence(target.type, current), 0, end);
        let mark = w.temps.length;
        store(place, target.type, isWeak, value);
        w.releaseTemps(mark);
        r.place(end);
    }

    // Range cette valeur à la place de l'ancienne.
    method store(place: Place, type: Type, isWeak: bool, value: Value) {
        if (!isWeak && !hasRefs(type)) {
            let got = w.write(value, true);
            if (place.r != NONE) { w.r.copy(place.r, got.r); return; }
            // « p = f(p) », ou « p = Point { x: p.y } » : la valeur est toujours complète avant d'être rangée.
            w.storeTo(place.spot(), got, type);
            return;
        }
        let got = if (isWeak) w.writeWeak(value) else w.writeOwned(value);
        // L'ancienne valeur est relâchée en dernier : elle peut contenir la nouvelle.
        if (place.r != NONE) {
            let old = w.r.copyOf(place.r);
            w.r.copy(place.r, got.r);
            w.release(type, Got { r: old }, isWeak);
            return;
        }
        let at = keptSpot(place.spot());
        let old = if (isBig(type)) w.copied(Got { at: at }, type) else w.loadFrom(at, type);
        w.storeTo(at, got, type);
        w.release(type, old, isWeak);
    }

    // --- Choix ---

    method writeIf(condition: Value, body: TypedBlock, otherwise: TypedStmt?) {
        let r = w.r;
        let tests = testsOf(condition);
        if (tests.length > 0) {
            w.writeNamed(tests, () => writeBlock(body), if (otherwise != null) () => write(otherwise!) else null);
            return;
        }
        if (w.knownCondition(condition) == false) {
            if (otherwise != null) { write(otherwise); }
            return;
        }
        let no = r.label();
        w.branchOn(condition, no, false);
        writeBlock(body);
        if (otherwise == null) { r.place(no); return; }
        let end = r.label();
        r.jump(end);
        r.place(no);
        write(otherwise);
        r.place(end);
    }

    method writeMatch(s: TypedStmt, choice: TypedChoice) {
        let value = choice.value;
        w.enter();
        let mark = w.temps.length;
        let isLasting = w.isLasting(value);
        let got = w.settle(value.type, if (isLasting) w.write(value, true) else w.writeOwned(value), false);
        if (!isLasting) { w.track(got, value.type, false); }        // gardée en vie : un cas peut modifier la variable
        w.releaseTemps(mark);
        w.writeArms(choice, got, i => write(choice.arms[i].body!));
        w.leave(s.ends);
    }

    // --- Boucles ---

    method writeLoop(s: TypedStmt, first: TypedStmt?, condition: Value?, step: TypedStmt?, body: TypedBlock) {
        let r = w.r;
        w.enter();      // la variable du for vit dans son propre bloc
        if (first != null) { write(first); }
        let end = r.label();
        r.depth++;
        let top = r.label();
        let next = r.label();
        let tests = if (condition != null) testsOf(condition) else [];
        r.place(top);
        w.enter(true, end, next);
        if (tests.length > 0) { w.writeTests(tests, end); }
        else if (condition != null) { w.branchOn(condition, end, false); }
        writeAll(body);
        r.place(next);
        if (first != null && first.kind is Let(variable, _) && variable.isShared) { writeFreshBox(variable); }
        if (step != null) { write(step); }
        r.jump(top);
        r.depth--;
        r.place(end);
        w.leave(s.ends);
    }

    // `for (let i in 1..10)`. La dernière valeur peut être le plus grand des entiers : ce qui la suit est alors le plus petit, et le dernier tour se
    // reconnaît par « différent de », pas par « plus petit que ».
    method writeForRange(x: Variable, range: TypedRange, body: TypedBlock) {
        let r = w.r;
        w.enter();
        let count = (v: Value) => {
            let mark = w.temps.length;
            let written = w.write(v, true).r;
            let got = if (r.numbers[written] != null) written else r.copyOf(written);
            w.releaseTemps(mark);
            return got;
        };
        let isShort = range.step == null;
        let i = r.copyOf(count(range.first));
        w.vary(i);
        let last = count(range.last);
        let by = if (let step = range.step) count(step) else r.number(1);
        let left = r.register();
        let end = r.label();
        if (isShort) { r.branch(if (range.isExclusive) Test.GreaterEqual else Test.Greater, i, last, end); }
        else {
            r.copy(left, w.engine("countSteps", [i, last, by, r.number(if (range.isExclusive) 1 else 0), w.where(range.step!.span)]));
            r.branchNumber(Test.Equal, left, 0, end);
        }
        let limit = if (!isShort || range.isExclusive) last else if (r.numbers[last] != null) r.number(wrap(r.numbers[last]! + 1)) else r.applyNumber(Step.Add, last, 1);
        r.depth++;
        let top = r.label();
        let next = r.label();
        r.place(top);
        w.enter(true, end, next);
        if (isChar(x.type)) {       // de U+D800 à U+DFFF, ce ne sont pas des caractères
            r.branchNumber(Test.Below, r.applyNumber(Step.Subtract, i, 0xD800), 0x800, next);
        }
        w.house(x, Home { got: Got { r: i } });
        writeAll(body);
        r.place(next);
        if (isShort) {
            r.applyTo(i, Step.Add, i, by);
            r.branch(if (range.isExclusive || r.numbers[limit] != null && r.numbers[limit]! > r.numbers[last]!) Test.Less else Test.NotEqual, i, limit, top);
        } else {
            r.applyTo(left, Step.Subtract, left, r.number(1));
            r.branchNumber(Test.Equal, left, 0, end);
            r.applyTo(i, Step.Add, i, by);
            r.jump(top);
        }
        r.depth--;
        r.place(end);
        w.leave(false);
    }

    // Deux variables : la clé et la valeur d'un dictionnaire, sinon l'indice et l'élément.
    // Les lignes ou les octets d'un fichier, que rien d'autre que cette boucle ne verra : elle les lit au fur et à mesure. Voir
    // runtime/engine/readers.gp.
    private method(bool) writeFileLoop(x: Variable, second: Variable?, values: Value, body: TypedBlock) {
        let r = w.r;
        let given = match (values.kind) {
            Unwrap(operand) => operand;
            Otherwise(_, value, others) => if (others[1].kind is List(elements) && elements.length == 0) value else null;
            OrLeave(_, value, _, _) => value;
            else => null;
        };
        if (given == null || w.gen.isDebug) { return false; }
        let path = if (given.kind is Builtin(_, name, args) && name is "readLines" or "readBytes" && args.length == 1) args[0] else null;
        if (path == null || path.kind is Builtin(_, name, _) && name == "inside") { return false; }
        let type = values.type;
        let element = elementOf(type);
        w.enter();
        let mark = w.temps.length;
        let reader = w.engine("openReader", [w.write(path, true).r, w.typeBlock(type), r.number(if (isText(element)) 0 else w.sizeOf(element))]);
        w.releaseTemps(mark);
        let end = r.label();
        match (values.kind) {
            Unwrap => w.panicIf(Test.Equal, reader, r.number(0), () => w.run("panic", [w.literal(NULL_USED), w.where(values.span)]));
            OrLeave(_, _, _, exit) => {
                let no = r.label();
                r.branchNumber(Test.Equal, reader, 0, no);
                r.away(no, () => writeExit(exit));
            }
            else => {}
        }
        w.locals.push(Kept { key: w.newKey(), got: Got { }, type: type, action: () => w.run("closeReader", [reader]) });
        r.branchNumber(Test.Equal, reader, 0, end);
        let list = r.copyOf(r.load(Spot { base: reader, offset: READER_LIST }));
        let i = r.copyOf(r.number(0));
        let at = if (second != null) r.copyOf(r.number(0)) else i;
        for (let v in [list, i, at]) { w.vary(v); }
        r.depth++;
        let top = r.label();
        let ready = r.label();
        r.place(top);
        w.enter(true, end, top);
        r.branch(Test.Less, i, r.load(Spot { base: list, offset: LIST_LENGTH, about: About.Head }), ready);
        r.copy(list, w.engine("nextPiece", [reader]));
        r.copy(i, r.number(0));
        r.branchNumber(Test.Equal, list, 0, end);
        r.place(ready);
        if (second != null) {
            w.house(x, Home { got: Got { r: r.copyOf(at) } });
            r.applyTo(at, Step.Add, at, r.number(1));
        }
        hold(second ?? x, w.loadFrom(w.elementAt(r.load(Spot { base: list, offset: LIST_DATA, about: About.Head }), i, w.sizeOf(element), w.aboutItem(element)), element));
        r.applyTo(i, Step.Add, i, r.number(1));
        writeAll(body);
        r.jump(top);
        r.depth--;
        r.place(end);
        w.leave(false);
        return true;
    }

    method writeForEach(x: Variable, second: Variable?, values: Value, body: TypedBlock) {
        if (writeFileLoop(x, second, values, body)) { return; }
        let r = w.r;
        let type = values.type;
        w.enter();
        let mark = w.temps.length;
        let count = w.sizeOfRow(type);
        // Un tableau de taille fixe se parcourt sur une copie, inutile si rien ne peut le modifier.
        let isFixed = count != null
            && match (values.kind) { Local(variable) => !variable.isVar; Constant => true; else => false; };
        var list = Got { };
        if (isFixed) { list = w.write(values, true); }
        else {
            list = w.settle(type, w.writeOwned(values), false);     // gardé en vie pendant tout le parcours
            w.releaseTemps(mark);
            w.locals.push(Kept { key: w.newKey(), got: list, type: type, isWalked: isMap(type) });
        }
        let i = r.copyOf(if (isMap(type)) r.load(Spot { base: list.r, offset: MAP_FIRST, about: About.Head }) else r.number(0));
        w.vary(i);
        // L'indice dans un texte se compte en caractères, et non en octets.
        let at = if (second != null && isText(type)) r.copyOf(r.number(0)) else i;
        if (at != i) { w.vary(at); }
        if (isMap(type)) { r.addNumber(Spot { base: list.r, offset: MAP_WALKERS, about: About.Head }, 1, 4); }
        let end = r.label();
        r.depth++;
        let top = r.label();
        r.place(top);
        w.enter(true, end, top);
        // Le corps peut modifier le tableau : sa longueur est relue à chaque tour.
        let length = if (count != null) r.number(count) else r.load(Spot { base: list.r, offset: if (isMap(type)) MAP_USED else if (isText(type)) TEXT_LENGTH else LIST_LENGTH, about: About.Head }, if (isText(type)) 4 else 8);
        r.branch(Test.GreaterEqual, i, length, end);
        if (isMap(type)) { writeEntry(x, second, type, list.r, i, top); }
        else {
            let item = second ?? x;
            if (second != null) { w.house(x, Home { got: Got { r: r.copyOf(at) } }); }
            if (isText(type)) {
                let c = r.register();
                r.loadTo(c, Spot { base: list.r, index: i, offset: TEXT_DATA, about: About.Head }, 1);
                let long = r.label();
                let done = r.label();
                r.branchNumber(Test.GreaterEqual, c, 128, long);
                r.applyTo(i, Step.Add, i, r.number(1));
                r.away(long, () => {
                    let start = r.address(Spot { base: list.r, index: i, offset: TEXT_DATA, about: About.Head });
                    r.applyTo(i, Step.Add, i, w.engine("charSize", [c]));
                    r.copy(c, w.engine("readChar", [start]));
                    r.jump(done);
                });
                r.place(done);
                if (at != i) { r.applyTo(at, Step.Add, at, r.number(1)); }
                w.house(item, Home { got: Got { r: c } });
            } else {
                let start = if (count != null) r.address(list.at) else r.load(Spot { base: list.r, offset: LIST_DATA, about: About.Head });
                let got = w.loadFrom(w.elementAt(start, i, w.sizeOf(elementOf(type)), if (count != null) About.Any else w.aboutItem(elementOf(type))), elementOf(type));
                hold(item, got);
                r.applyTo(i, Step.Add, i, r.number(1));
            }
        }
        writeAll(body);
        r.jump(top);
        r.depth--;
        r.place(end);
        w.leave(false);
    }

    // La variable d'un parcours : sa propre copie de l'élément, dont elle retient ce qu'il désigne.
    private method hold(x: Variable, got: Got) {
        let home = if (isBig(x.type)) w.settle(x.type, w.copied(got, x.type), false) else got;
        w.house(x, Home { got: home });
        w.retain(x.type, home);
        w.track(home, x.type, false);
    }

    private method writeEntry(x: Variable, second: Variable?, type: Type, map: int, i: int, top: int) {
        let r = w.r;
        let hash = r.load(Spot { base: r.load(Spot { base: map, offset: MAP_HASHES, about: About.Head }), index: i, scale: 4, about: About.Item }, 4);
        let old = r.copyOf(i);
        r.applyTo(i, Step.Add, i, r.number(1));
        r.branchNumber(Test.Equal, hash, 0, top);       // une entrée supprimée
        if (second != null) { hold(second, w.loadFrom(w.valueAt(type, map, old), second.type)); }
        hold(x, w.loadFrom(w.keyAt(type, map, old), x.type));
    }

    // --- Sauts ---

    method writeJump(isBreak: bool) {
        var scope = w.scope!;
        while (!scope.isLoop && !isLast(scope)) { scope = scope.outer!; }
        w.releaseLeaving(scope.temps);
        w.releaseLocals(scope.first, 0);
        if (let region = scope.region) {
            if (isBreak) { region.hasBreak = true; } else { region.hasContinue = true; }
            w.r.copy(region.exit, w.r.number(if (isBreak) 2 else 3));
            w.r.jump(region.label);
            return;
        }
        w.r.jump(if (isBreak) scope.stop else scope.next);
    }

    method writeGive(value: Value) {
        let giver = w.giver!;
        let mark = w.temps.length;
        let got = w.writeOwned(value);
        if (giver.mayGiveAgain) { w.release(value.type, giver.to, false); }
        w.set(giver.to, got, value.type);
        w.releaseTemps(mark);
        writeGiven();
    }

    // La valeur du cas est rangée : on va à la fin du cas, en passant par les « finally ».
    method writeGiven() {
        let giver = w.giver!;
        var scope = w.scope!;
        while (scope != giver.scope && !isLast(scope)) { scope = scope.outer!; }
        w.releaseLeaving(scope.temps);
        w.releaseLocals(scope.first, 0);
        if (scope != giver.scope && let region = scope.region) {
            region.hasGive = true;
            w.r.copy(region.exit, w.r.number(4));
            w.r.jump(region.label);
            return;
        }
        w.r.jump(giver.end);
    }

    // return, throw, break, continue, exit ou un bloc qui s'en va, au milieu d'une instruction, à droite de « ?? » : ce qui était déjà calculé est
    // relâché.
    method writeExit(s: TypedStmt) {
        let mark = w.temps.length;
        let slots = w.markSlots();
        match (s.kind) {
            Return(value) => writeReturn(value, mark);
            Throw(value) => writeThrow(s, value, mark);
            Break => writeJump(true);
            Continue => writeJump(false);
            Nested(block) => writeBlock(block);
            else => write(s);               // exit(0)
        }
        w.freeSlots(slots);
    }

    // `mark` : les temporaires qui existaient avant ; ils sont relâchés aussi, mais serviront encore si l'on n'est pas parti.
    method writeReturn(value: Value?, mark: int) {
        if (value == null) {
            writeLeave(null, 0);
            return;
        }
        // Renvoyer une variable locale transmet sa référence sans toucher au compteur. Un paramètre, une donnée de motif ou une variable
        // d'une fonction englobante est emprunté.
        let first = closest()?.first ?? 0;
        var moved = 0;
        if (value.kind is Local(variable) && !variable.isWeak && !variable.isShared && value.type == variable.type) {
            let home = w.homes[variable]!.got;
            let kept = w.locals.slice(first).find(l => l.got.r == home.r && l.got.at == home.at && !l.isWalked && !l.isBox);
            if (kept != null) { moved = kept.key; }
        }
        let got = if (moved != 0) Got { r: w.homes[variableOf(value)!]!.got.r, at: w.homes[variableOf(value)!]!.got.at } else w.writeOwned(value);
        writeLeave(got, moved);
        while (w.temps.length > mark) { w.temps.pop(); }
    }

    // Le bloc le plus proche dont on ne sort que par son « finally ».
    method(Nest?) closest() {
        var scope = w.scope;
        while (scope != null && !isLast(scope)) { scope = scope.outer; }
        return scope;
    }
    method(bool) isLast(scope: Nest) { return scope.region?.isLast ?? false; }

    // Quitte la fonction, qui renvoie cette valeur. `moved` : la variable dont la référence est transmise à l'appelant.
    method writeLeave(got: Got?, moved: int) {
        let r = w.r;
        let scope = closest();
        let type = w.result;
        if (scope != null && let region = scope.region) {
            if (got != null && type != null) { w.set(region.result, got, type); }
            w.releaseLeaving(scope.temps);
            w.releaseLocals(scope.first, moved);
            region.hasReturn = true;
            r.copy(region.exit, r.number(1));
            r.jump(region.label);
            return;
        }
        w.releaseLeaving(0);
        if (got == null || type == null) {
            w.releaseLocals(0, moved);
            w.become();
            r.leave(if (w.isPart) r.number(0) else if (w.inConstructor) w.self.r else NONE);
            return;
        }
        if (isBig(type)) {
            w.copyBytes(Spot { base: w.resultAt }, got.at, w.sizeOf(type));
            w.releaseLocals(0, moved);
            r.leave(NONE);
            return;
        }
        w.releaseLocals(0, moved);
        r.leave(got.r);
    }

    // La classe parente remplit d'abord sa part de l'objet. Si le reste échoue, `done` dit que celle-ci est complète.
    method writeSuper(target: MethodSymbol, args: Value[]) {
        let source = sourceOf(target);
        let given = [w.self.r];
        for (let a in args) { given.push(w.given(w.write(a, false), a.type)); }
        w.r.call(w.done, w.gen.body(source), given);
        w.checkThrown(target.risk);
        let parent = w.typeBlock(w.owner!.parent!.type);
        w.r.copy(w.done, parent);
        if (target.isReceived()) { w.run("become", [w.self.r, parent]); }      // `source` n'en a fait qu'un objet de sa propre classe
    }

    // --- Erreurs ---

    method writeThrow(s: TypedStmt, value: Value, mark: int) {
        let r = w.r;
        let known = if (value.kind is Local(variable)) w.held.find(c => c.variable == variable)?.error else null;
        var thrown = NONE;
        if (known != null) {        // elle garde la ligne où elle a été lancée d'abord
            r.addNumber(Spot { base: known }, 1, 4);
            r.store(w.gen.thrown(), known);
            thrown = known;
        } else if (isAnyException(value.type)) {
            thrown = w.writeOwned(value).r;
            r.store(w.gen.thrown(), thrown);
        } else {
            let got = w.writeOwned(value);
            let size = ERROR_VALUE + roundUp(w.sizeOf(value.type), 8);
            let error = w.allocate(size, w.block(w.gen.errorType(value.type)));
            r.store(Spot { base: error, offset: ERROR_WHERE }, if (w.file.isLibrary) r.load(w.gen.site()) else w.where(s.span));
            w.storeTo(Spot { base: error, offset: ERROR_VALUE }, got, value.type);
            r.store(w.gen.thrown(), error);
            thrown = error;
        }
        r.mark(MARK_THROW, 0, thrown);
        w.escape(0);
        while (w.temps.length > mark) { w.temps.pop(); }        // déjà relâchés
    }

    // Une erreur, un « return » ou un saut passe d'une étape à la suivante : le corps, puis les « catch », puis le « finally », puis ce
    // qu'il a interrompu.
    method writeTry(s: TypedStmt, body: TypedBlock, handlers: TypedHandler[], last: TypedBlock?) {
        w.enter();
        if (last != null) { writeProtected(body, handlers, last); } else { writeHandled(body, handlers); }
        w.leave(s.ends);
    }

    private method(Shelter) enterRegion(region: Shelter) {
        w.scope = Nest { outer: w.scope, first: w.locals.length, region: region, temps: w.temps.length };
        w.r.mark(MARK_OPEN, 0, NONE);
        return region;
    }

    method writeProtected(body: TypedBlock, handlers: TypedHandler[], last: TypedBlock) {
        let r = w.r;
        let type = if (w.inConstructor) null else w.result;
        let exit = r.copyOf(r.number(0));
        var result = Got { };
        if (type != null) {
            result = w.settle(type, w.nothing(type), true);
            w.track(result, type, false);
        }
        let resultKey = if (type != null && hasRefs(type)) w.locals.last().key else 0;
        let region = enterRegion(Shelter { label: r.label(), isLast: true, temps: w.temps.length, exit: exit, result: result });
        writeHandled(body, handlers);
        w.leave(true);
        r.place(region.label);
        var error = NONE;
        var errorKey = 0;
        if (region.isThrown) {      // mise de côté pendant le « finally »
            error = r.load(w.gen.thrown());
            r.storeNumber(w.gen.thrown(), 0, 8);
            w.track(Got { r: error }, w.gen.program.types.anyException, false);
            errorKey = w.locals.last().key;
        }
        if (writeBlock(last)) { return; }
        if (region.isThrown) {
            let none = r.label();
            r.branchNumber(Test.Equal, error, 0, none);
            r.store(w.gen.thrown(), error);
            w.escape(errorKey);
            r.place(none);
            w.locals.pop();
        }
        for (let i, isUsed in [region.hasReturn, region.hasBreak, region.hasContinue, region.hasGive]) {
            if (!isUsed) { continue; }
            let none = r.label();
            r.branchNumber(Test.NotEqual, exit, i + 1, none);
            if (i == 3) { writeGiven(); }
            else if (i > 0) { writeJump(i == 1); }
            else if (type != null) { writeLeave(result, resultKey); }
            else { writeLeave(null, 0); }
            r.place(none);
        }
    }

    // Le corps, puis les « catch », dont le premier qui convient est exécuté.
    method writeHandled(body: TypedBlock, handlers: TypedHandler[]) {
        if (handlers.length == 0) { writeBlock(body); return; }
        let r = w.r;
        let region = enterRegion(Shelter { label: r.label(), isLast: false, temps: w.temps.length });
        w.gen.guards.push(handlers.map(h => h.variable.type));
        r.mark(MARK_GUARD, w.gen.guards.length - 1, NONE);
        writeBlock(body);
        w.leave(true);
        if (!region.isThrown) { return; }       // rien à attraper
        let end = r.label();
        r.jump(end);
        r.place(region.label);
        let error = r.load(w.gen.thrown());
        var hasAll = false;
        for (let h in handlers) {
            let type = h.variable.type;
            let isAny = isAnyException(type);
            hasAll = isAny && !w.gen.hasTasks;      // rien n'attrape l'arrêt d'une tâche
            let next = r.label();
            if (isAny && !hasAll) { r.branch(Test.Equal, error, w.block(w.gen.stoppedBlock()), next); }
            else if (!hasAll) { r.branch(Test.NotEqual, r.load(Spot { base: error, offset: 8 }), w.block(w.gen.errorType(type)), next); }
            w.enter();
            r.storeNumber(w.gen.thrown(), 0, 8);
            w.track(Got { r: error }, w.gen.program.types.anyException, false);
            // Empruntée à l'erreur.
            w.house(h.variable, Home { got: if (isAny) Got { r: error } else w.loadFrom(Spot { base: error, offset: ERROR_VALUE }, type) });
            w.held.push(Held { variable: h.variable, error: error });
            writeAll(h.body);
            w.held.pop();
            r.jump(end);
            r.place(next);
            if (hasAll) { break; }
        }
        if (!hasAll) { w.escape(0); }
        r.place(end);
    }
}

private method(Variable?) variableOf(v: Value) { return if (v.kind is Local(variable)) variable else null; }
