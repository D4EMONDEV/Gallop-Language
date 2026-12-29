// Les fonctions que demande un type : relâcher ce que contient un objet, comparer deux valeurs, résumer une clé, afficher.
//
// Elles sont écrites seulement si le programme s'en sert, et reçoivent une grande valeur par son adresse.
import m_builtins;
import m_ir;
import m_layout;
import m_writer;
import type;

// Ce qu'il y a à relâcher à cette place d'un objet.
private struct Part { type: Type; offset: int; isWeak: bool; }

class TypeWriter {
    let w: Writer;

    private method(int) param() {
        let p = w.r.register();
        w.r.params.push(p);
        return p;
    }
    // Une valeur reçue.
    private method(Got) value(type: Type) {
        if (isBig(type)) { return Got { at: Spot { base: param() } }; }
        let p = w.r.register(isReal(type));
        w.r.params.push(p);
        return Got { r: p };
    }

    // --- Relâcher ---
    // Ces fonctions renvoient l'objet qu'il reste à relâcher, ou 0 : voir dropFrom, dans runtime/engine/memory.gp.

    // Les champs d'un objet, du dernier au premier.
    method writeDropFields(fields: FieldSymbol[], at: (FieldSymbol) => int) {
        let object = param();
        dropEach(fields.filter(f => f.isWeak() || hasRefs(f.type)).map(f => Part { type: f.type, offset: at(f), isWeak: f.isWeak() }), object);
    }

    private method dropEach(parts: Part[], object: int) {
        let last = parts.length > 0 && !parts[0].isWeak && !isBig(parts[0].type);
        for (let i in parts.length - 1..0 by -1) {
            let p = parts[i];
            let got = w.loadFrom(Spot { base: object, offset: p.offset }, p.type);
            if (i == 0 && last) { w.r.leave(got.r); return; }
            w.release(p.type, got, p.isWeak);
        }
        finish();
    }
    private method finish() { w.r.leave(w.r.number(0)); }

    method writeDropCases(s: TypeSymbol) {
        let r = w.r;
        let object = param();
        let tag = r.load(Spot { base: object, offset: CASE_TAG });
        for (let c in s.cases) {
            if (!c.fields.any(f => hasRefs(f.type))) { continue; }
            let next = r.label();
            r.branchNumber(Test.NotEqual, tag, c.index, next);
            let layout = w.sizes().ofCase(c);
            let parts: Part[] = [];
            for (let i, f in c.fields) { if (hasRefs(f.type)) { parts.push(Part { type: f.type, offset: layout.offsets[i], isWeak: false }); } }
            dropEach(parts, object);
            r.place(next);
        }
        finish();
    }

    // Une seule valeur, à cette place : dans une boîte, ou dans l'objet qui transporte une erreur.
    method writeDropValue(type: Type, offset: int, isWeak: bool) {
        let object = param();
        dropEach([Part { type: type, offset: offset, isWeak: isWeak }], object);
    }

    method writeDropList(type: Type) {
        let r = w.r;
        let list = param();
        let element = elementOf(type);
        if (hasRefs(element)) {
            let i = r.copyOf(r.load(Spot { base: list, offset: LIST_LENGTH, about: About.Head }));
            downward(i, () => {
                w.release(element, w.loadFrom(w.elementAt(r.load(Spot { base: list, offset: LIST_DATA, about: About.Head }), i, w.sizeOf(element), w.aboutItem(element)), element));
            });
        }
        w.run("freeList", [list, r.number(w.sizeOf(element))]);
        finish();
    }

    // De i - 1 à 0.
    private method downward(i: int, body: () => void) {
        let r = w.r;
        let end = r.label();
        r.depth++;
        let top = r.label();
        r.place(top);
        r.applyTo(i, Step.Subtract, i, r.number(1));
        r.branchNumber(Test.Less, i, 0, end);
        body();
        r.jump(top);
        r.depth--;
        r.place(end);
    }

