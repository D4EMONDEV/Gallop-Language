// Ce que gdb lit dans un exécutable fait avec --debug, au format DWARF : la ligne du programme que traduit chaque instruction, où vit chaque variable, et
// ce que contient chaque type. Rien de tout cela n'est chargé quand le programme se lance.
//
// Une variable garde alors la même place du début à la fin de sa méthode (Routine.pinned), et le générateur sème des repères (Step.Mark) dans les
// instructions : m_select.gp note où ils tombent dans le code.
import m_arm64;
import m_ir;
import m_layout;
import m_machine;
import m_x64;
import source;
import type;
import typed;

// Une variable du programme, telle que gdb doit la montrer.
struct Shown {
    name: string;
    type: Type;
    isParam: bool;
    isInside: bool;             // sa place contient l'adresse où elle est, à `offset` octets près
    offset: int;
}

// Ce qu'il faut savoir d'un programme pour le suivre pendant qu'il tourne : voir debugger.gp.
class DebugMap {
    let notes: FunctionNote[];
    let shown: Shown[];
    let guards: Type[][];
    let files: SourceFile[];
    let layouts: Layouts;
    let code: int[];
    let base: int;                  // l'adresse du premier octet de code
    let classes: TypeSymbol[];      // dans l'ordre de leurs numéros, voir TYPE_NUMBER
    let errors: Type[int];          // les exceptions, par l'adresse de leur description
    let symbols: TypeSymbol[];
    let statics: ConstantSymbol[];  // les champs « static » dont il se sert, et leur place
    let places: int[];
}

struct Section {
    name: string;
    kind: int = 1;              // 1 : des octets, 2 : des noms de fonctions, 3 : des textes
    bytes: int[];
    link: int = 0;
    info: int = 0;
    size: int = 0;              // d'un élément, s'ils ont tous la même
}

// Les modèles de .debug_abbrev : ce que l'on dit de chaque sorte de chose. Pour chacun : ce que c'est, s'il contient les suivants, puis des paires
// (information, forme).
private method(int[][]) models() { return [
    [0x11, 1, 0x25, 8, 0x13, 5, 0x03, 8, 0x1B, 8, 0x11, 1, 0x12, 7, 0x10, 0x17],    // 1 : tout le programme
    [0x24, 0, 0x03, 8, 0x3E, 11, 0x0B, 11],                                         // 2 : un type simple
    [0x0F, 0, 0x0B, 11, 0x49, 0x13],                                                // 3 : l'adresse d'un autre type
    [0x13, 1, 0x03, 8, 0x0B, 15],                                                   // 4 : ce qui a des champs
    [0x0D, 0, 0x03, 8, 0x49, 0x13, 0x38, 15],                                       // 5 : un champ
    [0x01, 1, 0x49, 0x13],                                                          // 6 : un tableau
    [0x21, 0, 0x2F, 15],                                                            // 7 : son dernier indice
    [0x2E, 1, 0x03, 8, 0x3A, 15, 0x3B, 15, 0x11, 1, 0x12, 7, 0x40, 0x18],           // 8 : une méthode
    [0x0B, 1, 0x11, 1, 0x12, 7],                                                    // 9 : un bloc
    [0x34, 0, 0x03, 8, 0x49, 0x13, 0x02, 0x18],                                     // 10 : une variable
    [0x05, 0, 0x03, 8, 0x49, 0x13, 0x02, 0x18],                                     // 11 : un paramètre
    [0x04, 1, 0x03, 8, 0x0B, 11],                                                   // 12 : un enum
    [0x28, 0, 0x03, 8, 0x1C, 15],                                                   // 13 : un de ses cas
    [0x0F, 0, 0x0B, 11],                                                            // 14 : une adresse, sans plus
    [0x2E, 1, 0x03, 8, 0x3A, 15, 0x3B, 15, 0x11, 1, 0x12, 7, 0x40, 0x18, 0x49, 0x13],   // 15 : une méthode qui renvoie quelque chose
    [0x01, 1, 0x49, 0x13, 0x50, 0x18],                                              // 16 : un tableau dont l'adresse se calcule
    [0x21, 0, 0x2F, 0x18],                                                          // 17 : un dernier indice qui se calcule
    [0x33, 1, 0x15, 0x13],                                                          // 18 : des champs présents selon la valeur d'un autre
    [0x19, 1, 0x16, 15],                                                            // 19 : ceux qui le sont pour cette valeur
]; }

