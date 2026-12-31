// L'arbre syntaxique d'un fichier, construit par parser.gp.
import shared;
import source;

// Un nom écrit dans le programme, et l'endroit où il l'est.
struct Name {
    text: string;
    span: Span;
    types: TypeRef[]?;  // Pile<int> : les types écrits juste après, s'il y en a
}

let MISSING_NAME = "?";     // là où le parser en attendait un

// --- Types --------------------------------------------------------------------------

class TypeRef {
    let span: Span;
    let shape: Shape;
    let isNullable: bool = false;
}

// Un type sans son « ? » éventuel.
enum Shape {
    Named(name: string, args: TypeRef[]),                   // Point, Pile<int>
    List(element: TypeRef),
    Fixed(element: TypeRef, size: int),                     // int[3]
    Map(value: TypeRef, key: TypeRef),
    Brackets(element: TypeRef, items: Bracket[]),           // int[3][N] : le sens dépend de ce que désigne N
    Function(params: TypeRef[], result: TypeRef),
}

// Entre crochets : une taille écrite en chiffres, ou un nom, qui est une constante ou le type des clés.
struct Bracket {
    span: Span;
    size: int?;
    owner: string?;     // le type, dans int[Grille.COTE]
    name: string?;
}

// --- Expressions --------------------------------------------------------------------

class Expr {
    let span: Span;
    let kind: ExprKind;
}

enum ExprKind {
    Integer(value: int), Decimal(value: double), Boolean(value: bool), Character(code: int), Text(value: string),
    Null, This,
    Super,                                                  // seulement devant un point : super.nom(args)
    Insert(parts: Expr[]),                                  // "a${x}b"
    Variable(name: string),
    Generic(name: Name),                                    // Pile<int>, devant un point
    Field(base: Expr, name: Name),
    Access(base: Expr, name: Name, args: Expr[]?),          // objet?.nom, objet?.nom(args)
    Call(receiver: Expr?, name: Name, args: Expr[]),        // super(args) : le nom est « super »
    Apply(callee: Expr, args: Expr[]),                      // f(1)(2), actions[0]()
    List(elements: Expr[]),
    Repeat(value: Expr, count: Expr),                       // [0; 16]
    Map(keys: Expr[], values: Expr[]),
    Index(base: Expr, index: Expr),
    Object(name: Name, fields: FieldValue[]),
    With(base: Expr, fields: FieldValue[]),                 // objet with { champ: valeur } : une copie, un peu différente
    Match(choice: Choice),
    If(condition: Expr, first: Expr, second: Expr),         // if (condition) a else b
    Lambda(params: Param[], body: Expr),                    // x => valeur
    LambdaBlock(params: Param[], body: Block),              // x => { ... }
    Leave(exit: Stmt),                                      // return, throw, break, continue ou un bloc qui s'en va, toujours à droite de « ?? »
    Unary(op: Op, operand: Expr),
    Binary(op: Op, left: Expr, right: Expr),
    Unwrap(operand: Expr),                                  // x!
    Convert(target: Name, value: Expr),                     // int(x)
    Let(name: Name, value: Expr),                           // let x = valeur, seulement parmi les tests d'une condition
    Is(value: Expr, pattern: Pattern),                      // valeur is Rond(r) : est-ce ce cas ? c is ' ' or '\t' : l'un de ceux-là ?
    Range(range: Range),
}

// Ce qui est écrit devant le dernier point ou le dernier crochet : a.b pour a.b.c, a.b[0] et a.b(x). null s'il n'y a rien.
method(Expr?) receiverOf(e: Expr) {
    return match (e.kind) {
        Field(base, _) => base;
        Access(base, _, _) => base;
        Call(receiver, _, _) => receiver;
        Apply(callee, _) => callee;
        Index(base, _) => base;
        With(base, _) => base;
        else => null;
    };
}

// Ce test, ou l'un de ceux que « && » réunit, nomme-t-il ce qu'il trouve : f is Rond(r) ?
method(bool) testsNames(e: Expr) {
    return match (e.kind) {
        Binary(op, left, right) => op == Op.And && (testsNames(left) || testsNames(right));
        Is(_, pattern) => pattern.kind is Case(_, _, bindings, _) && (bindings ?? []).any(b => b.text != "_");
        else => false;
    };
}

method(bool) isLink(e: Expr) { return e.kind is Access; }