    method writeDropMap(type: Type) {
        let r = w.r;
        let map = param();
        let key = keyOf(type);
        let element = elementOf(type);
        if (hasRefs(key) || hasRefs(element)) {
            let i = r.copyOf(r.load(Spot { base: map, offset: MAP_USED, about: About.Head }));
            downward(i, () => {
                let next = r.label();
                r.branchNumber(Test.Equal, r.load(Spot { base: r.load(Spot { base: map, offset: MAP_HASHES, about: About.Head }), index: i, scale: 4 }, 4), 0, next);
                w.release(key, w.loadFrom(w.keyAt(type, map, i), key));
                w.release(element, w.loadFrom(w.valueAt(type, map, i), element));
                r.place(next);
            });
        }
        w.run("freeMap", [map]);
        finish();
    }

    // Les références d'une struct ou d'un tableau de taille fixe, dont on reçoit l'adresse.
    method writeReferences(type: Type, isKept: bool) {
        w.referencesOf(type, Spot { base: param() }, isKept);
        w.r.leave(NONE);
    }

    // Copie un objet, pour « with ».
    method writeTwin(s: TypeSymbol) {
        let r = w.r;
        let object = param();
        let size = w.sizes().objectSize(s);
        let copy = w.allocate(size, w.typeBlock(s.type));
        w.copyBytes(Spot { base: copy, offset: HEAD }, Spot { base: object, offset: HEAD }, size - HEAD);
        for (let f in s.fields) {
            if (!f.isWeak() && !hasRefs(f.type)) { continue; }
            let got = w.loadFrom(Spot { base: copy, offset: w.sizes().offset(s, f) }, f.type);
            if (f.isWeak()) { w.run("weakRetain", [got.r]); }
            else if (isBig(f.type)) { w.retain(f.type, got); }
            else { w.retain(f.type, got); }
        }
        r.leave(copy);
    }

    // --- Comparer ---

    private method differs(type: Type, a: Got, b: Got, no: int) {
        w.r.branchNumber(Test.Equal, w.writeEqual(type, a, b), 0, no);
    }

    // Deux valeurs dont le contenu compte. Renvoie 1 si elles sont égales, sinon 0.
    method writeEquality(type: Type) {
        let r = w.r;
        let a = value(type);
        let b = value(type);
        let no = r.label();
        let yes = r.label();
        match (type.shape) {
            Nullable(base) => {
                if (isOptional(type)) {
                    let has = w.presence(type, a);
                    r.branch(Test.NotEqual, has, w.presence(type, b), no);
                    r.branchNumber(Test.Equal, has, 0, yes);
                } else {
                    let some = r.label();
                    r.branchNumber(Test.NotEqual, a.r, 0, some);
                    r.branchNumber(Test.Equal, b.r, 0, yes);
                    r.jump(no);
                    r.place(some);
                    r.branchNumber(Test.Equal, b.r, 0, no);
                }
                differs(base, w.content(type, a), w.content(type, b), no);
            }
            Struct => {
                for (let f in type.symbol!.fields) {
                    let offset = w.sizes().offset(type.symbol!, f);
                    differs(f.type, w.loadFrom(a.at.plus(offset), f.type), w.loadFrom(b.at.plus(offset), f.type), no);
                }
            }
            Fixed(element, count) => {
                let size = w.sizeOf(element);
                w.eachUpTo(r.number(count), i => {
                    differs(element, w.loadFrom(w.elementAt(a.at.base, i, size), element), w.loadFrom(w.elementAt(b.at.base, i, size), element), no);
                });
            }
            Enum => writeEqualCases(type, a.r, b.r, no, yes);
            List(element) => {
                openContent(type, a.r, b.r, no, yes);
                let size = w.sizeOf(element);
                let same = r.label();
                let other = r.label();
                let i = r.copyOf(r.number(0));
                r.depth++;
                let top = r.label();
                r.place(top);
                r.branch(Test.GreaterEqual, i, r.load(Spot { base: a.r, offset: LIST_LENGTH, about: About.Head }), same);
                differs(element, w.loadFrom(w.elementAt(r.load(Spot { base: a.r, offset: LIST_DATA, about: About.Head }), i, size, w.aboutItem(element)), element),
                    w.loadFrom(w.elementAt(r.load(Spot { base: b.r, offset: LIST_DATA, about: About.Head }), i, size, w.aboutItem(element)), element), other);
                r.applyTo(i, Step.Add, i, r.number(1));
                r.jump(top);
                r.depth--;
                closeContent(type, same, other);
            }
            Map(element, key) => {
                openContent(type, a.r, b.r, no, yes);
                let same = r.label();
                let other = r.label();
                let i = r.copyOf(r.number(-1));
                r.depth++;
                let top = r.label();
                r.place(top);
                r.applyTo(i, Step.Add, i, r.number(1));
                r.branch(Test.GreaterEqual, i, r.load(Spot { base: a.r, offset: MAP_USED, about: About.Head }), same);
                r.branchNumber(Test.Equal, r.load(Spot { base: r.load(Spot { base: a.r, offset: MAP_HASHES, about: About.Head }), index: i, scale: 4 }, 4), 0, top);
                let j = w.findInMap(type, b.r, w.loadFrom(w.keyAt(type, a.r, i), key));
                r.branchNumber(Test.Less, j, 0, other);
                differs(element, w.loadFrom(w.valueAt(type, a.r, i), element), w.loadFrom(w.valueAt(type, b.r, j), element), other);
                r.jump(top);
                r.depth--;
                closeContent(type, same, other);
            }
            else => differs(type, a, b, no);
        }
        r.place(yes);
        r.leave(r.number(1));
        r.place(no);
        r.leave(r.number(0));
    }

