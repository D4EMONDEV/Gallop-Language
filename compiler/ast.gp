// L'arbre syntaxique d'un fichier, construit par parser.gp.
import source;

// Un nom écrit dans le programme, et l'endroit où il l'est.
struct Name {
    text: string;
    span: Span;
}

// --- Types --------------------------------------------------------------------------

class TypeRef {
    let span: Span;
    let shape: Shape;
    let isNullable: bool = false;
}

// Un type sans son « ? » éventuel.
enum Shape {
    Named(name: string),
    List(element: TypeRef),
    Map(value: TypeRef, key: TypeRef),
    Function(params: TypeRef[], result: TypeRef),
}

// --- Expressions --------------------------------------------------------------------

class Expr {
    let span: Span;
    let kind: ExprKind;
}

enum ExprKind {
    Integer(value: int), Decimal(value: double), Boolean(value: bool), Character(code: int), Text(value: string),
    Null, This,
    Insert(parts: Expr[]),                                  // "a${x}b"
    Variable(name: string),
    Field(base: Expr, name: Name),
    Call(receiver: Expr?, name: Name, args: Expr[]),
    Apply(callee: Expr, args: Expr[]),                      // f(1)(2), actions[0]()
    List(elements: Expr[]),
    Map(keys: Expr[], values: Expr[]),
    Index(base: Expr, index: Expr),
    Object(name: Name, fields: FieldValue[]),
    Match(choice: Choice),
    If(condition: Expr, first: Expr, second: Expr),         // if (condition) a else b
    Lambda(params: Param[], body: Expr),                    // x => valeur
    LambdaBlock(params: Param[], body: Block),              // x => { ... }
    Unary(op: Op, operand: Expr),
    Binary(op: Op, left: Expr, right: Expr),
    Unwrap(operand: Expr),                                  // x!
    Convert(target: Name, value: Expr),                     // int(x)
}

enum Op {
    Add, Subtract, Multiply, Divide, Modulo,
    Equal, NotEqual, Less, LessEqual, Greater, GreaterEqual,
    And, Or, Negate, Not,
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
    let arms: Arm[] = [];
}

class Arm {
    let span: Span;
    let isElse: bool;
    let patterns: Pattern[];
    let body: Stmt?;    // l'un ou l'autre, selon que le match est une instruction ou une valeur
    let value: Expr?;
}

struct Pattern {
    span: Span;
    kind: PatternKind;
}

enum PatternKind {
    Null,
    Case(owner: string?, name: string, bindings: Name[]?),  // owner : l'enum, s'il est écrit
    Value(value: Expr),
}

// --- Instructions -------------------------------------------------------------------

class Block {
    let statements: Stmt[] = [];
    var close: Span;    // accolade fermante
}

class Stmt {
    let span: Span;
    let kind: StmtKind;
}

enum StmtKind {
    Let(name: Name, binding: Binding, type: TypeRef?, value: Expr?),
    Assign(target: Expr, op: Op?, value: Expr),             // op : null pour « = »
    Evaluate(value: Expr),
    Nested(block: Block),
    If(condition: Expr, body: Block, otherwise: Stmt?),
    While(condition: Expr, body: Block),
    For(first: Stmt?, condition: Expr?, step: Stmt?, body: Block),
    ForEach(name: Name, second: Name?, values: Expr, body: Block),
    Match(choice: Choice),
    Return(value: Expr?),
    Break, Continue,
}

enum Binding { Let, Var, WeakLet, WeakVar } // WeakLet est refusé plus tard, avec un message clair

// --- Déclarations -------------------------------------------------------------------

class Method {
    let name: Name;
    let isConstructor: bool;
    let isPrivate: bool;
    let result: TypeRef;
    let params: Param[];
    let body: Block;
}

struct Field {
    name: Name;
    binding: Binding;
    type: TypeRef;
    value: Expr?;
}

struct EnumCase {
    name: Name;
    fields: Field[];
}

enum DeclKind { Class, Struct, Enum }

class TypeDecl {
    let name: Name;
    let kind: DeclKind;
    let isPrivate: bool;
    let cases: EnumCase[] = [];
    let fields: Field[] = [];
    let constructors: Method[] = [];
    let methods: Method[] = [];
}

class Program {
    let imports: Name[] = [];
    let types: TypeDecl[] = [];
    let methods: Method[] = [];
}

// --- Textes ---------------------------------------------------------------------------

method(string) bindingText(binding: Binding) {
    return match (binding) { Let => "let"; Var => "var"; WeakLet => "weak let"; WeakVar => "weak var"; };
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
    };
}
