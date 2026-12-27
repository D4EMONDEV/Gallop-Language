// Recopie une valeur pour une autre tâche.
//
// Le moteur recopie d'abord l'objet tel quel : voir runtime/engine/copies.gp. Ce qu'il contient mène alors encore aux originaux, et la fonction
// écrite ici pour son type le remplace par des copies. Les règles sont celles de c_copy.gp.
import m_ir;
import m_layout;
import m_types;
import m_writer;
import type;
import typed;

// Cette valeur, qu'il faut recopier, est-elle l'adresse d'un seul objet, ou null ? Les autres en contiennent plusieurs, ou une adresse du C.
method(bool) isOneObject(type: Type) {
    return match (type.shape) { Struct, Fixed, Foreign => false; Nullable(base) => !isOptional(type) && isOneObject(base); else => true; };
}

class CopyCode {
    let w: Writer;

    private method(int) object() {
        let p = w.r.register();
        w.r.params.push(p);
        return p;
    }

    // Remplace ce qui est rangé ici.
    private method replace(type: Type, at: Spot, isWeak: bool) {
        let r = w.r;
        if (isWeak) { w.run("copyWeak", [r.address(at)]); return; }
        if (!needsCopy(type)) { return; }
        match (type.shape) {
            Struct, Fixed => r.call(NONE, w.gen.innerCopy(type), [r.address(at)]);
            Foreign => {        // le canal d'un Channel, par exemple, sert à toutes les tâches ; ce qui vient d'une bibliothèque, à une seule
                let symbol = type.symbol!;
                r.store(at, w.engine(if (symbol.module.isLibrary) "hold" + symbol.name().substring(2) else "copyNothing", [r.load(at)]));
            }
            Nullable(base) => {
                if (!isOptional(type)) { replace(base, at, false); return; }
                let end = r.label();
                r.branchNumber(Test.Equal, r.load(at.plus(w.sizes().presence(type)), 1), 0, end);
                replace(base, at, false);
                r.place(end);
            }
            else => r.store(at, w.engine("copyObject", [r.load(at)]));
        }
    }

    // Recopie ici la valeur d'un champ « static ».
    method copyFrom(from: Spot, to: Spot, type: Type, isWeak: bool) {
        w.copyBytes(to, from, w.sizeOf(type));
        replace(type, to, isWeak);
    }

    // Une struct ou un tableau de taille fixe, dont on reçoit l'adresse.
    method writeInner(type: Type) {
        let at = Spot { base: object() };
        if (type.shape is Fixed(element, count)) {
            w.eachUpTo(w.r.number(count), i => replace(element, w.elementAt(at.base, i, w.sizeOf(element)), false));
        } else {
            for (let f in type.symbol!.fields) { replace(f.type, at.plus(w.sizes().offset(type.symbol!, f)), f.isWeak()); }
        }
        w.r.leave(NONE);
    }

    method writeClass(s: TypeSymbol) {
        let r = w.r;
        let o = object();
        // Une copie à laquelle il manque une adresse du C, et que son destructeur ne doit donc pas toucher.
        let canBeLost = s.line().any(c => c.cleanup != null) && s.fields.any(f => holdsAddress(f.type));
        if (canBeLost) { r.storeNumber(w.gen.isLost(), 0, 8); }
        for (let f in s.fields) { replace(f.type, Spot { base: o, offset: w.sizes().offset(s, f) }, f.isWeak()); }
        if (canBeLost) {
            let end = r.label();
            r.branchNumber(Test.Equal, r.load(w.gen.isLost()), 0, end);
            w.run("become", [o, w.block(w.gen.lostBlock(s))]);
            r.place(end);
        }
        r.leave(NONE);
    }

    method writeCases(s: TypeSymbol) {
        let r = w.r;
        let o = object();
        let tag = r.load(Spot { base: o, offset: CASE_TAG });
        for (let c in s.cases) {
            if (!c.fields.any(f => needsCopy(f.type))) { continue; }
            let next = r.label();
            r.branchNumber(Test.NotEqual, tag, c.index, next);
            for (let i, f in c.fields) { replace(f.type, Spot { base: o, offset: w.sizes().ofCase(c).offsets[i] }, false); }
            r.leave(NONE);
            r.place(next);
        }
        r.leave(NONE);
    }

    // Une seule valeur, à cette place : dans une boîte, ou dans l'objet qui transporte une erreur.
    method writeValue(type: Type, offset: int, isWeak: bool) {
        replace(type, Spot { base: object(), offset: offset }, isWeak);
        w.r.leave(NONE);
    }

    method writeLambda(l: Lambda, layout: Layout, selfType: Type?) {
        let r = w.r;
        let f = object();
        var i = 0;
        let next = () => { i++; return Spot { base: f, offset: layout.offsets[i - 1] }; };
        if (selfType != null) { replace(selfType, next(), false); }
        for (let c in l.captures) {
            let at = next();
            if (c.isShared) { r.store(at, w.engine("copyObject", [r.load(at)])); } else { replace(c.type, at, false); }
        }
        r.leave(NONE);
    }

    // Le contenu d'un tableau ou d'un dictionnaire est rangé à part.
    method writeList(type: Type) {
        let r = w.r;
        let list = object();
        let element = elementOf(type);
        w.run("detachList", [list]);
        if (needsCopy(element)) {
            let items = r.load(Spot { base: list, offset: LIST_DATA, about: About.Head });
            w.eachUpTo(r.load(Spot { base: list, offset: LIST_LENGTH, about: About.Head }), i => replace(element, w.elementAt(items, i, w.sizeOf(element)), false));
        }
        r.leave(NONE);
    }

    method writeMap(type: Type) {
        let r = w.r;
        let map = object();
        let key = keyOf(type);
        let element = elementOf(type);
        let isMoved = isKeyedByObject(key);         // les copies ont une autre adresse
        w.run("detachMap", [map]);
        if (needsCopy(key) || needsCopy(element)) {
            w.eachUpTo(r.load(Spot { base: map, offset: MAP_USED, about: About.Head }), i => {
                let next = r.label();
                r.branchNumber(Test.Equal, r.load(Spot { base: r.load(Spot { base: map, offset: MAP_HASHES, about: About.Head }), index: i, scale: 4 }, 4), 0, next);
                replace(key, w.keyAt(type, map, i), false);
                if (isMoved) { w.run("renewHash", [map, i, TypeWriter { w: w }.hashOf(key, w.loadFrom(w.keyAt(type, map, i), key))]); }
                replace(element, w.valueAt(type, map, i), false);
                r.place(next);
            });
            if (isMoved) { w.run("resizeMap", [map, r.load(Spot { base: map, offset: MAP_ROOM, about: About.Head })]); }      // refait sa table
        }
        r.leave(NONE);
    }
}

// Les adresses du C ne sont pas des références comptées, mais ne passent pas telles quelles d'une tâche à l'autre.
method(bool) needsCopy(type: Type) { return hasRefs(type) || holdsAddress(type) || holdsLink(type); }

// Ce que le langage fournit garde aussi des adresses, qui savent se recopier : voir runtime/engine/copies.gp.
private method(bool) holdsLink(type: Type) {
    return match (type.shape) {
        Foreign => true;
        Nullable(base) => holdsLink(base);
        else => false;      // jamais dans une struct
    };
}
