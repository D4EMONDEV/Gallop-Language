// Arbre syntaxique abstrait.
//
// Le parser construit l'arbre ; l'analyse sémantique (sema.c) l'annote sur place :
// types, variables résolues, surcharges choisies, conversions implicites.
// Le générateur de code ne lit que l'arbre annoté et ne prend aucune décision
// de typage : on peut donc remplacer ce générateur sans toucher au reste.
#ifndef GALLOP_AST_H
#define GALLOP_AST_H

#include "common.h"

typedef struct Expr Expr;
typedef struct Stmt Stmt;
typedef struct Method Method;
typedef struct TypeDecl TypeDecl;
typedef struct EnumCase EnumCase;
typedef struct Match Match;
typedef struct Lambda Lambda;
typedef struct Module Module;

// --- Types ---------------------------------------------------------------------

typedef enum {
    TY_ERROR, // type d'une expression déjà signalée comme fausse
    TY_VOID,
    TY_NULL, // type du littéral null
    TY_BOOL,
    TY_CHAR,   // un caractère Unicode
    TY_INT,    // entier signé 64 bits
    TY_FLOAT,  // IEEE 754 32 bits
    TY_DOUBLE, // IEEE 754 64 bits
    TY_STRING,
    TY_STRUCT,
    TY_CLASS,
    TY_ENUM,
    TY_ARRAY,    // T[], extensible et partagé
    TY_MAP,      // T[K], dictionnaire partagé, dans l'ordre d'ajout
    TY_FUNC,     // (A, B) => R, une fonction rangée dans une valeur
    TY_NULLABLE, // T?, un T ou null
    TY_UNTYPED,  // littéral [] ou [null] : son type vient du contexte
    TY_LAMBDA,   // x => ... dont les types viennent du contexte
} TypeKind;

// Chaque type existe en un seul exemplaire : l'égalité est celle des pointeurs.
typedef struct Type {
    TypeKind kind;
    TypeDecl *decl;     // struct, classes et enums
    struct Type *elem;  // ARRAY, MAP : type des éléments ; NULLABLE : le T de T? ; FUNC : type renvoyé
    struct Type *key;   // MAP : type des clés
    struct Type *array; // type T[] de ce type T, créé à la demande
    struct Type *opt;   // type T? de ce type T, créé à la demande
    int id;             // ARRAY, MAP : voir codegen.c
    VEC(struct Type *) params; // FUNC
} Type;

// Type tel qu'écrit dans le source, avant résolution.
typedef struct TypeRef {
    Span span;
    TypeKind builtin; // TY_ERROR si c'est un nom de struct ou de classe
    const char *name;
    bool nullable;
    struct TypeRef *elem; // tableau, dictionnaire : type des éléments, sinon NULL
    struct TypeRef *key;  // dictionnaire : type des clés, sinon NULL
    struct TypeRef *ret;  // fonction : type renvoyé, sinon NULL
    VEC(struct TypeRef) params; // fonction
} TypeRef;

// --- Expressions ------------------------------------------------------------------

typedef enum {
    EX_INT, EX_FLOAT, EX_BOOL, EX_CHAR, EX_STRING, EX_NULL,
    EX_INTERP,  // "a${x}b", concaténation, conversion en string
    EX_NAME,    // nom non résolu ; remplacé par EX_LOCAL ou EX_FIELD
    EX_LOCAL, EX_THIS,
    EX_FIELD,   // base.champ
    EX_LENGTH,  // x.length d'une chaîne, d'un tableau ou d'un dictionnaire
    EX_ARRAY,   // [a, b, c]
    EX_MAP,     // [clé: valeur, ...]
    EX_INDEX,   // tableau[indice], dictionnaire[clé]
    EX_CALL,    // appel d'une méthode par son nom
    EX_APPLY,   // appel d'une fonction rangée dans une valeur : f(x), objet.action(x)
    EX_LAMBDA,  // x => ..., ou méthode désignée par son nom sans parenthèses
    EX_OBJECT,  // Type { champ: valeur }
    EX_CASE,    // Enum.Cas ou Enum.Cas(valeurs)
    EX_MATCH,   // match qui produit une valeur
    EX_IF,      // if (condition) valeur else valeur
    EX_UNARY, EX_BINARY,
    EX_UNWRAP,  // x! : T? -> T, vérifié à l'exécution
    EX_CONVERT, // conversion, écrite int(x) ou insérée par sema
} ExprKind;

typedef enum {
    OP_NONE,
    OP_ADD, OP_SUB, OP_MUL, OP_DIV, OP_MOD,
    OP_EQ, OP_NE, OP_LT, OP_LE, OP_GT, OP_GE,
    OP_AND, OP_OR,
    OP_NEG, OP_NOT,
} Op;