    // Un tableau qui se contient lui-même serait comparé sans fin : le moteur retient alors les paires déjà rencontrées.
    private method(bool) isLoop(type: Type) { return mayHold(elementOf(type), type, []); }

    private method openContent(type: Type, a: int, b: int, no: int, yes: int) {
        let r = w.r;
        if (!holdsDecimal(type, [])) { r.branch(Test.Equal, a, b, yes); }      // nan != nan, même dans la même valeur
        let length = if (isMap(type)) MAP_LENGTH else LIST_LENGTH;
        r.branch(Test.NotEqual, r.load(Spot { base: a, offset: length }), r.load(Spot { base: b, offset: length }), no);
        if (isLoop(type)) { r.branchNumber(Test.Equal, w.engine("enterComparison", [a, b]), 0, yes); }
    }
    private method closeContent(type: Type, same: int, other: int) {
        let r = w.r;
        for (let i, label in [same, other]) {
            r.place(label);
            if (isLoop(type)) { w.run("leaveComparison", []); }
            r.leave(r.number(1 - i));
        }
    }

    // Un enum qui transporte des données peut se contenir. L'une d'elles, la suite d'une liste par exemple, est alors comparée après les
    // autres par un tour de boucle, et non par un appel qui remplirait la pile.
    private method writeEqualCases(type: Type, first: int, second: int, no: int, yes: int) {
        let r = w.r;
        let a = r.copyOf(first);
        let b = r.copyOf(second);
        r.depth++;
        let top = r.label();
        r.place(top);
        if (!holdsDecimal(type, [])) { r.branch(Test.Equal, a, b, yes); }
        let bothNull = r.label();
        let present = r.label();
        r.branchNumber(Test.NotEqual, a, 0, bothNull);
        r.branchNumber(Test.Equal, b, 0, yes);
        r.jump(no);
        r.place(bothNull);
        r.branchNumber(Test.Equal, b, 0, no);
        r.place(present);
        let tag = r.load(Spot { base: a, offset: CASE_TAG });
        r.branch(Test.NotEqual, tag, r.load(Spot { base: b, offset: CASE_TAG }), no);
        for (let c in type.symbol!.cases) {
            if (c.fields.length == 0) { continue; }
            let skip = r.label();
            r.branchNumber(Test.NotEqual, tag, c.index, skip);
            let layout = w.sizes().ofCase(c);
            var next: FieldSymbol? = null;
            for (let f in c.fields) { if (underlying(f.type) == type) { next = f; } }
            for (let i, f in c.fields) {
                if (f == next) { continue; }
                differs(f.type, w.loadFrom(Spot { base: a, offset: layout.offsets[i] }, f.type), w.loadFrom(Spot { base: b, offset: layout.offsets[i] }, f.type), no);
            }
            if (next == null) { r.jump(yes); }
            else {
                let offset = layout.offsets[next.index];
                r.copy(a, r.load(Spot { base: a, offset: offset }));
                r.copy(b, r.load(Spot { base: b, offset: offset }));
                r.jump(top);
            }
            r.place(skip);
        }
        r.depth--;
        r.jump(yes);
    }

