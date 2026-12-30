// Montre à celui qui suit un programme ce que contient sa mémoire, écrit comme dans le code, et calcule les expressions qu'il demande.
import ast;
import display;
import lexer;
import m_debug;
import m_layout;
import parser;
import source;
import token;
import tracer;
import type;

// Une valeur du programme, là où elle est.
struct Place { type: Type; at: int; }

// Une partie d'une valeur : un champ, un élément.
struct Part { name: string; place: Place; }

// Ce que donne une expression : une valeur du programme, ou un résultat qui n'est nulle part dans sa mémoire.
enum Found {
    Stored(place: Place), Whole(value: int), Real(value: double), Truth(value: bool), Letter(value: char), Words(value: string),
    Choice(name: string),           // Direction.Nord
    Nothing,
}

exception Unknown { reason: string; }

let LONGEST = 100000;               // d'un texte ou d'un tableau, au-delà de quoi quelque chose ne va pas

class ValueReader {
    let map: DebugMap;
    let tracer: Tracer;

    // --- Lire ---

    private method(int) small(at: int, size: int) {
        let bytes = tracer.read(at, size);
        return if (bytes.length == size) bytes.littleIntAt(0, size) else 0;
    }

    // L'adresse de l'objet que désigne cette valeur ; 0 si elle est null.
    private method(int) objectOf(place: Place) { return tracer.number(place.at); }

    method(bool) isNull(place: Place) {
        if (!isNullable(place.type)) { return false; }
        return if (isOptional(place.type)) small(place.at + map.layouts.presence(place.type), 1) == 0 else objectOf(place) == 0;
    }

    // Sans son « ? », pour une valeur qui n'est pas null.
    private method(Place) solid(place: Place) { return Place { type: underlying(place.type), at: place.at }; }

    // La vraie classe d'un objet vu à travers sa classe parente ou une interface.
    private method(TypeSymbol) classOf(place: Place) {
        let number = tracer.number(tracer.number(objectOf(place) + 8) + TYPE_NUMBER);
        return if (number >= 1 && number <= map.classes.length) map.classes[number - 1] else place.type.symbol!;
    }

    private method(CaseSymbol?) caseOf(place: Place) {
        let index = if (hasRefs(place.type)) tracer.number(objectOf(place) + CASE_TAG) else small(place.at, 4);
        let cases = place.type.symbol!.cases;
        return if (index >= 0 && index < cases.length) cases[index] else null;
    }

    // Ce que contient une erreur attrapée par catch (e), ou lancée ; null si on ne la connaît pas.
    method(Place?) thrown(error: int) {
        let type = map.errors[tracer.number(error + 8)] ?? return null;
        return Place { type: type, at: error + ERROR_VALUE };
    }

    method(int) lengthOf(place: Place) {
        if (isNull(place)) { return 0; }
        let type = underlying(place.type);
        return match (type.shape) {
            String => small(objectOf(place) + TEXT_LENGTH, 4);
            List => tracer.number(objectOf(place) + LIST_LENGTH);
            Map => tracer.number(objectOf(place) + MAP_LENGTH);
            Fixed(_, count) => count;
            else => 0;
        };
    }

    // Ce texte, au plus ses `most` premiers octets.
    private method(string) textOf(object: int, most: int) {
        let bytes = tracer.read(object + TEXT_DATA, min(small(object + TEXT_LENGTH, 4), most));
        for (let k in 0..3) {           // la coupure est peut-être au milieu d'un caractère
            if (let text = bytes.toText()) { return text; }
            if (bytes.length > 0) { bytes.pop(); }
        }
        return "?";
    }

    // Le texte dont voici l'adresse.
    method(string) words(object: int) { return textOf(object, LONGEST); }

    // --- Montrer ---

    // Cette valeur, comme on l'écrirait dans le programme. `room` : à peu près combien de caractères elle peut prendre.
    method(string) show(place: Place, room: int) { return show(place, room, 0); }