typedef enum {
    BUILTIN_NONE,
    BUILTIN_PRINTF, BUILTIN_PRINTLN, BUILTIN_EPRINTF, BUILTIN_EPRINTLN, BUILTIN_READLINE,
    // Fichiers et système.
    BUILTIN_READ_FILE, BUILTIN_READ_LINES, BUILTIN_WRITE_FILE, BUILTIN_APPEND_FILE, BUILTIN_FILE_EXISTS,
    BUILTIN_DELETE_FILE, BUILTIN_DELETE_FOLDER, BUILTIN_CREATE_TEMP_FOLDER, BUILTIN_GET_ENV, BUILTIN_RUN_PROGRAM,
    // Méthodes des tableaux.
    BUILTIN_PUSH, BUILTIN_POP, BUILTIN_COPY, BUILTIN_INSERT, BUILTIN_REMOVE_AT, BUILTIN_REVERSE, BUILTIN_SLICE,
    BUILTIN_ARRAY_INDEX_OF, BUILTIN_ARRAY_CONTAINS, BUILTIN_JOIN, BUILTIN_SORT,
    // Méthodes des tableaux dont l'argument est une EX_LAMBDA.
    BUILTIN_SORT_BY, BUILTIN_FIND, BUILTIN_FILTER, BUILTIN_MAP_EACH, BUILTIN_ANY, BUILTIN_ALL,
    // Méthodes des dictionnaires.
    BUILTIN_MAP_CONTAINS, BUILTIN_MAP_GET, BUILTIN_MAP_REMOVE, BUILTIN_MAP_KEYS, BUILTIN_MAP_VALUES,
    BUILTIN_MAP_COPY,
    // Méthodes des chaînes.
    BUILTIN_SUBSTRING, BUILTIN_INDEX_OF, BUILTIN_CONTAINS, BUILTIN_STARTS_WITH, BUILTIN_ENDS_WITH,
    BUILTIN_SPLIT, BUILTIN_TRIM, BUILTIN_TO_INT, BUILTIN_TO_DOUBLE,
} Builtin;

typedef VEC(Expr *) ExprList;

typedef struct Local {
    const char *name;
    Span span;
    Type *type;
    bool is_var, is_param, is_weak;
    bool is_binding; // nom donné par un motif de match : emprunté à la valeur examinée
    int id; // voir codegen.c
    Lambda *owner; // fonction x => ... qui la déclare, ou NULL
    bool is_boxed; // « var » utilisée par une fonction x => ... : partagée, elle vit dans le tas
    bool written_by_lambda; // une fonction x => ... peut la modifier à n'importe quel appel
    // État de l'analyse de flux (sema) :
    bool nonnull;     // variable T? dont on sait ici qu'elle n'est pas null
    int assign_count;
} Local;

typedef struct Field {
    const char *name;
    Span span;
    TypeRef type_ref;
    Type *type;
    bool is_var, is_weak;
    Expr *init; // valeur par défaut, ou NULL
    int index;
    TypeDecl *owner;
} Field;

typedef struct {
    const char *name;
    Span span;
    Expr *value;
    Field *field;
} FieldInit;

struct Expr {
    ExprKind kind;
    Span span;
    Type *type;
    union {
        int64_t ival; // INT, CHAR
        double fval;
        bool bval;
        struct { const char *text; int len; } str;
        ExprList parts;  // INTERP : chaînes et expressions affichables
        ExprList elems;  // ARRAY
        struct { Expr *base, *index; } index;
        struct { ExprList keys, values; } map;
        struct { Expr *callee; ExprList args; } apply;
        Lambda *lambda;
        struct { EnumCase *which; ExprList args; } case_;
        struct { Match *match; ExprList values; } match; // une valeur par cas du match
        struct { Expr *test; ExprList values; } cond; // IF : toujours deux valeurs
        const char *name;
        Local *local;
        struct { Expr *base; const char *name; Span name_span; Field *field; } field;
        struct {
            Expr *receiver; // NULL pour une méthode globale
            const char *name;
            Span name_span;
            ExprList args;
            Method *method;
            Builtin builtin;
        } call;
        struct { const char *name; Span name_span; VEC(FieldInit) fields; TypeDecl *decl; } object;
        struct { Op op; Expr *lhs, *rhs; } bin; // UNARY n'utilise que lhs
        struct { Expr *value; TypeRef target; bool implicit; } conv; // implicit : ajoutée par sema
        Expr *operand; // UNWRAP, LENGTH
    };
};

// --- Match -------------------------------------------------------------------------------

typedef enum { PAT_CASE, PAT_LITERAL, PAT_NULL } PatternKind;

typedef struct {
    const char *name;
    Span span;
    Local *local; // NULL pour « _ »
} Binding;

typedef struct {
    PatternKind kind;
    Span span;
    const char *enum_name, *name; // CASE ; enum_name est NULL si seul le cas est écrit
    bool has_bindings;
    VEC(Binding) bindings;
    EnumCase *which;
    Expr *literal; // LITERAL
} Pattern;

typedef struct {
    Span span;
    bool is_else;
    VEC(Pattern) patterns;
    Stmt *body; // NULL si le match produit une valeur
} Arm;

struct Match {
    Span span;
    Expr *value;
    VEC(Arm) arms;
};

// --- Instructions --------------------------------------------------------------------

