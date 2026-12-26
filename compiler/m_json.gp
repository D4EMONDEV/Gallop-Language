// Traduit les fonctions qui lisent une valeur dans un texte JSON, ou qui l'y écrivent. Seuls les types que le programme lit ou écrit en
// ont besoin. Elles se servent du moteur : runtime/engine/json.gp. Les règles sont celles de c_json.gp.
//
// Une fonction qui lit reçoit l'endroit où ranger la valeur, déjà rempli de zéros. Après une erreur, ce qui s'y trouve peut toujours être
// relâché, même incomplet : c'est celui qui l'a demandée qui s'en charge.
import ast;
import declarations;
import json_types;
import m_builtins;
import m_ir;
import m_layout;
import m_program;
import m_writer;
import ownership;
import type;
import typed;

private let STATE_ROOM = 104;           // la place que prend l'état d'une lecture ou d'une écriture, et celle d'une étape
private let STEP_ROOM = 40;
private let NOW_AT = 16;                // dans cet état : l'endroit où en est la lecture, et s'il y a eu une erreur
private let HAS_FAILED = 40;
private let BRACE = 123;
private let BRACKET = 91;

class JsonCode {
    let w: Writer;
    private var state: int = NONE;      // le registre où est l'adresse de cet état

    // --- Outils ---

    private method(int) param() {
        let p = w.r.register();
        w.r.params.push(p);
        return p;
    }
    private method run(name: string, args: int[]) { w.run(name, [state] + args); }
    private method(int) ask(name: string, args: int[]) { return w.engine(name, [state] + args); }
    private method(int) current(offset: int) { return w.r.load(Spot { base: state, offset: offset }); }
    private method(int) number(n: int) { return w.r.number(n); }

    // Va à cette étiquette si le moteur répond non.
    private method need(answer: int, label: int) { w.r.branchNumber(Test.Equal, answer, 0, label); }

    // Une boucle qui continue tant que le moteur répond oui.
    private method during(name: string, here: int, body: () => void) {
        let r = w.r;
        let end = r.label();
        r.depth++;
        let top = r.label();
        r.place(top);
        need(ask(name, [here]), end);
        body();
        r.jump(top);
        r.depth--;
        r.place(end);
    }

    // Ce qui n'est à écrire que si ce registre contient ce nombre.
    private method onlyIf(a: int, n: int, body: () => void) {
        let next = w.r.label();
        w.r.branchNumber(Test.NotEqual, a, n, next);
        body();
        w.r.place(next);
    }

    private method(int) namesOf(names: string[]) { return w.block(w.gen.nameTable(names)); }

    // --- Appels venus du programme ---

    // Un tableau qui contient la valeur lue dans ce texte ; il est vide après une erreur.
    method(Got) readAll(v: Value, source: Value) {
        let r = w.r;
        let element = elementOf(v.type);
        let size = w.sizeOf(element);
        let text = w.write(source, false).r;
        let list = w.own(v.type, Got { r: w.engine("newList", [w.typeBlock(v.type), number(0), number(size)]) });
        state = r.address(w.slot(STATE_ROOM));
        run("jsonOpen", [text]);
        let at = w.slot(size);
        w.clear(at, size);
        read(element, at);
        let fine = r.label();
        let end = r.label();
        r.branchNumber(Test.NotEqual, ask("jsonFinish", []), 0, fine);
        w.release(element, w.loadFrom(at, element));
        r.jump(end);
        r.place(fine);
        w.storeTo(Spot { base: w.engine("addEmpty", [list.r, number(size)]) }, w.loadFrom(at, element), element);
        r.place(end);
        run("jsonClose", []);
        w.checkThrown(Risk { isReal: true });       // une valeur de départ peut lancer une erreur
        return list;
    }