private method pushText(o: int[], text: string) { o.pushAll(text.toBytes()); o.push(0); }

// Un nombre par groupes de 7 bits, le plus petit d'abord.
private method pushSmall(o: int[], n: int) {
    var rest = n;
    while (rest >= 128) { o.push(rest & 127 | 128); rest >>= 7; }
    o.push(rest);
}
private method pushSigned(o: int[], n: int) {
    var rest = n;
    while (rest < -64 || rest > 63) { o.push(rest & 127 | 128); rest >>= 7; }
    o.push(rest & 127);
}

// Une référence vers un type, qui n'est peut-être pas encore décrit.
private struct Patch { at: int; shape: Pictured; }

// Un texte et un tableau se montrent par leur contenu, dont l'adresse et la taille se calculent. `isPlain` : sans aucun calcul, par l'adresse de leur
// objet ; gdb 17 s'arrête sur une erreur interne dès qu'un élément de tableau contient quelque chose qui se calcule.
private struct Pictured { type: Type; isPlain: bool; }

class DebugWriter {
    let machine: Machine;
    let shown: Shown[];
    let files: SourceFile[];
    let layouts: Layouts;
    let base: int;                              // l'adresse du premier octet de code
    private let info: int[] = [];
    private let known: int[Pictured] = [];      // où est décrit chaque type ; -1 s'il attend de l'être
    private let waiting: Pictured[] = [];
    private let holes: Patch[] = [];
    private var charAt: int = 0;                // où est décrit le contenu d'un texte
    private var textAt: int = 0;                // et son adresse

    method(Section[]) run() {
        let abbreviations: int[] = [];
        for (let i, model in models()) {
            pushSmall(abbreviations, i + 1);
            for (let n in model) { pushSmall(abbreviations, n); }
            abbreviations.push(0); abbreviations.push(0);
        }
        abbreviations.push(0);
        writeInfo();
        let names = [0];
        let symbols = writeSymbols(names);
        return [
            Section { name: ".debug_abbrev", bytes: abbreviations }, Section { name: ".debug_info", bytes: info },
            Section { name: ".debug_line", bytes: writeLines() }, Section { name: ".debug_frame", bytes: writeFrames() },
            Section { name: ".symtab", kind: 2, bytes: symbols, info: symbols.length / 24, size: 24 }, Section { name: ".strtab", kind: 3, bytes: names },
        ];
    }

    // --- Les méthodes, leurs variables et les types ---

    private method writeInfo() {
        info.pushAll([0, 0, 0, 0, 4, 0, 0, 0, 0, 0, 8]);        // la taille, écrite à la fin ; DWARF 4 ; des adresses de 8 octets
        info.push(1);
        pushText(info, "gallop");
        info.pushLittleInt(12, 2);              // gdb compte comme en C
        pushText(info, files[0].path);
        pushText(info, "/");
        info.pushLittleInt(base, 8);
        info.pushLittleInt(machine.code.length, 8);
        info.pushLittleInt(0, 4);
        charAt = simple("char", 6, 1);
        textAt = info.length;
        pointTo(charAt);
        for (let f in machine.notes) { if (f.file >= 0) { writeFunction(f); } }
        while (waiting.length > 0) { writeType(waiting.pop()); }
        info.push(0);
        put(0, info.length - 4);
        for (let h in holes) { put(h.at, known[h.shape]!); }
    }
    private method put(at: int, n: int) { for (let i in 0..<4) { info[at + i] = n >> 8 * i & 0xFF; } }

    private method writeFunction(f: FunctionNote) {
        info.push(if (f.result == NONE) 8 else 15);
        pushText(info, f.name);
        pushSmall(info, f.file + 1);
        pushSmall(info, f.row);
        info.pushLittleInt(base + f.start, 8);
        info.pushLittleInt(f.end - f.start, 8);
        info.push(1); info.push(0x9C);          // les places se comptent depuis ce que valait rsp avant l'appel
        if (f.result != NONE) { refer(shown[f.result].type, true); }
        // Une variable n'existe qu'à partir de sa déclaration : chacune ouvre donc un bloc, qui va jusqu'à la fin de celui où elle est.
        let opened = [0];
        var last = NONE;            // là où s'est ouvert le dernier, si rien ne l'a refermé
        let open = (i: int, at: int) => {
            info.push(9);
            info.pushLittleInt(base + at, 8);
            info.pushLittleInt(endOf(f, i) - at, 8);
            opened[opened.length - 1]++;
        };
        for (let i, m in f.marks) {
            match (m.kind) {
                MARK_OPEN => { opened.push(0); last = NONE; }
                MARK_CLOSE => {
                    for (let k in 0..<opened.pop()) { info.push(0); }
                    last = NONE;
                }
                MARK_SHOWN => {
                    let x = shown[m.value];
                    let isParam = x.isParam && opened.length == 1;      // celui d'une fonction recopiée sur place n'est pas à cette méthode
                    if (!isParam && last != m.at) { open(i, m.at); last = m.at; }
                    writeShown(x, isParam, m.place - f.height());
                }
                else => {}
            }
        }
        for (let n in opened) { for (let k in 0..<n) { info.push(0); } }
        info.push(0);
    }

