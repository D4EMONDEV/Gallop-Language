// La place que prend chaque valeur en mémoire.
//
// Un objet commence par 16 octets que le moteur connaît, voir runtime/engine/memory.gp ; ses champs suivent. Une valeur « T? » qui n'est pas
// déjà une adresse est suivie d'un octet, qui dit si elle existe.
import type;

let HEAD = 16;              // le compteur de références, puis l'adresse de la description du type
let CASE_TAG = 16;          // le numéro du cas, dans un enum avec données
let CASE_DATA = 24;
let LIST_LENGTH = 16; let LIST_ROOM = 24; let LIST_DATA = 32; let LIST_SIZE = 48;
let TEXT_LENGTH = 16; let TEXT_CHARS = 20; let TEXT_DATA = 24;       // les deux premiers sur quatre octets ; 0 caractère : pas encore comptés
let CODE = 16; let CAPTURES = 24;       // d'une fonction rangée dans une valeur
let ERROR_WHERE = 16; let ERROR_VALUE = 24;

// Le message d'une valeur null suivie de « ! ».
let NULL_USED = "Cette valeur est null, et « ! » disait le contraire.\nSolution : teste-la d'abord avec « != null », ou donne une autre valeur avec « ?? ».";

// Un dictionnaire : ses entrées se suivent dans un tableau, chaque valeur après sa clé, et un autre a un résumé de chaque clé, 0 si elle est supprimée.
// Un troisième donne la place d'une entrée d'après ce résumé.
let MAP_LENGTH = 16; let MAP_USED = 24; let MAP_ROOM = 32; let MAP_FIRST = 40; let MAP_KEYS = 48; let MAP_VALUES = 56;
let MAP_HASHES = 64; let MAP_TABLE = 72; let MAP_BITS = 80; let MAP_WALKERS = 88; let MAP_KEY_SIZE = 96; let MAP_STEP = 104; let MAP_SIZE = 112;

// La description d'un type, vers laquelle pointe chaque objet.
let READER_LIST = 24;       // le morceau de fichier qu'une boucle parcourt : voir runtime/engine/readers.gp
let TYPE_NAME = 0; let TYPE_DROP = 8; let TYPE_LIVE = 16; let TYPE_NUMBER = 24; let TYPE_DESTRUCTOR = 32; let TYPE_WHERE = 40;
let TYPE_PARENT = 48; let TYPE_DROP_PART = 56; let TYPE_FINISH_PART = 64; let TYPE_TWIN = 72; let TYPE_SHOW = 80; let TYPE_SIZE = 88;
let TYPE_COPY = 96; let TYPE_ITEM = 104; let TYPE_DEEP = 112;     // seulement dans un programme qui lance des tâches : voir m_copies.gp
let TYPE_HELD = 120;        // avec --leak-check : voir m_leaks.gp

class Layout {
    let offsets: int[] = [];    // de chaque champ
    var size: int = 0;
    var align: int = 1;

    // La place suivante, pour une valeur de cette taille.
    method(int) add(size: int, align: int) {
        let at = roundUp(this.size, align);
        offsets.push(at);
        this.size = at + size;
        this.align = max(this.align, align);
        return at;
    }
}

method(int) roundUp(n: int, by: int) { return (n + by - 1) / by * by; }

// Un « T? » qui n'est pas une adresse : la valeur, puis l'octet qui dit si elle existe.
method(bool) isOptional(type: Type) {
    return type.shape is Nullable(base) && match (base.shape) {
            String, Class, Interface, Foreign, List, Map, Function => false;
            Enum => !hasRefs(base);
            else => true;
        };
}

// Une valeur trop grande pour un registre : elle reste en mémoire, et l'on passe son adresse.
method(bool) isBig(type: Type) {
    return match (type.shape) { Struct, Fixed => true; else => isOptional(type); };
}

method(bool) isReal(type: Type) { return match (type.shape) { Float, Double => true; else => false; }; }

class Layouts {
    private let structs: Layout[TypeSymbol] = [];
    private let cases: Layout[CaseSymbol] = [];

    method(int) size(type: Type) {
        match (type.shape) {
            Bool => return 1;
            Int => return if (type.id == BYTE) 1 else 8;
            Char, Float => return 4;
            Enum => return if (hasRefs(type)) 8 else 4;
            Struct => { let l = of(type.symbol!); return roundUp(max(l.size, 1), l.align); }
            Fixed(element, count) => return size(element) * count;
            Nullable(base) => return if (isOptional(type)) roundUp(size(base) + 1, align(base)) else 8;
            else => return 8;
        }
    }

    method(int) align(type: Type) {
        match (type.shape) {
            Struct => return of(type.symbol!).align;
            Fixed(element, _) => return align(element);
            Nullable(base) => return if (isOptional(type)) align(base) else 8;
            else => return size(type);
        }
    }

    // Où est l'octet qui dit si cette valeur « T? » existe.
    method(int) presence(type: Type) { return size(underlying(type)); }

    // Les champs d'une struct, d'une classe ou d'une exception.
    method(Layout) of(s: TypeSymbol) {
        let known = structs[s];
        if (known != null) { return known; }
        let l = Layout { size: if (s.isClass()) HEAD else 0 };
        for (let f in s.fields) { l.add(size(f.type), align(f.type)); }
        if (s.isClass()) { l.align = 8; }
        structs[s] = l;
        return l;
    }

    method(int) offset(s: TypeSymbol, f: FieldSymbol) { return of(s).offsets[f.index]; }

    method(Layout) ofCase(c: CaseSymbol) {
        let known = cases[c];
        if (known != null) { return known; }
        let l = Layout { size: CASE_DATA };
        for (let f in c.fields) { l.add(size(f.type), align(f.type)); }
        cases[c] = l;
        return l;
    }

    // La taille d'un objet de ce type : celle d'une classe, ou du plus grand des cas d'un enum.
    method(int) objectSize(s: TypeSymbol) {
        if (s.isClass()) { return roundUp(of(s).size, 8); }
        return roundUp(s.cases.map(c => ofCase(c).size).max() ?? CASE_DATA, 8);
    }
}