    // Le texte JSON de cette valeur, avec ce décalage à chaque niveau ; null après une erreur.
    method(Got) writeAll(v: Value, args: Value[]) {
        let r = w.r;
        let got = w.write(args[0], false);
        let indent = w.write(args[1], true).r;
        state = r.address(w.slot(STATE_ROOM));
        run("jsonStart", [indent]);
        let start = r.copyOf(r.load(w.gen.textTop()));
        write(args[0].type, got, false);
        return w.own(v.type, Got { r: ask("jsonResult", [start]) });
    }

    // --- Lecture ---

    // Lit une valeur de ce type, et la range ici.
    private method read(type: Type, at: Spot) {
        let r = w.r;
        let simple = match (type.shape) {
            Int => "jsonInt"; Float => "jsonFloat"; Double => "jsonDouble"; Bool => "jsonBool"; Char => "jsonChar"; String => "jsonText";
            else => "";
        };
        if (simple != "") { run(simple, [r.address(at)]); return; }
        if (type.shape is Nullable(base)) {
            let end = r.label();
            r.branchNumber(Test.NotEqual, ask("jsonIsNull", []), 0, end);
            read(base, at);
            if (isOptional(type)) { r.storeNumber(at.plus(w.sizes().presence(type)), 1, 1); }
            r.place(end);
            return;
        }
        r.call(NONE, w.gen.jsonReader(type), [state, r.address(at)]);
    }

    method writeReader(type: Type) {
        let r = w.r;
        state = param();
        let out = param();
        let end = r.label();
        match (type.shape) {
            Struct => {
                let s = type.symbol!;
                if (isJsonDate(type)) { run("jsonDate", [out]); }
                else { readFields(s.fields, f => Spot { base: out, offset: w.sizes().offset(s, f) }, end); }
            }
            Class => readObject(type.symbol!, out, end);
            Enum => { if (isJson(type)) { readAny(type, out, end); } else { readCase(type, out, end); } }
            List(element) => {
                expect(BRACKET, "un tableau [ ]", end);
                let size = w.sizeOf(element);
                let list = w.engine("newList", [w.typeBlock(type), number(0), number(size)]);
                r.store(Spot { base: out }, list);
                let here = enter(end);
                during("jsonNextItem", here, () => read(element, Spot { base: w.engine("addEmpty", [list, number(size)]) }));
            }
            Fixed(element, count) => readRow(element, count, out, end);
            Map(value, key) => readEntries(type, key, value, out, end);
            else => {}
        }
        r.place(end);
        r.leave(NONE);
    }

    private method expect(sign: int, what: string, fail: int) { need(ask("jsonExpect", [number(sign), w.literal(what)]), fail); }

    // Une nouvelle étape, dans l'objet ou le tableau qui commence.
    private method(int) enter(fail: int) {
        let here = w.r.address(w.slot(STEP_ROOM));
        need(ask("jsonEnter", [here]), fail);
        return here;
    }

    private method readObject(s: TypeSymbol, out: int, end: int) {
        let r = w.r;
        expect(BRACE, "un objet { }", end);
        let size = w.sizes().objectSize(s);
        let object = w.allocate(size, w.typeBlock(s.type));
        w.clear(Spot { base: object, offset: HEAD }, size - HEAD);
        let fail = r.label();
        readFields(s.fields, f => Spot { base: object, offset: w.sizes().offset(s, f) }, fail);
        r.store(Spot { base: out }, object);
        r.jump(end);
        r.place(fail);
        w.run("abandon", [object]);
    }

    // Exactement ce nombre d'éléments.
    private method readRow(element: Type, count: int, out: int, end: int) {
        let r = w.r;
        expect(BRACKET, "un tableau de ${count} élément${if (count > 1) "s" else ""}", end);
        let start = r.copyOf(current(NOW_AT));
        let here = enter(end);
        let n = r.copyOf(number(0));
        during("jsonNextItem", here, () => {
            let extra = r.label();
            let next = r.label();
            r.branchNumber(Test.GreaterEqual, n, count, extra);
            read(element, w.elementAt(out, n, w.sizeOf(element)));
            r.jump(next);
            r.place(extra);
            run("jsonSkip", []);
            r.place(next);
            r.applyTo(n, Step.Add, n, number(1));
        });
        r.branchNumber(Test.Equal, n, count, end);
        run("jsonMiscounted", [start, number(count), n]);
    }