    // --- Clés ---

    // Le nombre qui résume cette valeur.
    method(int) hashOf(type: Type, got: Got) {
        match (type.shape) {
            String => return w.engine("hashText", [got.r]);
            Struct => {
                let to = w.r.register();
                w.r.call(to, w.gen.hash(type), [w.given(got, type)]);
                return to;
            }
            Class, Interface => return w.engine("mixHash", [w.r.number(0), got.r]);
            else => return got.r;
        }
    }

    method writeHash(type: Type) {
        let v = value(type);
        var h = w.r.number(0);
        for (let f in type.symbol!.fields) {
            h = w.engine("mixHash", [h, hashOf(f.type, w.loadFrom(v.at.plus(w.sizes().offset(type.symbol!, f)), f.type))]);
        }
        w.r.leave(h);
    }

    // L'entrée d'un dictionnaire dont la clé est cette struct, ou -1.
    method writeSearch(type: Type) {
        let map = param();
        let key = value(type);
        let same = w.r.function(w.gen.equality(type));
        w.r.leave(w.engine("findKey", [map, hashOf(type, key), w.given(key, type), same]));
    }

    // De même, mais l'entrée est ajoutée si elle n'existe pas.
    method writePlace(type: Type) {
        let r = w.r;
        let map = param();
        let key = value(type);
        let same = r.function(w.gen.equality(type));
        let hash = hashOf(type, key);
        let i = w.engine("findKey", [map, hash, w.given(key, type), same]);
        let missing = r.label();
        r.branchNumber(Test.Less, i, 0, missing);
        r.leave(i);
        r.place(missing);
        w.retain(type, key);
        let added = w.engine("enterKey", [map, hash]);
        let step = r.load(Spot { base: map, offset: MAP_STEP, about: About.Head });         // la taille des valeurs dépend du dictionnaire
        w.storeTo(Spot { base: r.load(Spot { base: map, offset: MAP_KEYS, about: About.Head }), index: r.apply(Step.Multiply, added, step) }, key, type);
        r.leave(added);
    }

    // --- Afficher ---

    private var pending: string = "";       // texte fixe, pas encore ajouté

    private method flush() {
        if (pending == "") { return; }
        let text = pending;
        pending = "";
        w.run("addText", [w.literal(text)]);
    }

    // Ajoute au texte en construction celui d'une valeur de ce type.
    method writeShow(type: Type) {
        let v = value(type);
        match (type.shape) {
            Struct => writeFields(type.symbol!, v.at);
            Enum => writeCases(type, v.r);
            List(element) => writeElements(element, v.r, null);
            Fixed(element, count) => writeElements(element, v.at.base, count);
            Map(value, key) => writeEntries(type, key, value, v.r);
            else => showValue(type, v);
        }
        flush();
        w.r.leave(NONE);
    }

    // L'objet qui transporte une erreur lancée : la valeur qu'il contient.
    method writeShowError(type: Type) {
        let error = param();
        showValue(type, w.loadFrom(Spot { base: error, offset: ERROR_VALUE }, type));
        flush();
        w.r.leave(NONE);
    }