    private method(string) show(place: Place, room: int, depth: int) {
        if (!tracer.isReadable(place.at)) { return "?"; }
        if (isNull(place)) { return "null"; }
        let p = solid(place);
        let type = p.type;
        match (type.shape) {
            Int => return "${small(p.at, 8)}";
            Bool => return if (small(p.at, 1) != 0) "true" else "false";
            Char => return if (let c = letterAt(p.at)) showLetter(c) else "?";
            Float, Double => return showReal(p);
            String => {
                let object = objectOf(p);
                let text = quoted(textOf(object, room));
                return if (small(object + TEXT_LENGTH, 4) > room) text.substring(0, text.length - 1) + "…\"" else text;
            }
            Enum => {
                let which = caseOf(p) ?? return "?";
                return if (which.fields.length == 0) which.name.text else group(which.name.text + "(", parts(p, 0, LONGEST), ")", room, depth, false);
            }
            List, Fixed => return group("[", parts(p, 0, room / 2), "]", room, depth, false, lengthOf(p));
            Map => return group("[", parts(p, 0, room / 2), "]", room, depth, true, lengthOf(p));
            Struct => return showFields(typeName(type), p, room, depth);
            Class, Interface => return showFields(classOf(p).label, p, room, depth);
            AnyException => {
                let error = thrown(objectOf(p)) ?? return "?";
                return show(error, room, depth);
            }
            Function => return "une fonction";
            Foreign => return "${typeName(type)} à l'adresse 0x${objectOf(p).toHex()}";
            else => return "?";
        }
    }

    private method(string) showFields(name: string, place: Place, room: int, depth: int) {
        let all = parts(place, 0, LONGEST);
        return if (all.length == 0) name + " { }" else group(name + " { ", all, " }", room, depth, true);
    }

    private method(string) group(start: string, all: Part[], end: string, room: int, depth: int, isNamed: bool) {
        return group(start, all, end, room, depth, isNamed, all.length);
    }
    private method(string) group(start: string, all: Part[], end: string, room: int, depth: int, isNamed: bool, count: int) {
        if (count > 0 && depth >= 3) { return "${start}…${end}"; }
        var text = start;
        for (let i, part in all) {
            if (i > 0) { text += ", "; }
            if (text.length > room) { return "${text}…${end}"; }
            if (isNamed) { text += part.name + ": "; }
            text += show(part.place, max(room / 2, 20), depth + 1);
        }
        return text + (if (count > all.length) ", …" else "") + end;
    }

    private method(string) showLetter(c: char) {
        if (c == '\'') { return "'\\''"; }
        let text = quoted("${c}");
        return if (c == '"') "'\"'" else "'${text.substring(1, text.length - 1)}'";
    }
    // null si la variable n'a pas encore reçu sa valeur : il reste là n'importe quel nombre.
    private method(char?) letterAt(at: int) {
        let code = small(at, 4);
        return if (code > 0x10FFFF || code >= 0xD800 && code <= 0xDFFF) null else char(code);
    }
    private method(double) real(place: Place) {
        let size = map.layouts.size(place.type);
        let bytes = tracer.read(place.at, size);
        return if (bytes.length == size) bytes.littleDoubleAt(0, size) else 0.0;
    }
    private method(string) showReal(place: Place) {
        let x = real(place);
        return if (place.type.shape is Float) "${float(x)}" else "${x}";
    }

    // --- Entrer dans une valeur ---

    method(int) countOf(place: Place) {
        if (!tracer.isReadable(place.at) || isNull(place)) { return 0; }
        return match (underlying(place.type).shape) {
            List, Map, Fixed => lengthOf(place);
            Struct, Class, Interface, Enum, AnyException => parts(place, 0, LONGEST).length;
            else => 0;
        };
    }
    method(bool) isRowOf(place: Place) { return match (underlying(place.type).shape) { List, Fixed => true; else => false; }; }

    // Ses champs, ou ses éléments à partir de celui-ci.
    method(Part[]) parts(place: Place, first: int, count: int) {
        if (isNull(place)) { return []; }
        let p = solid(place);
        let type = p.type;
        let layouts = map.layouts;
        match (type.shape) {
            Struct => return fieldsOf(type.symbol!, p.at);
            Class, Interface => return if (tracer.isReadable(objectOf(p))) fieldsOf(classOf(p), objectOf(p)) else [];
            Enum => {
                let which = caseOf(p) ?? return [];
                if (which.fields.length == 0) { return []; }
                let offsets = layouts.ofCase(which).offsets;
                let object = objectOf(p);
                return which.fields.map(f => Part { name: f.decl.name.text, place: Place { type: f.type, at: object + offsets[f.index] } });
            }
            List(element) => return itemsOf(element, tracer.number(objectOf(p) + LIST_DATA), lengthOf(p), first, count);
            Fixed(element, size) => return itemsOf(element, p.at, size, first, count);
            Map(value, key) => return entriesOf(value, key, objectOf(p), first, count);
            AnyException => {
                let error = thrown(objectOf(p)) ?? return [];
                return parts(error, first, count);
            }
            else => return [];
        }
    }