    // Les champs d'une struct, d'une classe ou d'un cas d'enum, dans un objet JSON.
    private method readFields(fields: FieldSymbol[], placeOf: (FieldSymbol) => Spot, fail: int) {
        let r = w.r;
        let seen = fields.filter(isInJson);
        let count = seen.length;
        let has = w.slot(max(count, 1));        // un octet par champ : l'a-t-on trouvé ?
        w.clear(has, count);
        expect(BRACE, "un objet { }", fail);
        let here = enter(fail);
        during("jsonNextField", here, () => {
            if (count == 0) { run("jsonSkip", []); return; }
            let i = ask("jsonField", [here, namesOf(seen.map(f => jsonName(f.decl))), number(count)]);
            let next = r.label();
            for (let k, f in seen) {
                onlyIf(i, k, () => {
                    let at = placeOf(f);
                    if (hasRefs(f.type)) {      // écrit deux fois : le dernier compte
                        let first = r.label();
                        need(r.load(has.plus(k), 1), first);
                        w.release(f.type, w.loadFrom(at, f.type));
                        r.place(first);
                    }
                    w.clear(at, w.sizeOf(f.type));
                    r.storeNumber(has.plus(k), 1, 1);
                    read(f.type, at);
                    r.jump(next);
                });
            }
            run("jsonSkip", []);
            r.place(next);
        });
        r.branchNumber(Test.NotEqual, current(HAS_FAILED), 0, fail);
        for (let k, f in seen) {
            if (!needsJson(f)) { continue; }
            onlyIf(r.load(has.plus(k), 1), 0, () => {
                run("jsonMissing", [here, w.literal(jsonName(f.decl))]);
                r.jump(fail);
            });
        }
        // Les valeurs de départ, une fois que l'on sait qu'il ne manque rien.
        for (let f in fields) {
            let k = seen.indexOf(f);
            let isEmpty = k != null && isJson(f.type);
            if (f.decl.value == null && !isEmpty) { continue; }
            let given = r.label();
            if (k != null) { r.branchNumber(Test.NotEqual, r.load(has.plus(k), 1), 0, given); }
            if (f.decl.value != null) { readDefault(f, placeOf(f), fail); }
            else { r.store(placeOf(f), w.block(w.gen.caseBlock(f.type, f.type.symbol!.cases[0]))); }
            r.place(given);
        }
    }

    private method readDefault(f: FieldSymbol, at: Spot, fail: int) {
        let r = w.r;
        let got = w.finishCall(f.type, Risk { }, [], (to, all) => r.call(to, w.gen.defaultOf(f), all));
        if (got.key != 0) { w.disown(got.key); }
        if (w.gen.hasThrow && f.risk.isReal) {
            onlyIf(r.setIf(Test.Equal, r.load(w.gen.thrown()), number(0)), 0, () => {
                run("jsonStop", []);
                r.jump(fail);
            });
        }
        if (f.isWeak()) {       // l'objet par défaut n'a pas d'autre propriétaire
            w.run("weakRetain", [got.r]);
            w.releaseAddress(got.r);
        }
        w.storeTo(at, got, f.type);
    }

    // {"Zoé": 12, "Luc": 9}
    private method readEntries(type: Type, key: Type, value: Type, out: int, end: int) {
        let r = w.r;
        expect(BRACE, "un objet { }", end);
        let map = w.newMap(type);
        r.store(Spot { base: out }, map);
        let here = enter(end);
        let label = if (isText(key)) NONE else r.address(w.slot(32));
        let place = w.slot(8);
        during("jsonNextField", here, () => {
            let k = readKey(key, place, end);
            let i = r.register();
            r.call(i, w.gen.mapPlace(key), [map, k]);
            if (isText(key)) {
                w.releaseAddress(k);
                w.run("nameStep", [here, r.load(w.keyAt(type, map, i))]);
            } else { run("jsonLabel", [here, label]); }
            let at = Spot { base: r.address(w.valueAt(type, map, i)) };
            w.release(value, w.loadFrom(at, value));        // la même clé, écrite deux fois : la dernière compte
            w.clear(at, w.sizeOf(value));
            read(value, at);
        });
    }