    // Ajoute cette valeur au texte en construction, comme on l'écrirait dans un programme.
    method addValue(type: Type, got: Got) {
        showValue(type, got);
        flush();
    }

    // Contrairement à println, un texte y garde ses guillemets.
    private method showValue(type: Type, got: Got) {
        let r = w.r;
        let symbol = type.symbol;
        if (symbol != null && hasText(symbol)) {
            flush();
            let end = r.label();
            // Après une erreur, plus aucun code du programme ne s'exécute : ce texte ne servira pas.
            if (textMethod(symbol)!.risk.isReal && w.gen.hasThrow) { r.branchNumber(Test.NotEqual, r.load(w.gen.thrown()), 0, end); }
            let text = r.register();
            r.call(text, w.gen.chosen(textMethod(symbol)!, symbol), [w.given(got, type)]);
            let failed = r.label();
            r.branchNumber(Test.Equal, text, 0, failed);
            w.run("addText", [text]);
            w.releaseAddress(text);
            r.place(failed);
            r.place(end);
            return;
        }
        match (type.shape) {
            String => { flush(); w.run("addQuoted", [got.r]); }
            Char => { flush(); w.run("addQuotedChar", [got.r]); }
            Nullable(base) => {
                flush();
                let absent = r.label();
                let end = r.label();
                r.branchNumber(Test.Equal, w.presence(type, got), 0, absent);
                showValue(base, w.content(type, got));
                flush();
                r.jump(end);
                r.place(absent);
                pending = "null";
                flush();
                r.place(end);
            }
            else => {
                flush();
                Builtins { w: w }.addPart(type, got, 0);
            }
        }
    }

    // Point { x: 1, y: 2 }. Les champs « private » ne se voient pas : « ... » dit qu'il y en a.
    private method writeFields(s: TypeSymbol, at: Spot) {
        pending += s.name() + " {";
        let seen = s.fields.filter(f => !f.decl.isPrivate);
        for (let i, f in seen) {
            pending += "${if (i > 0) "," else ""} ${f.decl.name.text}: ";
            showValue(f.type, w.loadFrom(at.plus(w.sizes().offset(s, f)), f.type));
        }
        if (seen.length < s.fields.length) { pending += "${if (seen.length > 0) "," else ""} ..."; }
        pending += " }";
    }

    // Rond(2.0). Si la dernière donnée est du même enum, comme la suite d'une liste, elle est écrite par un tour de boucle et non par un
    // appel, qui remplirait la pile.
    private method writeCases(type: Type, given: int) {
        let r = w.r;
        let v = r.copyOf(given);
        let depth = r.copyOf(r.number(0));
        let end = r.label();
        let absent = r.label();
        r.depth++;
        let top = r.label();
        r.place(top);
        let isObject = hasRefs(type);       // sans donnée, un cas n'est que son numéro
        if (isObject) { r.branchNumber(Test.Equal, v, 0, absent); }
        let tag = if (isObject) r.load(Spot { base: v, offset: CASE_TAG }) else v;
        for (let c in type.symbol!.cases) {
            let skip = r.label();
            r.branchNumber(Test.NotEqual, tag, c.index, skip);
            pending = c.name.text;
            let layout = w.sizes().ofCase(c);
            let isNested = isNested(c, type);
            for (let i, f in c.fields) {
                pending += if (i == 0) "(" else ", ";
                if (isNested && i == c.fields.length - 1) { continue; }
                showValue(f.type, w.loadFrom(Spot { base: v, offset: layout.offsets[i] }, f.type));
            }
            if (isNested) {
                flush();
                r.copy(v, r.load(Spot { base: v, offset: layout.offsets[c.fields.length - 1] }));
                r.applyTo(depth, Step.Add, depth, r.number(1));
                r.jump(top);
            } else {
                if (c.fields.length > 0) { pending += ")"; }
                flush();
                r.jump(end);
            }
            r.place(skip);
        }
        r.depth--;
        r.place(absent);
        pending = "null";
        flush();
        r.place(end);
        w.run("closeAll", [depth]);
    }