    private method(Part[]) fieldsOf(s: TypeSymbol, at: int) {
        return s.fields.map(f => Part { name: f.decl.name.text, place: Place { type: f.type, at: at + map.layouts.offset(s, f) } });
    }

    private method(Part[]) itemsOf(element: Type, at: int, length: int, first: int, count: int) {
        let size = map.layouts.size(element);
        let all: Part[] = [];
        for (let i in first..<min(first + count, min(length, LONGEST))) {
            all.push(Part { name: "${i}", place: Place { type: element, at: at + i * size } });
        }
        return all;
    }

    // Les entrées d'un dictionnaire : celles que l'on a supprimées gardent leur place jusqu'au prochain rangement.
    private var depthOfKeys: int = 0;
    private method(Part[]) entriesOf(value: Type, key: Type, object: int, first: int, count: int) {
        let all: Part[] = [];
        let keys = tracer.number(object + MAP_KEYS); let values = tracer.number(object + MAP_VALUES);
        let hashes = tracer.read(tracer.number(object + MAP_HASHES), 4 * min(tracer.number(object + MAP_USED), LONGEST));
        let size = tracer.number(object + MAP_STEP);
        var rank = 0;
        for (let i in 0..<hashes.length / 4) {
            if (hashes.littleIntAt(4 * i, 4) == 0) { continue; }
            if (rank >= first + count) { break; }
            if (rank >= first) {
                depthOfKeys++;                      // une clé peut être un objet qui contient ce dictionnaire
                let name = if (depthOfKeys > 2) "…" else show(Place { type: key, at: keys + i * size }, 60, depthOfKeys);
                depthOfKeys--;
                all.push(Part { name: name, place: Place { type: value, at: values + i * size } });
            }
            rank++;
        }
        return all;
    }

    // --- Calculer ---

    // La valeur de cette expression. `known` : ce que l'on peut nommer là où le programme est arrêté.
    method(Found) evaluate(text: string, known: Part[]) {
        let source = Source { path: "", text: text };
        let parser = Parser { source: source, tokens: Lexer(source).run() };
        let e = parser.parseExpr();
        if (source.report.errors > 0 || !parser.at(Kind.End)) { throw Unknown { reason: "expression mal écrite" }; }
        return value(e, known);
    }

    method(string) showFound(f: Found, room: int) {
        return match (f) {
            Stored(place) => show(place, room);
            Whole(n) => "${n}";
            Real(x) => "${x}";
            Truth(b) => "${b}";
            Letter(c) => showLetter(c);
            Words(text) => quoted(text);
            Choice(name) => name;
            Nothing => "null";
        };
    }

    private method(Place?) placeOf(f: Found) { return if (f is Stored(place)) place else null; }

    private method(Found) value(e: Expr, known: Part[]) {
        match (e.kind) {
            Integer(n) => return Found.Whole(n);
            Decimal(x) => return Found.Real(x);
            Boolean(b) => return Found.Truth(b);
            Character(code) => return Found.Letter(char(code));
            Text(text) => return Found.Words(text);
            Null => return Found.Nothing;
            This => return named("this", known);
            Variable(name) => return named(name, known);
            Field(base, name) => return field(base, name.text, known);
            Access(base, name, args) => {
                if (args != null) { throw noCall(name.text); }
                let object = value(base, known);
                return if (simple(object) is Nothing) Found.Nothing else inside(object, name.text);
            }
            Index(base, index) => return item(value(base, known), simple(value(index, known)));
            Unwrap(inner) => {
                let found = value(inner, known);
                if (simple(found) is Nothing) { throw Unknown { reason: "cette valeur est null" }; }
                return found;
            }
            Unary(op, operand) => return opposite(op, simple(value(operand, known)));
            Binary(op, left, right) => return combine(op, left, right, known);
            If(condition, first, second) => return if (isTrue(value(condition, known))) value(first, known) else value(second, known);
            Call(_, name, _) => throw noCall(name.text);
            else => throw Unknown { reason: "ici, seuls se calculent les variables, les champs, les éléments et les opérations" };
        }
    }