enum Op {
    Add, Subtract, Multiply, Divide, Modulo,
    Equal, NotEqual, Less, LessEqual, Greater, GreaterEqual,
    And, Or, Negate, Not,
    Otherwise,              // valeur ?? autre
    BitAnd, BitOr, BitXor, BitNot, ShiftLeft, ShiftRight, ShiftRightZero,
}

struct FieldValue {
    name: Name;
    value: Expr;
}

struct Param {
    name: Name;
    type: TypeRef?;     // null seulement pour un paramètre de x => ... écrit sans type
}

// --- Match --------------------------------------------------------------------------

class Choice {
    let span: Span;
    let value: Expr;
    let isValue: bool;      // sinon, c'est une instruction
    let isBlock: bool = false;  // x ?? { ... give 3; } : ce bloc, comme seul cas
    let arms: Arm[] = [];
}

class Arm {
    let span: Span;
    let isElse: bool;
    let patterns: Pattern[];
    let body: Stmt?;    // l'un ou l'autre ; dans un match qui produit une valeur, un bloc { ... } qui la donne avec « give »
    let value: Expr?;
}

struct Pattern {
    span: Span;
    kind: PatternKind;
}

enum PatternKind {
    Null,
    // owner : l'enum, s'il est écrit, ou le type d'une constante ; types : ceux d'une classe générique, comme Boite<int>
    Case(owner: string?, name: string, bindings: Name[]?, types: TypeRef[]?),
    Value(value: Expr),
    Range(range: Range),
    OneOf(patterns: Pattern[]),     // après « is » : ' ' or '\t'
}

let TEST_USAGE = "test \"ce qu'il vérifie\" { check(...); }";

let MISPLACED_LET = "« let » nomme ici une valeur au mauvais endroit.\nPourquoi : il s'écrit au début de la condition d'un « if » ou d'un « while », "
    + "ou juste après « && ».\nSolution : écris « if (let x = valeur && x > 0) ».";

// Ces appels acceptent une suite entre leurs parenthèses.
method(bool) takesRange(name: string) { return name is "random" or "pushAll" or "insertAll"; }

// Une suite de nombres ou de caractères : 1..10, 0..<10 ou 0..100 by 5. Un motif n'a pas de pas.
class Range {
    let span: Span;
    let first: Expr;
    let last: Expr;
    let isExclusive: bool;  // ..< : s'arrête avant `last`
    let step: Expr?;
}

// --- Instructions -------------------------------------------------------------------

class Block {
    let statements: Stmt[] = [];
    var close: Span;    // accolade fermante
}

class Stmt {
    let span: Span;
    let kind: StmtKind;
    var inner: Block[] = [];    // les blocs que contiennent ses expressions : ceux d'un « match » qui produit une valeur
}

enum StmtKind {
    Let(name: Name, binding: Binding, type: TypeRef?, value: Expr?),
    Assign(target: Expr, op: Op?, value: Expr),             // op : null pour « = », Otherwise pour « ??= »
    Evaluate(value: Expr),
    Nested(block: Block),
    If(condition: Expr, body: Block, otherwise: Stmt?),
    While(condition: Expr, body: Block),
    For(first: Stmt?, condition: Expr?, step: Stmt?, body: Block),
    ForEach(name: Name, second: Name?, values: Expr, body: Block),
    ForRange(name: Name, range: Range, body: Block),
    Match(choice: Choice),
    Return(value: Expr?),
    Give(value: Expr),                                      // la valeur du cas où l'on est
    Break, Continue,
    Throw(value: Expr),
    Try(body: Block, handlers: Handler[], last: Block?),    // last : le bloc « finally »
}

// catch (e: SoldeInsuffisant) { ... }, ou catch (e) { ... } pour toutes les erreurs.
class Handler {
    let span: Span;
    let name: Name;
    let type: TypeRef?;
    let body: Block;
}

enum Binding { Let, Var, WeakLet, WeakVar } // WeakLet est refusé plus tard, avec un message clair

// --- Déclarations -------------------------------------------------------------------

// Qui voit un membre : tout le monde, les classes qui héritent de la sienne, ou seulement son type.
enum Visibility { Public, Protected, Private }