    // Où finit le bloc dans lequel est ce repère.
    private method(int) endOf(f: FunctionNote, mark: int) {
        var depth = 0;
        for (let i in mark + 1..<f.marks.length) {
            match (f.marks[i].kind) {
                MARK_OPEN => depth++;
                MARK_CLOSE => { if (depth == 0) { return f.marks[i].at; } depth--; }
                else => {}
            }
        }
        return f.end;
    }

    private method writeShown(x: Shown, isParam: bool, place: int) {
        info.push(if (isParam) 11 else 10);
        pushText(info, x.name);
        let isWords = x.type.shape is Nullable(inner) && isText(inner);
        if (isWords) { info.pushLittleInt(textAt, 4); } else { refer(x.type, false); }
        let steps = [0x91];
        pushSigned(steps, place);
        if (x.isInside) { steps.push(6); steps.push(0x23); pushSmall(steps, x.offset); }
        // Un texte qui peut être null : l'adresse de ses lettres, ou 0.
        if (isWords) { steps.pushAll([6, 0x12, 0x30, 0x2E, 8, TEXT_DATA, 0x1E, 0x22, 0x9F]); }
        pushSmall(info, steps.length);
        info.pushAll(steps);
    }

    private method(int) simple(name: string, encoding: int, size: int) {
        let at = info.length;
        info.push(2);
        pushText(info, name);
        info.push(encoding);
        info.push(size);
        return at;
    }
    private method pointTo(at: int) {
        info.push(3); info.push(8);
        info.pushLittleInt(at, 4);
    }

    private method refer(type: Type, isPlain: bool) {
        var shape = Pictured { type: type, isPlain: isPlain };
        if (type.shape is Nullable(inner) && !isOptional(type)) { shape = Pictured { type: inner, isPlain: true }; }
        if (!isText(shape.type) && !isList(shape.type) && !isStruct(shape.type) && !isOptional(shape.type)) { shape.isPlain = false; }
        if (known[shape] == null) { known[shape] = -1; waiting.push(shape); }
        holes.push(Patch { at: info.length, shape: shape });
        info.pushLittleInt(0, 4);
    }

    private method field(name: string, type: Type, at: int, isPlain: bool) {
        info.push(5);
        pushText(info, name);
        refer(type, isPlain);
        pushSmall(info, at);
    }
    private method fieldAt(name: string, type: int, at: int) {
        info.push(5);
        pushText(info, name);
        info.pushLittleInt(type, 4);
        pushSmall(info, at);
    }

    // Un objet : son adresse, puis ce qu'elle désigne.
    private method openObject(name: string, size: int) { pointTo(info.length + 6); openBody(name, size); }
    private method openBody(name: string, size: int) {
        info.push(4);
        pushText(info, name);
        pushSmall(info, size);
    }
    private method calculation(steps: int[]) { pushSmall(info, steps.length); info.pushAll(steps); }

    // Des valeurs qui se suivent. `start` : comment trouver la première ; `count` : combien il y en a, à partir de l'endroit décrit.
    private method(int) row(type: Type, start: int[], count: int[]) {
        let at = info.length;
        info.push(16); refer(type, true); calculation(start);
        info.push(17); calculation(count + [0x31, 0x1C]);
        info.push(0);
        return at;
    }
    // Ce que contient l'objet dont l'adresse est ici, à `offset` octets de son début ; 0 s'il n'y a pas d'objet.
    private method(int[]) inObject(offset: int, isRead: bool) { return inObject(offset, if (isRead) [6] else []); }
    private method(int[]) inObject(offset: int, read: int[]) {
        let steps = [0x23, offset] + read;
        return [0x97, 6, 0x12, 0x28, 3, 0, 0x2F, steps.length, 0] + steps;
    }
    // Le nombre rangé `offset` octets plus loin.
    private method(int[]) beside(offset: int) { return [0x97, 9, offset & 0xFF, 0x22, 6]; }
    private method(int) wholeAt() { return simple("int", 5, 8); }

