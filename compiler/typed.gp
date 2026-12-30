// L'arbre typé, construit par checker.gp et statements.gp : chaque nom y est relié à ce qu'il désigne, chaque
// valeur a son type, et les conversions sont écrites. C'est tout ce dont la génération de C a besoin.
import advice;
import ast;
import declarations;
import generics;
import modules;
import source;
import type;

// --- Valeurs ------------------------------------------------------------------------

// Une expression. Elle change encore après sa création, quand le contexte fixe son type :
// le 1 de « let x: double = 1; » devient un décimal.
class Value {
    let span: Span;
    var type: Type;
    var kind: ValueKind;
    var guess: Guess? = null;   // si ses types ont été devinés : voir generics.gp
}

enum ValueKind {
    Invalid,                                                // déjà signalée
    Integer(value: int), Decimal(value: double), Boolean(value: bool), Character(code: int), Text(value: string),
    Null, This,
    Super,                                                  // « this », pour appeler une méthode de sa classe parente
    Insert(parts: Value[]),                                 // "a${x}b", mais aussi a + b
    Local(variable: Variable),
    Constant(symbol: ConstantSymbol),
    Static(symbol: ConstantSymbol),                         // un champ « static var »
    Field(base: Value, field: FieldSymbol),
    Length(base: Value),
    Access(known: Variable, value: Value, result: Value),   // value?.nom : `result` se calcule sur `known`, value sans null
    Call(receiver: Value?, target: MethodSymbol, args: Value[]),
    Builtin(receiver: Value?, name: string, args: Value[]), // println(x), liste.push(x)
    Random(range: TypedRange?),                             // random(1..6), ou random() : un double de 0 à 1
    Apply(callee: Value, args: Value[]),                    // appel d'une fonction rangée dans une valeur
    List(elements: Value[]),
    Repeat(value: Value, count: Value),                     // [0; 16] : la valeur est calculée pour chaque case
    Map(keys: Value[], values: Value[]),
    Index(base: Value, index: Value),
    Object(symbol: TypeSymbol, fields: GivenField[]),
    // Une copie de `base`, où ces champs ont une autre valeur. `last` : une méthode qui remet la copie en ordre.
    With(base: Value, fields: GivenField[], last: MethodSymbol?),
    Case(which: CaseSymbol, args: Value[]),
    Match(choice: TypedChoice),
    If(condition: Value, values: Value[]),                  // toujours deux valeurs
    Otherwise(known: Variable, value: Value, values: Value[]), // value ?? autre : `known`, value sans null, puis autre
    // value ?? return null : `known`, seul dans `values`, est value sans null ; sinon, `exit` s'en va.
    OrLeave(known: Variable, value: Value, values: Value[], exit: TypedStmt),
    Lambda(lambda: Lambda),
    Unary(op: Op, operand: Value),
    Binary(op: Op, left: Value, right: Value),
    Unwrap(operand: Value),
    Let(variable: Variable, value: Value),                  // parmi les tests d'une condition : `value` n'est pas null, `variable` la nomme
    Is(value: Value, pattern: TypedPattern),                // parmi les tests d'une condition, les noms du motif servent à la suite
    Convert(value: Value),                                  // écrite dans le programme : int(x)
    Adapt(value: Value),                                    // ajoutée ici : int vers double, T vers T?, Chien vers Animal
}

struct GivenField {
    name: Name;
    field: FieldSymbol?;    // null si le type n'a pas ce champ
    value: Value;
}

// Les tests réunis par « && » dans cette condition, si l'un d'eux nomme une valeur ; sinon, aucun.
method(Value[]) testsOf(condition: Value) {
    let tests: Value[] = [];
    var hasNames = false;
    let waiting = [condition];
    while (waiting.length > 0) {        // du dernier au premier
        let v = waiting.pop();
        match (v.kind) {
            Binary(op, left, right) => {
                if (op == Op.And) {
                    waiting.pushAll([left, right]);
                    continue;
                }
            }
            Let => hasNames = true;
            Is(_, pattern) => { if (givesNames(pattern)) { hasNames = true; } }
            else => {}
        }
        tests.push(v);
    }
    if (!hasNames) { return []; }
    tests.reverse();
    return tests;
}

method(bool) isNull(v: Value) { return v.kind is Null; }

// La fonction qui lit cette valeur, si c'est une constante du C.
method(MethodSymbol?) readerOf(v: Value) {
    return if (v.kind is Call(_, target, _) && target.decl.isValue) target else null;
}

// Cette valeur, sans le passage de T à T?.
method(Value) bareOf(v: Value) { return if (v.kind is Adapt(inner)) bareOf(inner) else v; }

method(Value) newValue(span: Span, type: Type, kind: ValueKind) {
    return Value { span: span, type: type, kind: kind };
}

method(bool) isThis(v: Value) { return v.kind is This; }
method(bool) isSuper(v: Value) { return v.kind is Super; }

// --- Constantes ---------------------------------------------------------------------