typedef enum {
    ST_LET, ST_ASSIGN, ST_EXPR, ST_BLOCK, ST_IF, ST_WHILE, ST_FOR, ST_FOREACH, ST_MATCH,
    ST_RETURN, ST_BREAK, ST_CONTINUE,
} StmtKind;

typedef struct {
    VEC(Stmt *) stmts;
    Span close; // accolade fermante
} Block;

struct Stmt {
    StmtKind kind;
    Span span;
    bool ends; // sema : l'exécution ne continue jamais après cette instruction
    union {
        struct {
            const char *name;
            Span name_span;
            bool is_var, is_weak, has_type;
            TypeRef type_ref;
            Expr *init;
            Local *local;
        } let;
        struct { Expr *target; Op op; Expr *value; } assign; // OP_NONE pour '='
        Expr *expr; // EXPR ; RETURN (éventuellement NULL)
        Block block;
        Match *match;
        struct { Expr *cond; Block then; Stmt *otherwise; } if_; // BLOCK, IF ou NULL
        struct { Stmt *init; Expr *cond; Stmt *step; Block body; } loop; // WHILE et FOR
        struct {
            const char *name, *value_name; // value_name : for (let clé, valeur in ...), sinon NULL
            Span name_span, value_span;
            Expr *array;
            Block body;
            Local *local, *value_local;
        } each;
    };
};

// --- Déclarations -----------------------------------------------------------------------

typedef struct {
    const char *name;
    Span span;
    TypeRef type_ref;
    Local *local;
    bool is_typed; // faux seulement pour un paramètre de x => ... écrit sans type
    Type *type;    // sema : paramètre typé d'une fonction x => ...
} Param;

// (a, b) => corps. Sema traduit aussi vers cette forme une méthode désignée par son nom :
// estPair devient x => estPair(x), et joueur.carte devient () => objet.carte(), où
// `bound` est l'objet, évalué une seule fois.
struct Lambda {
    VEC(Param) params;
    bool is_block;
    Expr *body;  // si le corps est une expression
    Block block; // si le corps est entre accolades
    int id;
    // Rempli par sema :
    Lambda *outer;           // fonction x => ... englobante, ou NULL
    Type *ret;               // NULL tant que le contexte ne l'a pas donné
    bool is_checked;         // le corps a été analysé
    VEC(Expr **) returns;    // valeurs renvoyées
    bool may_fall;           // peut se terminer sans renvoyer de valeur
    VEC(Local *) captures;   // variables extérieures utilisées
    bool uses_this;
    Local *bound;
    Expr *bound_value;
    const char *method_name; // méthode désignée par son nom, sinon NULL
    TypeDecl *method_owner;  // classe où la chercher, ou NULL pour une méthode globale
    VEC(Local *) scope;      // variables visibles, pour analyser le corps plus tard
    bool *nonnull;           // celles dont on savait qu'elles n'étaient pas null
};

struct Method {
    const char *name;
    Span span;
    TypeRef ret_ref;
    Type *ret;
    VEC(Param) params;
    Block body;
    TypeDecl *owner; // classe, ou NULL pour une méthode globale
    bool is_constructor; // porte alors le nom de sa classe
    int id;
    Module *module;      // fichier qui la déclare ; NULL dans une classe
    bool is_private;     // invisible des autres fichiers, comme tout « main »
};

// Cas d'un enum. Ses données éventuelles sont décrites comme des champs.
struct EnumCase {
    const char *name;
    Span span;
    TypeDecl *owner;
    int index;
    VEC(Field *) fields;
};

struct TypeDecl {
    const char *name;
    Span span;
    bool is_class, is_enum; // ni l'un ni l'autre : struct
    VEC(EnumCase *) cases;
    bool has_data;          // enum dont au moins un cas transporte des données
    VEC(Field *) fields;
    VEC(Method *) methods;
    VEC(Method *) constructors;
    Type type;
    int id;
    int visit; // sema : détection des struct récursives
    bool has_refs; // contient, même indirectement, une référence comptée
    Module *module;    // fichier qui le déclare
    bool is_private;   // invisible des autres fichiers
    const char *label; // sema : nom affiché, avec le fichier si deux types portent le même
};

typedef struct {
    const char *name; // outils.texte
    Span span;
    Module *module;
} Import;

// Un fichier du programme.
struct Module {
    const char *name, *file; // outils.texte, outils/texte.gp : à partir du dossier du fichier principal
    Source *src;
    VEC(Import) imports;
    // Sema : déclarations utilisables dans ce fichier, les siennes et celles qu'il importe.
    VEC(TypeDecl *) types;
    VEC(Method *) methods;
};

typedef struct {
    VEC(Module *) modules; // le premier est le fichier donné à gallop
    VEC(TypeDecl *) types; // sema : les struct sont triées par dépendance
    VEC(Method *) methods;
    VEC(Type *) maps;   // tous les types T[K] utilisés
    VEC(Type *) funcs;  // tous les types (A) => R utilisés
    Method *main;
} Program;

#endif