    private method writeType(shape: Pictured) {
        let type = shape.type;
        let name = typeName(type);
        known[shape] = info.length;
        match (type.shape) {
            Int => { simple("int", 5, 8); }
            Bool => { simple("bool", 2, 1); }
            Char => { simple("char32_t", 0x10, 4); }
            Float => { simple("float", 4, 4); }
            Double => { simple("double", 4, 8); }
            String => {
                if (!shape.isPlain) {
                    info.push(16); info.pushLittleInt(charAt, 4); calculation(inObject(TEXT_DATA, false));
                    info.push(17); calculation(inObject(TEXT_LENGTH, [0x94, 4]) + [0x31, 0x1C]);
                    info.push(0);
                    return;
                }
                openObject(name, TEXT_DATA);
                fieldAt("length", simple("int", 7, 4), TEXT_CHARS);
                let row = info.length;
                info.push(16); info.pushLittleInt(charAt, 4); calculation([0x97]);
                info.push(17); calculation([0x97, 9, TEXT_LENGTH - TEXT_DATA & 0xFF, 0x22, 0x94, 4, 0x31, 0x1C]);           // quatre octets seulement
                info.push(0);
                fieldAt("text", row, TEXT_DATA);
                info.push(0);
            }
            Struct => {
                openBody(name, layouts.size(type));
                writeFields(type.symbol!, shape.isPlain);
            }
            Class => {
                openObject(name, layouts.objectSize(type.symbol!));
                writeFields(type.symbol!, false);
            }
            Enum => {
                let s = type.symbol!;
                if (!hasRefs(type)) { writeCases(name, s, 4); return; }
                openObject(name, layouts.objectSize(s));
                let tag = info.length;
                writeCases(name, s, 8);
                let known = info.length;
                fieldAt("case", tag, CASE_TAG);
                info.push(18); info.pushLittleInt(known, 4);
                for (let c in s.cases) {
                    info.push(19); pushSmall(info, c.index);
                    for (let i, f in c.fields) { field(f.decl.name.text, f.type, layouts.ofCase(c).offsets[i], false); }
                    info.push(0);
                }
                info.push(0);
                info.push(0);
            }
            Nullable(inner) => {
                openBody(name, layouts.size(type));
                let flag = simple("bool", 2, 1);
                let known = info.length;
                fieldAt("exists", flag, layouts.presence(type));
                if (!shape.isPlain) { info.push(18); info.pushLittleInt(known, 4); info.push(19); info.push(1); }
                field("value", inner, 0, shape.isPlain);
                if (!shape.isPlain) { info.push(0); info.push(0); }
                info.push(0);
            }
            Fixed(element, count) => {
                info.push(6); refer(element, true);
                info.push(7); pushSmall(info, count - 1);
                info.push(0);
            }
            List(element) => {
                if (!shape.isPlain) { row(element, inObject(LIST_DATA, true), inObject(LIST_LENGTH, true)); return; }
                openObject(name, LIST_SIZE);
                fieldAt("length", wholeAt(), LIST_LENGTH);
                fieldAt("items", row(element, [0x97, 6], beside(LIST_LENGTH - LIST_DATA)), LIST_DATA);
                info.push(0);
            }
            Map(value, key) => {
                openObject(name, MAP_SIZE);
                fieldAt("length", wholeAt(), MAP_LENGTH);
                let entry = info.length;                // chaque valeur suit sa clé
                let size = if (isStruct(key)) layouts.size(key) else 8;
                openBody("entry", size + layouts.size(value));
                field("key", key, 0, true);
                field("value", value, size, true);
                info.push(0);
                let entries = info.length;
                info.push(16); info.pushLittleInt(entry, 4); calculation([0x97, 6]);
                info.push(17); calculation(beside(MAP_USED - MAP_KEYS) + [0x31, 0x1C]);
                info.push(0);
                fieldAt("entries", entries, MAP_KEYS);
                info.push(0);
            }
            else => { info.push(14); info.push(8); }
        }
    }
    private method writeFields(s: TypeSymbol, isPlain: bool) {
        for (let f in s.fields) { field(f.decl.name.text, f.type, layouts.offset(s, f), isPlain); }
        info.push(0);
    }
    private method writeCases(name: string, s: TypeSymbol, size: int) {
        info.push(12);
        pushText(info, name);
        info.push(size);
        for (let c in s.cases) { info.push(13); pushText(info, c.name.text); pushSmall(info, c.index); }
        info.push(0);
    }