// let TAILLE = 16; en dehors des méthodes, ou un champ « static ». Voir constants.gp.
class ConstantSymbol {
    let decl: Constant;
    let module: Module;
    weak var owner: TypeSymbol? = null; // null en dehors d'un type
    var visit: Visit = Visit.New;       // pour trouver celles qui dépendent d'elles-mêmes
    var type: Type;                     // Error si sa valeur est incorrecte
    // Calculée : un littéral, un cas d'enum ou une liste de ces valeurs. Pour un « static var », c'est sa valeur de
    // départ, qui peut aussi être null ou contenir des tableaux et des dictionnaires.
    var value: Value? = null;
    var code: string? = null;           // sa traduction : voir c_writer.gp
    var reader: MethodSymbol? = null;   // si elle vient d'un bloc « extern », la fonction C qui la lit

    method(string) name() { return decl.name.text; }
    method(string) label() { return if (owner != null) "${owner!.label}.${name()}" else name(); }
    method(bool) isVar() { return decl.binding != Binding.Let; }
    method(bool) isWeak() { return decl.binding == Binding.WeakVar; }
}

// --- Variables ----------------------------------------------------------------------

// La variable d'un parcours, comme « p » dans for (let p in ps), et ce qu'il faut écrire pour changer ce qu'elle montre.
struct Drawn {
    copy: string?;              // « une copie de l'élément » ; null : un nombre que compte la boucle
    header: string? = null;     // « for (let i, p in ps) », s'il manque l'indice
    place: string? = null;      // « ps[i] », ce qu'il faut changer à sa place ; null : rien
    isInMap: bool = false;

    // `name` : son nom. `call` : la méthode qui la modifie, comme « avance() ».
    method(string) advice(name: string, call: string?) {
        let there = place ?? return "copie « ${name} » dans une « var »";
        if (isInMap) { return "donne sa nouvelle valeur à « ${there} »"; }
        let action = if (call != null) "« ${there}.${call} »" else "change « ${there} »";
        return if (let line = header) "écris « ${line} », puis ${action}" else if (call != null) "écris ${action}" else action;
    }
}

class Variable {
    let name: string;
    let span: Span;
    var type: Type;
    weak var owner: Lambda?;            // fonction x => ... qui la déclare
    var isVar: bool = false;
    var isWeak: bool = false;
    var isParam: bool = false;
    var isBinding: bool = false;        // nommée par un motif de match
    var isObject: bool = false;         // l'objet d'une méthode désignée par son nom : voir Lambda.bound
    var isKnown: bool = false;          // la valeur de gauche de « ?. » ou « ?? », une fois testée
    var isCaught: bool = false;         // l'erreur que nomme un « catch »
    var drawn: Drawn? = null;           // si elle est celle d'un parcours
    var isTaken: bool = false;          // lue une seule fois : elle cède la référence qu'elle détient
    var isShared: bool = false;         // « var » utilisée par une fonction x => ... : les deux la voient changer
    var writtenByLambda: bool = false;  // une fonction x => ... peut la modifier à n'importe quel appel
    var isChanged: bool = false;        // une méthode de struct, ou le bloc d'un cas, la modifie peut-être au milieu d'une instruction
    let midway: int[] = [];             // où, dans le programme : seulement par le bloc d'un cas
    var number: int = 0;                // voir c_names.gp
    var use: VariableUse? = null;       // ce que l'on en fait, si le programme la déclare avec « let » ou « var » : voir advice.gp
    // À l'endroit analysé :
    var isNonnull: bool = false;        // de type T?, mais on sait qu'elle n'est pas null
    var assignCount: int = 0;
}

// --- Fonctions ----------------------------------------------------------------------

// x => corps. Une méthode désignée par son nom prend aussi cette forme : estPair devient x => estPair(x), et
// joueur.carte devient () => objet.carte(), où `bound` est l'objet, évalué une seule fois.
class Lambda {
    let span: Span;
    let source: Expr?;                      // l'expression d'où elle vient
    let params: Param[] = [];               // tels qu'ils sont écrits, avec body ou block
    let body: Expr? = null;
    let block: Block? = null;
    let target: Name? = null;               // méthode désignée par son nom
    let isOnThis: bool = false;             // elle s'appelle sur l'objet courant
    let candidates: MethodSymbol[] = [];    // ses surcharges
    let program: Declarations? = null;
    var bound: Variable? = null;
    var boundValue: Value? = null;

    // Le résultat.
    var variables: Variable[] = [];         // les paramètres
    var value: Value? = null;               // l'un ou l'autre, comme body et block
    var statements: TypedBlock? = null;
    var captures: Variable[] = [];          // variables extérieures utilisées
    var usesThis: bool = false;
    var isTask: bool = false;               // donnée à start ou à parallelMap : ce qui l'entoure n'y est qu'une copie
    var number: int = 0;                    // voir c_names.gp