    private method(int) readKey(key: Type, place: Spot, fail: int) {
        let r = w.r;
        match (key.shape) {
            String => return ask("jsonKeyText", []);
            Int, Char => {
                need(ask(if (isInt(key)) "jsonKeyInt" else "jsonKeyChar", [r.address(place)]), fail);
                return r.load(place);
            }
            else => {
                let s = key.symbol;
                let names = if (s == null) ["false", "true"] else s.cases.map(c => c.name.text);
                let i = ask("jsonKeyChoice", [namesOf(names), number(names.length), w.literal(if (s == null) "true ou false" else choicesOf(key))]);
                r.branchNumber(Test.Less, i, 0, fail);
                return i;
            }
        }
    }

    // "Nord", ou {"Rond": {"rayon": 2}} pour un cas qui transporte des données.
    private method readCase(type: Type, out: int, end: int) {
        let r = w.r;
        let cases = type.symbol!.cases;
        let names = namesOf(cases.map(c => c.name.text));
        let expected = w.literal(choicesOf(type));
        let choose = () => ask("jsonChoice", [names, number(cases.length), expected]);
        if (!hasRefs(type)) {
            let i = choose();
            r.branchNumber(Test.Less, i, 0, end);
            r.store(Spot { base: out }, i, w.sizeOf(type));
            return;
        }
        let isObject = r.label();
        r.branchNumber(Test.NotEqual, ask("nextSign", []), 34, isObject);
        let start = current(NOW_AT);
        let i = choose();
        for (let c in cases) {
            if (c.fields.length > 0) { continue; }
            onlyIf(i, c.index, () => {
                r.store(Spot { base: out }, w.block(w.gen.caseBlock(type, c)));
                r.jump(end);
            });
        }
        run("jsonRefuse", [start, expected]);
        r.jump(end);

        r.place(isObject);
        need(ask("jsonExpect", [number(BRACE), expected]), end);
        let from = r.copyOf(current(NOW_AT));
        let here = enter(end);
        let some = r.label();
        r.branchNumber(Test.NotEqual, ask("jsonNextField", [here]), 0, some);
        run("jsonRefuse", [from, expected]);
        r.jump(end);
        r.place(some);
        let which = ask("jsonField", [here, names, number(cases.length)]);
        let done = r.label();
        for (let c in cases) {
            if (c.fields.length == 0) { continue; }
            onlyIf(which, c.index, () => {
                let slots = w.markSlots();
                let object = newCase(type, c, out);
                readFields(c.fields, f => Spot { base: object, offset: w.sizes().ofCase(c).offsets[f.index] }, done);
                w.freeSlots(slots);
                r.jump(done);
            });
        }
        run("jsonWrongCase", [here, expected]);
        r.jump(end);
        r.place(done);
        need(ask("jsonNextField", [here]), end);
        run("jsonWrong", [current(NOW_AT), w.literal("un seul cas est attendu ici")]);
    }

    private method(int) newCase(type: Type, c: CaseSymbol, out: int) {
        let r = w.r;
        let size = roundUp(w.sizes().ofCase(c).size, 8);
        let object = w.allocate(size, w.typeBlock(type));
        r.storeNumber(Spot { base: object, offset: CASE_TAG }, c.index, 8);
        w.clear(Spot { base: object, offset: CASE_DATA }, size - CASE_DATA);
        r.store(Spot { base: out }, object);
        return object;
    }