    private method(Unknown) noCall(name: string) { return Unknown { reason: "« ${name} » n'est pas appelée : le programme est arrêté" }; }

    private method(Found) named(name: string, known: Part[]) {
        if (let part = known.find(p => p.name == name)) { return Found.Stored(part.place); }
        if (let self = known.find(p => p.name == "this")) {
            if (let part = parts(self.place, 0, LONGEST).find(p => p.name == name)) { return Found.Stored(part.place); }
        }
        let own = map.statics.indexOf(map.statics.find(c => c.name() == name) ?? throw Unknown { reason: "« ${name} » n'existe pas ici" })!;
        return Found.Stored(Place { type: map.statics[own].type, at: map.places[own] });
    }

    private method(Found) field(base: Expr, name: string, known: Part[]) {
        // Direction.Nord, ou Compte.total ; une variable qui porterait ce nom passe avant.
        if (base.kind is Variable(owner) && !known.any(p => p.name == owner)) {
            for (let i, c in map.statics) { if (c.label() == "${owner}.${name}") { return Found.Stored(Place { type: c.type, at: map.places[i] }); } }
            if (map.symbols.any(s => s.name() == owner && s.findCase(name) != null)) { return Found.Choice(name); }
        }
        return inside(value(base, known), name);
    }

    private method(Found) inside(object: Found, name: string) {
        if (object is Words(text) && name == "length") { return Found.Whole(text.length); }
        let place = placeOf(object) ?? throw Unknown { reason: "cette valeur n'a pas de champ « ${name} »" };
        if (isNull(place)) { throw Unknown { reason: "cette valeur est null : elle n'a pas de champ « ${name} »" }; }
        let type = underlying(place.type);
        if (name == "length") {
            if (isText(type)) {
                let chars = small(objectOf(place) + TEXT_CHARS, 4);
                return Found.Whole(if (chars != 0) chars else words(objectOf(place)).length);       // le programme ne les a peut-être pas comptés
            }
            if (isGrowing(type) || isRow(type)) { return Found.Whole(lengthOf(place)); }
        }
        let part = (if (isGrowing(type) || isRow(type)) null else parts(place, 0, LONGEST).find(p => p.name == name))
            ?? throw Unknown { reason: "« ${typeName(type)} » n'a pas de champ « ${name} »" };
        return Found.Stored(part.place);
    }

    private method(Found) item(base: Found, index: Found) {
        let place = placeOf(base) ?? throw Unknown { reason: "cette valeur n'a pas d'éléments" };
        if (isNull(place)) { throw Unknown { reason: "cette valeur est null" }; }
        let type = underlying(place.type);
        if (isMap(type)) {
            let wanted = showFound(index, LONGEST);
            let part = parts(place, 0, LONGEST).find(p => p.name == wanted) ?? return Found.Nothing;
            return Found.Stored(part.place);
        }
        let i = (if (index is Whole(n)) n else null) ?? throw Unknown { reason: "la place d'un élément est un nombre entier" };
        if (isText(type)) {
            let text = textOf(objectOf(place), LONGEST);
            if (i < 0 || i >= text.length) { throw outside(i, text.length); }
            return Found.Letter(text[i]);
        }
        if (!isRow(type)) { throw Unknown { reason: "« ${typeName(type)} » n'a pas d'éléments" }; }
        if (i < 0 || i >= lengthOf(place)) { throw outside(i, lengthOf(place)); }
        return Found.Stored(parts(place, i, 1)[0].place);
    }
    private method(Unknown) outside(i: int, length: int) { return Unknown { reason: "indice ${i} hors limites (longueur ${length})" }; }

    // Un nombre, un texte... que l'on peut comparer ou calculer ; une valeur plus compliquée reste où elle est.
    method(Found) simple(f: Found) {
        let place = placeOf(f) ?? return f;
        if (!tracer.isReadable(place.at)) { throw Unknown { reason: "cette valeur n'est pas encore là" }; }
        if (isNull(place)) { return Found.Nothing; }
        let p = solid(place);
        return match (p.type.shape) {
            Int => Found.Whole(small(p.at, 8));
            Bool => Found.Truth(small(p.at, 1) != 0);
            Char => Found.Letter(letterAt(p.at) ?? throw Unknown { reason: "cette valeur n'est pas encore là" });
            Float, Double => Found.Real(real(p));
            String => Found.Words(textOf(objectOf(p), LONGEST));
            Enum => {
                let which = caseOf(p) ?? return f;
                give if (which.fields.length == 0) Found.Choice(which.name.text) else f;
            }
            else => f;
        };
    }