    // Pour l'analyser plus tard, quand le contexte donnera les types qui manquent.
    weak var outer: Lambda?;
    var scope: Variable[] = [];             // variables visibles
    var nonnull: bool[] = [];               // celles dont on savait qu'elles n'étaient pas null
    let paramTypes: Type?[] = [];           // types écrits
    var isChecked: bool = false;
    var returns: Value[] = [];
    var mayFall: bool = false;              // peut se terminer sans renvoyer de valeur
}

// --- Instructions -------------------------------------------------------------------

class TypedBlock {
    let close: Span;
    let statements: TypedStmt[] = [];
    var ends: bool = false;     // l'exécution ne continue jamais après
}

class TypedStmt {
    let span: Span;
    let kind: TypedStmtKind;
    let ends: bool;
}

enum TypedStmtKind {
    Invalid,
    Let(variable: Variable, value: Value?),
    Assign(target: Value, op: Op?, value: Value),
    Evaluate(value: Value),
    Nested(block: TypedBlock),
    If(condition: Value, body: TypedBlock, otherwise: TypedStmt?),
    While(condition: Value, body: TypedBlock),
    For(first: TypedStmt?, condition: Value?, step: TypedStmt?, body: TypedBlock),
    ForEach(variable: Variable, second: Variable?, values: Value, body: TypedBlock), // indice ou clé, puis élément
    ForRange(variable: Variable, range: TypedRange, body: TypedBlock),
    Match(choice: TypedChoice),
    Return(value: Value?),
    Give(value: Value),
    Super(target: MethodSymbol, args: Value[]),             // le constructeur de la classe parente
    Break, Continue,
    Throw(value: Value),
    Try(body: TypedBlock, handlers: TypedHandler[], last: TypedBlock?),
}

// Un « catch » : le type de `variable` dit ce qu'il attrape.
class TypedHandler {
    let variable: Variable;
    let body: TypedBlock;
}

// Une suite à parcourir, ou dont random tire un élément. Ses bornes et son pas sont calculés une seule fois, d'abord.
class TypedRange {
    let span: Span;
    let first: Value;
    let last: Value;
    let isExclusive: bool;
    let step: Value?;
    let type: Type;         // int ou char
    let isValid: bool;      // sinon, une erreur est déjà signalée
}

class TypedChoice {
    let span: Span;
    let value: Value;
    let arms: TypedArm[] = [];
    let values: Value[] = [];   // toutes celles que le match peut produire ; aucune si c'est une instruction
    var ends: bool = true;
}

class TypedArm {
    let span: Span;
    let isElse: bool;
    let patterns: TypedPattern[];
    let body: TypedStmt?;       // l'un ou l'autre : voir Arm
    let value: Value?;
    let mayGiveAgain: bool;     // une erreur lancée par un « finally » peut faire oublier la valeur déjà donnée
}

struct TypedPattern {
    span: Span;
    kind: TypedPatternKind;
}

enum TypedPatternKind {
    Invalid,
    Null,
    Case(which: CaseSymbol, bindings: BoundName[]),
    Type(symbol: TypeSymbol, name: BoundName?),             // l'objet est-il de cette classe, ou de l'une de ses héritières ?
    Value(value: Value),
    Range(first: int, last: int),                           // compris tous les deux ; pour des caractères, leurs codes
    OneOf(patterns: TypedPattern[]),                        // après « is » : aucun ne nomme rien
}

struct BoundName {
    span: Span;
    variable: Variable?;        // null pour « _ »
}

// Ce motif nomme-t-il une donnée, ou l'objet ?
method(bool) givesNames(p: TypedPattern) {
    return match (p.kind) {
        Case(_, bindings) => bindings.any(b => b.variable != null);
        Type(_, name) => name?.variable != null;
        else => false;
    };
}

// Reconnaît-il null ?
method(bool) takesNull(p: TypedPattern) {
    return match (p.kind) { Null => true; OneOf(patterns) => patterns.any(one => takesNull(one)); else => false; };
}

// --- Programme ----------------------------------------------------------------------

class TypedMethod {
    let symbol: MethodSymbol;
    let params: Variable[];
    let body: TypedBlock;
}

class TypedType {
    let symbol: TypeSymbol;
    let defaults: Value?[] = [];        // valeurs par défaut, dans l'ordre des champs
    let constructors: TypedMethod[] = [];
    let methods: TypedMethod[] = [];
}

class TypedProgram {
    var fixedTypes: Type[] = [];        // tous les types int[3], même inutilisés
    let constants: ConstantSymbol[];
    let statics: ConstantSymbol[];      // les champs « static var », du premier déclaré au dernier
    let types: TypedType[] = [];
    let methods: TypedMethod[] = [];
    let foreign: MethodSymbol[] = [];   // les fonctions et les constantes des blocs « extern »
    let tests: TypedMethod[] = [];      // seulement traduits par « gallop test »
    let templates: TypedType[] = [];    // les types génériques, avec des T : pour les éditeurs, et pour « gallop types »
    let openMethods: TypedMethod[] = [];    // de même pour les méthodes génériques
}