    // La dernière donnée de ce cas est-elle du même enum ?
    private method(bool) isNested(c: CaseSymbol, type: Type) {
        let count = c.fields.length;
        return count > 0 && underlying(c.fields[count - 1].type) == type && !hasText(type.symbol!);
    }

    // [1, 2, 3], ou [...] pour un tableau qui se contient lui-même. `count` : celui d'un tableau de taille fixe, rangé à cette adresse.
    private method writeElements(element: Type, list: int, count: int?) {
        let r = w.r;
        let isShared = count == null;
        let isGuarded = isShared && (hasContent(underlying(element)) || runsText(element, []));
        if (isGuarded) { writeGuard(list); }
        pending += "[";
        flush();
        let end = r.label();
        let i = r.copyOf(r.number(0));
        r.depth++;
        let top = r.label();
        r.place(top);
        r.branch(Test.GreaterEqual, i, if (count != null) r.number(count) else r.load(Spot { base: list, offset: LIST_LENGTH, about: About.Head }), end);
        writeComma(i);
        let start = if (isShared) r.load(Spot { base: list, offset: LIST_DATA, about: About.Head }) else list;
        let isKept = isShared && runsText(element, []);
        var x = w.loadFrom(w.elementAt(start, i, w.sizeOf(element)), element);
        if (isKept) { x = w.copied(x, element); w.retain(element, x); }
        showValue(element, x);
        flush();
        if (isKept) { w.release(element, x); }
        r.applyTo(i, Step.Add, i, r.number(1));
        r.jump(top);
        r.depth--;
        r.place(end);
        pending += "]";
        flush();
        if (isGuarded) { w.run("leaveShow", []); }
    }

    private method writeComma(n: int) {
        let first = w.r.label();
        w.r.branchNumber(Test.Equal, n, 0, first);
        pending += ", ";
        flush();
        w.r.place(first);
    }

    // ["Zoé": 12, "Luc": 9]
    private method writeEntries(type: Type, key: Type, value: Type, map: int) {
        let r = w.r;
        writeGuard(map);
        r.addNumber(Spot { base: map, offset: MAP_WALKERS, about: About.Head }, 1, 4);
        let n = r.copyOf(r.number(0));
        pending += "[";
        flush();
        let end = r.label();
        let i = r.copyOf(r.number(-1));
        r.depth++;
        let top = r.label();
        r.place(top);
        r.applyTo(i, Step.Add, i, r.number(1));
        r.branch(Test.GreaterEqual, i, r.load(Spot { base: map, offset: MAP_USED, about: About.Head }), end);
        r.branchNumber(Test.Equal, r.load(Spot { base: r.load(Spot { base: map, offset: MAP_HASHES, about: About.Head }), index: i, scale: 4 }, 4), 0, top);
        writeComma(n);
        r.applyTo(n, Step.Add, n, r.number(1));
        let isKept = runsText(type, []);
        var k = w.loadFrom(w.keyAt(type, map, i), key);
        var x = w.loadFrom(w.valueAt(type, map, i), value);
        if (isKept) {
            k = w.copied(k, key); w.retain(key, k);
            x = w.copied(x, value); w.retain(value, x);
        }
        showValue(key, k);
        pending += ": ";
        showValue(value, x);
        flush();
        if (isKept) { w.release(key, k); w.release(value, x); }
        r.jump(top);
        r.depth--;
        r.place(end);
        pending += "]";
        flush();
        r.addNumber(Spot { base: map, offset: MAP_WALKERS, about: About.Head }, -1, 4);
        w.run("leaveShow", []);
    }

    private method writeGuard(object: int) {
        let r = w.r;
        flush();
        let fine = r.label();
        r.branchNumber(Test.NotEqual, w.engine("enterShow", [object]), 0, fine);
        pending = "[...]";
        flush();
        r.leave(NONE);
        r.place(fine);
    }
}