// let TAILLE = 16; en dehors des méthodes, ou un champ « static », qui peut être « var ».
// Dans un bloc « extern », c'est une valeur que donne le C : `value` y est null.
class Constant {
    let header: Extern? = null;
    let name: Name;
    let isPrivate: bool;
    let isProtected: bool = false;
    let binding: Binding;
    let type: TypeRef?;
    let value: Expr;
}

class Method {
    let header: Extern? = null;     // si c'est une fonction du C : le bloc qui l'annonce
    let isValue: bool = false;      // une constante du C, que l'on lit en appelant cette « fonction »
    let host: TypeRef? = null;      // method(string) DateTime.nomDuMois() : le type auquel elle s'ajoute
    let name: Name;
    let typeParams: Name[] = [];    // method(T) premier<T>(t: T[])
    let isConstructor: bool;
    let isPrivate: bool;
    let isProtected: bool = false;
    let isStatic: bool;     // appartient au type : pas de « this »
    let isAbstract: bool = false;   // abstract method : les classes qui héritent de la sienne l'écrivent
    let isOverride: bool;   // remplace celle de la classe parente, ou le corps que donne une interface
    let result: TypeRef;
    let params: Param[];
    let body: Block?;       // null si elle est abstraite ou écrite en C, ou si une interface laisse les classes l'écrire
    let isTest: bool = false;   // test "..." { ... }, dont `name` est la phrase

    method(bool) isDestructor() { return name.text == "destructor"; } // un mot-clé, qu'aucune autre ne peut porter
}

struct Field {
    name: Name;
    isPrivate: bool;
    isProtected: bool = false;
    binding: Binding;
    type: TypeRef;
    json: Name?;        // prenom: string as "first-name" : son nom dans un texte JSON
    value: Expr?;
}

struct EnumCase {
    name: Name;
    fields: Field[];
}

enum DeclKind {
    Class, Struct, Enum, Interface,
    Exception,      // une struct que l'on peut lancer
    Foreign,        // class SDL_Window; dans un bloc « extern » : un objet du C, dont Gallop ne connaît que l'adresse
}

class TypeDecl {
    let header: Extern? = null;     // si ce type est celui d'un fichier C
    let name: Name;
    let params: Name[] = [];        // class Pile<T>
    let kind: DeclKind;
    let isPrivate: bool;
    let isAbstract: bool = false;   // abstract class
    var parent: Name? = null;       // class Chien extends Animal
    let interfaces: Name[] = [];    // class Chien implements Animal
    let cases: EnumCase[] = [];
    let statics: Constant[] = [];
    let fields: Field[] = [];
    let constructors: Method[] = [];
    var cleanup: Method? = null;    // son destructeur ; « destructor » est un mot-clé
    let methods: Method[] = [];

    method(bool) hasStatic(name: string) {
        return statics.any(c => c.name.text == name) || methods.any(m => m.isStatic && m.name.text == name);
    }
}

// extern "zlib.h" link "z" { ... } : ce que le programme utilise d'un fichier C. Les déclarations du bloc se rangent avec les
// autres, et le désignent par leur `header`.
// extern "libz.so.1" { ... } : d'une bibliothèque déjà compilée, sans passer par son fichier .h.
// extern "libz.so.1" or "zlib1.dll" { ... } : de même, avec son nom sous Linux et sous Windows.
class Extern {
    let file: Name;             // zlib.h, ou libz.so.1 ; ou bien, si isFound, une méthode du programme
    let isFound: bool = false;  // extern find { ... } : « find » donne l'adresse de chacune de ces fonctions, d'après son nom
    var other: Name? = null;    // la même bibliothèque, sous l'autre système
    let libraries: Name[] = [];
    var path: string? = null;   // si ce fichier est à côté du programme ; null si le système le fournit. Voir modules.gp
    var names: Exported[string]? = null;    // ce que contient la bibliothèque, si elle est sur cet ordinateur
    var read: string = "";                  // et le nom sous lequel on l'y a trouvée
    var isOther: bool = false;              // c'est celle de l'autre système : elle a sans doute les mêmes noms, mais ce n'est pas sûr

    // Des fonctions déjà compilées, dont seul ce bloc dit la forme.
    method(bool) isShared() { return isFound || isSharedName(file.text); }
    // Son nom sous ce système ; null si ce bloc ne le dit pas.
    method(Name?) nameOn(isWindows: bool) {
        if (isFound || isDll(file.text) == isWindows) { return file; }
        return if (let o = other) (if (isDll(o.text) == isWindows) o else null) else null;
    }
    method(string) label() { return if (isFound) "extern ${file.text}" else file.text; }
    method(bool) isMachine() { return file.text == "machine"; }     // seulement dans le moteur, et là où le compilateur parle au système
}

