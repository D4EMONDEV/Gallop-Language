// Ce que retient un objet, pour dire à la fin d'un programme pourquoi certains n'ont pas disparu : voir runtime/engine/leaks.gp.
//
// Avec --leak-check seulement. La fonction écrite ici pour un type donne au moteur chaque objet que retient celui qu'elle reçoit, et par où : un
// champ s'écrit « .enfants », le contenu d'un tableau « [...] ». Une référence faible ne retient rien.
import m_ir;
import m_layout;
import m_writer;
import type;
import typed;

private let CANNOT = 0;
private let CAN_WEAKEN = 1;         // ce champ désigne directement un objet : il pourrait être « weak »
private let IS_FUNCTION = 2;

class HeldCode {
    let w: Writer;

    private method(int) object() {
        let p = w.r.register();
        w.r.params.push(p);
        return p;
    }
    private method end() { w.r.leave(NONE); }
    private method hold(o: int, through: string, how: int) { w.run("noteHeld", [o, w.literal(through), w.r.number(how)]); }

    // Ce qui est rangé ici.
    private method show(type: Type, at: Spot, through: string, how: int) {
        if (!hasRefs(type)) { return; }
        let r = w.r;
        match (type.shape) {
            Struct => {
                for (let f in type.symbol!.fields) {
                    if (!f.isWeak()) { show(f.type, at.plus(w.sizes().offset(type.symbol!, f)), "${through}.${f.decl.name.text}", if (type.symbol!.isException()) CANNOT else howOf(f.type)); }
                }
            }
            Fixed(element, count) => {
                let start = r.address(at);
                w.eachUpTo(r.number(count), i => show(element, w.elementAt(start, i, w.sizeOf(element)), through + "[...]", CANNOT));
            }
            Nullable(base) => {
                if (!isOptional(type)) { show(base, at, through, how); return; }
                let end = r.label();
                r.branchNumber(Test.Equal, r.load(at.plus(w.sizes().presence(type)), 1), 0, end);
                show(base, at, through, how);
                r.place(end);
            }
            else => hold(r.load(at), through, how);
        }
    }

    private method(int) howOf(type: Type) {
        return match (type.shape) { Class, Interface => CAN_WEAKEN; Nullable(base) => howOf(base); else => CANNOT; };
    }

    method writeClass(s: TypeSymbol) {
        let o = object();
        for (let f in s.fields) { if (!f.isWeak()) { show(f.type, Spot { base: o, offset: w.sizes().offset(s, f) }, "." + f.decl.name.text, howOf(f.type)); } }
        end();
    }

    method writeCases(s: TypeSymbol) {
        let r = w.r;
        let o = object();
        let tag = r.load(Spot { base: o, offset: CASE_TAG });
        for (let c in s.cases) {
            if (!c.fields.any(f => hasRefs(f.type))) { continue; }
            let next = r.label();
            r.branchNumber(Test.NotEqual, tag, c.index, next);
            for (let i, f in c.fields) { show(f.type, Spot { base: o, offset: w.sizes().ofCase(c).offsets[i] }, ".${c.name.text}.${f.decl.name.text}", CANNOT); }
            end();
            r.place(next);
        }
        end();
    }

    // Une seule valeur, à cette place : dans une boîte, ou dans l'objet qui transporte une erreur.
    method writeValue(type: Type, offset: int, isWeak: bool) {
        let o = object();
        if (!isWeak) { show(type, Spot { base: o, offset: offset }, "", CANNOT); }
        end();
    }

    method writeLambda(l: Lambda, layout: Layout, selfType: Type?) {
        let f = object();
        var i = 0;
        let next = () => { i++; return Spot { base: f, offset: layout.offsets[i - 1] }; };
        if (selfType != null) { show(selfType, next(), " qui garde « this »", IS_FUNCTION); }
        for (let c in l.captures) {
            let at = next();
            if (c.isShared) { hold(w.r.load(at), "", IS_FUNCTION); } else { show(c.type, at, " qui garde « ${c.name} »", IS_FUNCTION); }
        }
        end();
    }

    method writeList(type: Type) {
        let r = w.r;
        let list = object();
        let element = elementOf(type);
        if (hasRefs(element)) {
            let items = r.load(Spot { base: list, offset: LIST_DATA, about: About.Head });
            w.eachUpTo(r.load(Spot { base: list, offset: LIST_LENGTH, about: About.Head }), i => show(element, w.elementAt(items, i, w.sizeOf(element)), "[...]", CANNOT));
        }
        end();
    }

    method writeMap(type: Type) {
        let r = w.r;
        let map = object();
        let key = keyOf(type);
        let element = elementOf(type);
        if (hasRefs(key) || hasRefs(element)) {
            w.eachUpTo(r.load(Spot { base: map, offset: MAP_USED, about: About.Head }), i => {
                let next = r.label();
                r.branchNumber(Test.Equal, r.load(Spot { base: r.load(Spot { base: map, offset: MAP_HASHES, about: About.Head }), index: i, scale: 4 }, 4), 0, next);
                show(key, w.keyAt(type, map, i), "[clé]", CANNOT);
                show(element, w.valueAt(type, map, i), "[...]", CANNOT);
                r.place(next);
            });
        }
        end();
    }
}
