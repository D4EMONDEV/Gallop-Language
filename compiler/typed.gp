// L'arbre typé, construit par checker.gp et statements.gp : chaque nom y est relié à ce qu'il désigne, chaque
// valeur a son type, et les conversions sont écrites. C'est tout ce dont la génération de C a besoin.
import ast;
import source;
import type;

// --- Valeurs ------------------------------------------------------------------------

// Une expression. Elle change encore après sa création, quand le contexte fixe son type :
// le 1 de « let x: double = 1; » devient un décimal.
class Value {
    let span: Span;
    var type: Type;
    var kind: ValueKind;
}

enum ValueKind {
    Invalid,                                                // déjà signalée
    Integer(value: int), Decimal(value: double), Boolean(value: bool), Character(code: int), Text(value: string),
    Null, This,
    Insert(parts: Value[]),                                 // "a${x}b", mais aussi a + b
    Local(variable: Variable),
    Field(base: Value, field: FieldSymbol),
    Length(base: Value),
    Call(receiver: Value?, target: MethodSymbol, args: Value[]),
    Builtin(receiver: Value?, name: string, args: Value[]), // println(x), liste.push(x)
    Apply(callee: Value, args: Value[]),                    // appel d'une fonction rangée dans une valeur
    List(elements: Value[]),
    Map(keys: Value[], values: Value[]),
    Index(base: Value, index: Value),
    Object(symbol: TypeSymbol, fields: GivenField[]),
    Case(which: CaseSymbol, args: Value[]),
    Match(choice: TypedChoice),
    If(condition: Value, values: Value[]),                  // toujours deux valeurs
    Lambda(lambda: Lambda),
    Unary(op: Op, operand: Value),
    Binary(op: Op, left: Value, right: Value),
    Unwrap(operand: Value),
    Convert(value: Value),                                  // écrite dans le programme : int(x)
    Adapt(value: Value),                                    // ajoutée ici : int vers double, T vers T?
}

struct GivenField {
    name: Name;
    field: FieldSymbol?;    // null si le type n'a pas ce champ
    value: Value;
}

method(Value) newValue(span: Span, type: Type, kind: ValueKind) {
    return Value { span: span, type: type, kind: kind };
}

// --- Variables ----------------------------------------------------------------------

class Variable {
    let name: string;
    let span: Span;
    let type: Type;
    weak var owner: Lambda?;            // fonction x => ... qui la déclare
    var isVar: bool = false;
    var isWeak: bool = false;
    var isParam: bool = false;
    var isBinding: bool = false;        // nommée par un motif de match
    var isShared: bool = false;         // « var » utilisée par une fonction x => ... : les deux la voient changer
    var writtenByLambda: bool = false;  // une fonction x => ... peut la modifier à n'importe quel appel
    var number: int = 0;                // voir c_names.gp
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
    let owner: TypeSymbol? = null;          // son type, ou null pour une méthode globale
    let candidates: MethodSymbol[] = [];    // ses surcharges
    var bound: Variable? = null;
    var boundValue: Value? = null;

    // Le résultat.
    var variables: Variable[] = [];         // les paramètres
    var value: Value? = null;               // l'un ou l'autre, comme body et block
    var statements: TypedBlock? = null;
    var captures: Variable[] = [];          // variables extérieures utilisées
    var usesThis: bool = false;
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
    ForEach(variable: Variable, second: Variable?, values: Value, body: TypedBlock),
    Match(choice: TypedChoice),
    Return(value: Value?),
    Break, Continue,
}

class TypedChoice {
    let span: Span;
    let value: Value;
    let arms: TypedArm[] = [];
    let values: Value[] = [];   // une par cas, si le match produit une valeur
    var ends: bool = true;
}

class TypedArm {
    let span: Span;
    let isElse: bool;
    let patterns: TypedPattern[];
    let body: TypedStmt?;       // null si le match produit une valeur
}

struct TypedPattern {
    span: Span;
    kind: TypedPatternKind;
}

enum TypedPatternKind {
    Invalid,
    Null,
    Case(which: CaseSymbol, bindings: BoundName[]),
    Value(value: Value),
}

struct BoundName {
    span: Span;
    variable: Variable?;        // null pour « _ »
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
    let types: TypedType[] = [];
    let methods: TypedMethod[] = [];
}