method(bool) isDll(name: string) { return name.toLower().endsWith(".dll"); }

method(bool) isSharedName(name: string) {
    return isDll(name) || (name.endsWith(".so") || name.contains(".so.")) && !name.endsWith(".h") && !name.endsWith(".c");
}

class Program {
    let imports: Name[] = [];
    let externs: Extern[] = [];
    let constants: Constant[] = [];
    let types: TypeDecl[] = [];
    let methods: Method[] = [];
    let added: Method[] = [];       // celles qui s'ajoutent à un type
    let tests: Method[] = [];
    var ranges: int = 0;            // combien de suites y sont rangées dans une valeur : let r = 1..10;

    // « import outils.texte; » se désigne par « texte », son dernier mot, ou par « outils.texte ».
    method(bool) hasImport(words: string) { return imports.any(i => isCalled(i.text, words)); }

    // Ces mots désignent-ils cet import ? Un chemin entier passe devant un dernier mot : après « import a.cartes; import cartes; »,
    // « cartes » est le second.
    method(bool) isMeant(name: Name, words: string) {
        return name.text == words || isCalled(name.text, words) && !imports.any(i => i.text == words);
    }

    // Ces mots sont-ils un tel nom, ou son début ?
    method(bool) startsImport(words: string) { return hasImport(words) || imports.any(i => i.text.startsWith(words + ".")); }
}

method(bool) isCalled(path: string, words: string) { return path == words || path.endsWith("." + words) && !words.contains("."); }

// outils.texte, écrit dans une expression ; null si ce n'est pas une suite de noms.
method(string?) wordsOf(e: Expr) {
    match (e.kind) {
        Variable(name) => return name;
        Field(base, name) => {
            let start = if (name.types == null) wordsOf(base) else null;
            return if (start != null) "${start}.${name.text}" else null;
        }
        else => return null;
    }
}

// --- Textes ---------------------------------------------------------------------------

// Le mot qui commence une telle déclaration.
method(string) kindText(kind: DeclKind) {
    return match (kind) {
        Class, Foreign => "class"; Struct => "struct"; Enum => "enum"; Interface => "interface"; Exception => "exception";
    };
}

// Un espace, puis « private » ou « protected » ; rien si tout le monde voit ce membre.
method(string) visibilityText(isPrivate: bool, isProtected: bool) {
    return if (isPrivate) " private" else if (isProtected) " protected" else "";
}

method(string) bindingText(binding: Binding) {
    return match (binding) { Let => "let"; Var => "var"; WeakLet => "weak let"; WeakVar => "weak var"; };
}

method(bool) isComparison(op: Op) {
    return match (op) { Equal, NotEqual, Less, LessEqual, Greater, GreaterEqual => true; else => false; };
}

method(string) opText(op: Op) {
    return match (op) {
        Add => "+";
        Subtract, Negate => "-";
        Multiply => "*";
        Divide => "/";
        Modulo => "%";
        Equal => "==";
        NotEqual => "!=";
        Less => "<";
        LessEqual => "<=";
        Greater => ">";
        GreaterEqual => ">=";
        And => "&&";
        Or => "||";
        Not => "!";
        Otherwise => "??";
        BitAnd => "&";
        BitOr => "|";
        BitXor => "^";
        BitNot => "~";
        ShiftLeft => "<<";
        ShiftRight => ">>";
        ShiftRightZero => ">>>";
    };
}

method(bool) isShift(op: Op) { return match (op) { ShiftLeft, ShiftRight, ShiftRightZero => true; else => false; }; }

// Pourquoi ce décalage est refusé.
method(string) negativeShift(op: Op, count: int) {
    return "« ${opText(op)} » attend un nombre de bits positif, et tu donnes ${count}.\nSolution : pour décaler à "
        + (if (op == Op.ShiftLeft) "droite, écris « >> »." else "gauche, écris « << ».");
}

// Un calcul sur les bits, entre deux int ; « & », « | » et « ^ » valent aussi entre deux bool.
method(bool) isBitwise(op: Op) { return isShift(op) || match (op) { BitAnd, BitOr, BitXor => true; else => false; }; }