    // N'importe quelle valeur, dans un Json : ses cas sont ceux que donne jsonKind, dans le même ordre.
    private method readAny(type: Type, out: int, end: int) {
        let r = w.r;
        let kind = ask("jsonKind", []);
        for (let c in type.symbol!.cases) {
            onlyIf(kind, c.index, () => {
                if (c.fields.length == 0) { r.store(Spot { base: out }, w.block(w.gen.caseBlock(type, c))); }
                else { read(c.fields[0].type, Spot { base: newCase(type, c, out), offset: w.sizes().ofCase(c).offsets[0] }); }
                r.jump(end);
            });
        }
    }

    // --- Écriture ---

    // Ajoute cette valeur au texte.
    private method write(type: Type, got: Got, isKept: bool) {
        let r = w.r;
        match (type.shape) {
            Int => w.run("addInt", [got.r]);
            Bool => w.run("addBool", [got.r]);
            Double => run("addJsonDouble", [got.r, number(if (isKept) 1 else 0)]);
            Float => run("addJsonFloat", [got.r, number(if (isKept) 1 else 0)]);
            String => w.run("addJson", [got.r]);
            Char => w.run("addJsonChar", [got.r]);
            Nullable(base) => {
                let absent = r.label();
                let end = r.label();
                need(w.presence(type, got), absent);
                write(base, w.content(type, got), isKept);
                r.jump(end);
                r.place(absent);
                addNull();
                r.place(end);
            }
            else => {
                if (type.shape is Enum && !hasRefs(type)) {
                    let names = namesOf(type.symbol!.cases.map(c => c.name.text));
                    w.run("addJson", [r.load(Spot { base: names, index: got.r, scale: 8 })]);
                } else { r.call(NONE, w.gen.jsonWriter(type), [state, w.given(got, type)]); }
            }
        }
    }

    private method addNull() { w.run("addText", [w.literal("null")]); }

    method writeWriter(type: Type) {
        let r = w.r;
        state = param();
        let v = param();
        let end = r.label();
        match (type.shape) {
            Struct => {
                let s = type.symbol!;
                if (isJsonDate(type)) { w.run("addJsonDate", [v]); }
                else { writeFields(s.fields, f => Spot { base: v, offset: w.sizes().offset(s, f) }, end); }
            }
            Class, Interface => writeObject(type.symbol!, v, end);
            Enum => writeCase(type, v, end);
            List(element) => writeElements(element, r.load(Spot { base: v, offset: LIST_LENGTH }), r.load(Spot { base: v, offset: LIST_DATA }), end);
            Fixed(element, count) => writeElements(element, number(count), v, end);
            Map(value, key) => writeEntries(type, key, value, v, end);
            else => {}
        }
        r.place(end);
        r.leave(NONE);
    }

    private method(int) begin(sign: int, end: int) {
        let here = w.r.address(w.slot(STEP_ROOM));
        need(ask("jsonBegin", [here, number(sign)]), end);
        return here;
    }
    private method finish(here: int, sign: int) { run("jsonEnd", [here, number(sign + 2)]); }     // } suit | qui suit {, et ] suit \ qui suit [

    private method writeFields(fields: FieldSymbol[], placeOf: (FieldSymbol) => Spot, end: int) {
        let here = begin(BRACE, end);
        for (let f in fields) {
            if (!isInJson(f)) { continue; }
            run("jsonMember", [here, w.literal(jsonName(f.decl))]);
            write(f.type, w.loadFrom(placeOf(f), f.type), false);
        }
        finish(here, BRACE);
    }