    method(bool) isTrue(f: Found) {
        return (if (simple(f) is Truth(b)) b else null) ?? throw Unknown { reason: "cette condition n'est ni vraie ni fausse" };
    }

    private method(Found) opposite(op: Op, f: Found) {
        return match (f) {
            Truth(b) => { if (op == Op.Not) { give Found.Truth(!b); } throw noWay(); }
            Whole(n) => match (op) { Negate => Found.Whole(-n); BitNot => Found.Whole(~n); else => { throw noWay(); } };
            Real(x) => { if (op == Op.Negate) { give Found.Real(-x); } throw noWay(); }
            else => { throw noWay(); }
        };
    }
    private method(Unknown) noWay() { return Unknown { reason: "cette opération n'a pas de sens entre ces valeurs" }; }

    private method(Found) combine(op: Op, left: Expr, right: Expr, known: Part[]) {
        let first = value(left, known);
        match (op) {
            And => return Found.Truth(isTrue(first) && isTrue(value(right, known)));
            Or => return Found.Truth(isTrue(first) || isTrue(value(right, known)));
            Otherwise => return if (simple(first) is Nothing) value(right, known) else first;
            else => {}
        }
        let a = simple(first); let b = simple(value(right, known));
        if (op == Op.Equal) { return Found.Truth(areEqual(a, b)); }
        if (op == Op.NotEqual) { return Found.Truth(!areEqual(a, b)); }
        if (a is Whole(x) && b is Whole(y)) { return wholes(op, x, y); }
        if (a is Letter(x) && b is Letter(y)) { return wholes(op, int(x), int(y)); }
        if (op == Op.Add && (a is Words || b is Words)) { return Found.Words(plain(a) + plain(b)); }
        let x = realOf(a); let y = realOf(b);
        return match (op) {
            Add => Found.Real(x + y);
            Subtract => Found.Real(x - y);
            Multiply => Found.Real(x * y);
            Divide => Found.Real(x / y);
            Modulo => Found.Real(x % y);
            else => ordered(op, if (x < y) -1 else if (x == y) 0 else 1);
        };
    }

    private method(string) plain(f: Found) { return match (f) { Words(text) => text; Letter(c) => "${c}"; else => { throw noWay(); } }; }
    private method(double) realOf(f: Found) { return match (f) { Whole(n) => double(n); Real(x) => x; else => { throw noWay(); } }; }

    private method(Found) wholes(op: Op, a: int, b: int) {
        if ((op is Divide or Modulo) && b == 0) { throw Unknown { reason: "division par zéro" }; }
        if (match (op) { ShiftLeft, ShiftRight, ShiftRightZero => b < 0; else => false; }) { throw noWay(); }
        return match (op) {
            Add => Found.Whole(a + b);
            Subtract => Found.Whole(a - b);
            Multiply => Found.Whole(a * b);
            Divide => Found.Whole(a / b);
            Modulo => Found.Whole(a % b);
            BitAnd => Found.Whole(a & b);
            BitOr => Found.Whole(a | b);
            BitXor => Found.Whole(a ^ b);
            ShiftLeft => Found.Whole(a << b);
            ShiftRight => Found.Whole(a >> b);
            ShiftRightZero => Found.Whole(a >>> b);
            else => ordered(op, if (a < b) -1 else if (a == b) 0 else 1);
        };
    }

    private method(Found) ordered(op: Op, order: int) {
        return match (op) {
            Less => Found.Truth(order < 0);
            LessEqual => Found.Truth(order <= 0);
            Greater => Found.Truth(order > 0);
            GreaterEqual => Found.Truth(order >= 0);
            else => { throw noWay(); }
        };
    }

    private method(bool) areEqual(a: Found, b: Found) {
        match (a) {
            Whole(x) => { if (b is Real(y)) { return double(x) == y; } }
            Real(x) => return x == realOf(b);
            Stored(p) => {                      // un objet est égal à lui-même ; le reste se compare par ce qu'il contient
                if (b is Stored(q) && isObject(underlying(p.type)) && isObject(underlying(q.type))) { return objectOf(p) == objectOf(q); }
            }
            else => {}
        }
        return showFound(a, LONGEST) == showFound(b, LONGEST);
    }
}