    // --- Les lignes ---

    private method(int[]) writeLines() {
        let head = [1, 1, 1, 0xFB, 14, 13, 0, 1, 1, 1, 1, 0, 0, 0, 1, 0, 0, 1, 0];
        for (let f in files) { pushText(head, if (f.isLibrary) f.path else fullPath(f.path) ?? f.path); head.pushAll([0, 0, 0]); }
        head.push(0);
        let o = [0, 0, 0, 0, 4, 0];
        o.pushLittleInt(head.length, 4);
        o.pushAll(head);
        for (let f in machine.notes) {
            if (f.file < 0) { continue; }
            o.pushAll([0, 9, 2]);               // une suite d'instructions, à partir de cette adresse
            o.pushLittleInt(base + f.start, 8);
            o.push(4); pushSmall(o, f.file + 1);
            var at = f.start; var row = 1; var isMain = true;
            let note = (to: int, line: int, isAnchor: bool) => {
                if (to != at) { o.push(2); pushSmall(o, to - at); at = to; }
                if (line != row) { o.push(3); pushSigned(o, line - row); row = line; }
                if (isAnchor != isMain) { o.push(6); isMain = isAnchor; }
                o.push(1);
            };
            note(f.start, f.row, true);
            if (f.heights.length > 0) { o.push(10); }       // la suivante est la première où les paramètres ont leur place
            for (let m in f.marks) { if (m.kind is MARK_LINE or MARK_ASIDE) { note(m.at, m.value, m.kind == MARK_LINE); } }
            o.push(2); pushSmall(o, f.end - at);
            o.pushAll([0, 1, 1]);
        }
        for (let i in 0..<4) { o[i] = o.length - 4 >> 8 * i & 0xFF; }
        return o;
    }

    // --- Remonter d'une méthode à celle qui l'a appelée ---

    private method(int[]) writeFrames() {
        let o: int[] = [];
        let add = (part: int[]) => {
            while (part.length % 8 != 4) { part.push(0); }
            o.pushLittleInt(part.length, 4);
            o.pushAll(part);
        };
        // Au début, avec un x86-64 : l'adresse de retour est à rsp, qui valait 8 de plus avant l'appel. Avec un ARM64, elle est dans un registre.
        let isArm = machine is Arm64;
        add([0xFF, 0xFF, 0xFF, 0xFF, 1, 0, 1, 0x78] + (if (isArm) [LINK, 0x0C, SP, 0] else [16, 0x0C, 7, 8, 0x90, 1]));
        for (let f in machine.notes) {
            let part = [0, 0, 0, 0];
            part.pushLittleInt(base + f.start, 8);
            part.pushLittleInt(f.end - f.start, 8);
            if (f.isFirst) { part.push(7); part.push(if (isArm) LINK else 16); }     // personne ne l'a appelée
            var at = f.start;
            var pushed = 0;
            for (let h in f.heights) {
                part.push(4); part.pushLittleInt(h.at - at, 4);
                part.push(0x0E); pushSmall(part, h.size);
                at = h.at;
                if (isArm && pushed == 0 && f.saved.length > 0) {       // tous sont rangés aussitôt, deux par instruction
                    at += (f.saved.length + 1) / 2 * 4;
                    part.push(4); part.pushLittleInt(at - h.at, 4);
                    for (let q in f.saved) { pushed++; if (!f.isFirst) { part.push(0x80 | q); pushSmall(part, pushed); } }
                }
                if (pushed < f.saved.length) { part.push(0x80 | numberOf(f.saved[pushed])); pushSmall(part, pushed + 2); pushed++; }
            }
            add(part);
        }
        return o;
    }
    // Le numéro que DWARF donne à ce registre.
    private method(int) numberOf(q: int) { return match (q) { RDX => 1; RCX => 2; RBP => 6; RSI => 4; RDI => 5; RSP => 7; else => q; }; }

    private method(int[]) writeSymbols(names: int[]) {
        let o: int[] = [0; 24].copy();
        for (let f in machine.notes) {
            o.pushLittleInt(names.length, 4);
            o.pushAll([2, 0, 1, 0]);
            o.pushLittleInt(base + f.start, 8);
            o.pushLittleInt(f.end - f.start, 8);
            pushText(names, f.name);
        }
        return o;
    }
}