    // Un objet s'écrit avec les champs de sa classe, même s'il est vu à travers une classe parente ou une interface.
    private method writeObject(s: TypeSymbol, v: int, end: int) {
        let r = w.r;
        let fieldsOf = (c: TypeSymbol) => writeFields(c.fields, f => Spot { base: v, offset: w.sizes().offset(c, f) }, end);
        if (s.isClass() && !s.isInFamily()) { fieldsOf(s); return; }
        let which = r.load(Spot { base: r.load(Spot { base: v, offset: 8 }), offset: TYPE_NUMBER });
        for (let c in w.gen.classesOf(s)) {
            // Seule une classe générique, demandée tardivement, peut encore contenir une fonction : le compilateur a vérifié les autres.
            if (whyNotJson(c.type, false, [], []) != null) { continue; }
            onlyIf(which, w.gen.numberOf(c), () => {
                let slots = w.markSlots();
                fieldsOf(c);
                w.freeSlots(slots);
                r.jump(end);
            });
        }
    }

    private method writeCase(type: Type, v: int, end: int) {
        let r = w.r;
        let tag = r.load(Spot { base: v, offset: CASE_TAG });
        for (let c in type.symbol!.cases) {
            onlyIf(tag, c.index, () => {
                let slots = w.markSlots();
                let place = (f: FieldSymbol) => Spot { base: v, offset: w.sizes().ofCase(c).offsets[f.index] };
                if (isJson(type)) {
                    if (c.fields.length == 0) { addNull(); }
                    else { write(c.fields[0].type, w.loadFrom(place(c.fields[0]), c.fields[0].type), true); }
                } else if (c.fields.length == 0) { w.run("addJson", [w.literal(c.name.text)]); }
                else {
                    let outer = begin(BRACE, end);
                    run("jsonMember", [outer, w.literal(c.name.text)]);
                    writeFields(c.fields, place, end);
                    finish(outer, BRACE);
                }
                w.freeSlots(slots);
                r.jump(end);
            });
        }
    }

    // Une boucle de 0 jusqu'à `count`, non compris, qu'une erreur arrête.
    private method eachUntil(count: int, body: (int) => void) {
        let r = w.r;
        let stop = r.label();
        w.eachUpTo(count, i => {
            r.branchNumber(Test.NotEqual, current(HAS_FAILED), 0, stop);
            body(i);
        });
        r.place(stop);
    }

    private method writeElements(element: Type, count: int, first: int, end: int) {
        let here = begin(BRACKET, end);
        eachUntil(count, i => {
            run("jsonItem", [here]);
            write(element, w.loadFrom(w.elementAt(first, i, w.sizeOf(element)), element), false);
        });
        finish(here, BRACKET);
    }

    private method writeEntries(type: Type, key: Type, value: Type, map: int, end: int) {
        let r = w.r;
        let here = begin(BRACE, end);
        eachUntil(r.load(Spot { base: map, offset: MAP_USED }), i => {
            let next = r.label();
            need(r.load(Spot { base: r.load(Spot { base: map, offset: MAP_HASHES }), index: i, scale: 4 }, 4), next);       // supprimée
            let k = w.loadFrom(w.keyAt(type, map, i), key);
            var name = k.r;
            if (!isText(key)) {
                let start = r.copyOf(r.load(w.gen.textTop()));
                Builtins { w: w }.addPart(key, k);
                name = w.engine("endText", [start]);
            }
            run("jsonMember", [here, name]);
            write(value, w.loadFrom(w.valueAt(type, map, i), value), false);
            if (!isText(key)) { w.releaseAddress(name); }
            r.place(next);
        });
        finish(here, BRACE);
    }
}

let MAX_CHOICES = 8;    // cas d'un enum cités dans un message

// Les cas de cet enum, tels qu'ils s'écrivent en JSON : "Vide" ou {"Rond": { }}.
method(string) choicesOf(type: Type) {
    let cases = type.symbol!.cases;
    let all = cases.slice(0, min(cases.length, MAX_CHOICES))
        .map(c => if (c.fields.length > 0) "{\"${c.name.text}\": { }}" else "\"${c.name.text}\"");
    if (cases.length > MAX_CHOICES) { return "${all.join(", ")}..."; }
    let last = all.pop();
    return if (all.length > 0) "${all.join(", ")} ou ${last}" else last;
}
