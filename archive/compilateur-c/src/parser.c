#include "parser.h"

#include <string.h>

enum { MAX_DEPTH = 400 }; // imbrication maximale, protège la pile du compilateur

typedef struct {
    Token *toks;
    int pos;
    int depth;
    // Après une erreur, plus rien n'est consommé ni signalé jusqu'à la
    // resynchronisation, pour éviter une cascade de messages sans intérêt.
    bool panic;
    int error_pos; // jeton de la dernière erreur : jamais deux messages au même endroit
} Parser;

static Expr *parse_expr(Parser *p);
static Stmt *parse_stmt(Parser *p);
static Block parse_block(Parser *p);
static Match *parse_match(Parser *p, ExprList *values);
static Expr *parse_if_value(Parser *p);
static Expr *parse_condition(Parser *p, const char *keyword);
static void sync_stmt(Parser *p);
static bool at_declaration(Parser *p);

// Après une erreur, avance jusqu'après l'accolade qui ferme celle déjà ouverte.
static void skip_braces(Parser *p);

// --- Jetons ------------------------------------------------------------------------

static Token *cur(Parser *p) { return &p->toks[p->pos]; }
static Token *prev(Parser *p) { return &p->toks[p->pos ? p->pos - 1 : 0]; }
static bool at(Parser *p, TokenKind k) { return cur(p)->kind == k; }

static Token *advance(Parser *p) {
    Token *t = cur(p);
    if (t->kind != TOK_EOF) p->pos++;
    return t;
}

static bool accept(Parser *p, TokenKind k) {
    if (!at(p, k)) return false;
    advance(p);
    return true;
}

#define error(p, span, ...)                                                    \
    do {                                                                       \
        if (!(p)->panic && (p)->pos != (p)->error_pos)                         \
            diag_error(span, __VA_ARGS__);                                     \
        (p)->panic = true;                                                     \
        (p)->error_pos = (p)->pos;                                             \
    } while (0)

static bool reserved(Parser *p) {
    if (!at(p, TOK_RESERVED)) return false;
    error(p, cur(p)->span, "« %s » est réservé pour une future version de Gallop", cur(p)->text);
    return true;
}

static bool expect(Parser *p, TokenKind k, const char *context) {
    if (p->panic) return false;
    if (accept(p, k)) return true;
    if (reserved(p)) return false;
    Span s = cur(p)->span;
    if (k == TOK_SEMICOLON || at(p, TOK_EOF)) { // pointe juste après ce qui précède
        Span q = prev(p)->span;
        s = (Span){q.src, q.pos + q.len, 1};
    }
    error(p, s, "%s attendu %s", token_name(k), context);
    return false;
}

static const char *expect_name(Parser *p, const char *context, Span *span) {
    *span = cur(p)->span;
    if (p->panic) return "?";
    if (at(p, TOK_IDENT)) return advance(p)->text;
    if (reserved(p)) return "?";
    if (cur(p)->text && !at(p, TOK_STR_TEXT)) {
        error(p, *span, "« %s » est un mot-clé et ne peut pas servir de nom", cur(p)->text);
        if (p->toks[p->pos + 1].kind != TOK_IDENT) advance(p); // pas une vraie déclaration
    } else
        error(p, *span, *context == 'd' ? "nom %s attendu" : "nom attendu %s", context);
    return "?";
}

static bool enter(Parser *p) {
    if (++p->depth <= MAX_DEPTH) return true;
    error(p, cur(p)->span, "code trop profondément imbriqué");
    return false;
}

static void leave(Parser *p) { p->depth--; }

static Expr *new_expr(ExprKind kind, Span span) {
    Expr *e = NEW(Expr);
    e->kind = kind;
    e->span = span;
    return e;
}

static Stmt *new_stmt(StmtKind kind, Span span) {
    Stmt *s = NEW(Stmt);
    s->kind = kind;
    s->span = span;
    return s;
}

// --- Types ---------------------------------------------------------------------------

static TypeKind builtin_type(TokenKind k) {
    switch (k) {
    case TOK_KW_INT: return TY_INT;
    case TOK_KW_FLOAT: return TY_FLOAT;
    case TOK_KW_DOUBLE: return TY_DOUBLE;
    case TOK_KW_BOOL: return TY_BOOL;
    case TOK_KW_CHAR: return TY_CHAR;
    case TOK_KW_STRING: return TY_STRING;
    case TOK_KW_VOID: return TY_VOID;
    default: return TY_ERROR;
    }
}

static TypeRef parse_type(Parser *p);

// (int, string) => bool, ou un type entre parenthèses (*is_group) : ((int) => bool)[].
static TypeRef parse_paren_type(Parser *p, bool *is_group) {
    TypeRef t = {.span = advance(p)->span, .name = "?"};
    while (!at(p, TOK_RPAREN) && !p->panic) {
        if (at(p, TOK_IDENT) && p->toks[p->pos + 1].kind == TOK_COLON)
            error(p, cur(p)->span, "les paramètres d'un type de fonction n'ont pas de nom : (int, string) => bool");
        TypeRef param = parse_type(p);
        vec_push(&t.params, param);
        if (!accept(p, TOK_COMMA)) break;
    }
    expect(p, TOK_RPAREN, "pour fermer la parenthèse");
    *is_group = t.params.len == 1 && !at(p, TOK_ARROW);
    if (*is_group) {
        t.params.data[0].span = span_join(t.span, prev(p)->span);
        return t.params.data[0];
    }
    expect(p, TOK_ARROW, "dans un type de fonction : (int) => bool");
    t.ret = NEW(TypeRef);
    *t.ret = parse_type(p);
    t.span = span_join(t.span, prev(p)->span);
    return t;
}

static TypeRef parse_type(Parser *p) {
    TypeRef t = {.span = cur(p)->span, .builtin = builtin_type(cur(p)->kind), .name = "?"};
    if (p->panic) return t;
    if (at(p, TOK_LPAREN)) {
        bool is_group = false;
        if (enter(p)) t = parse_paren_type(p, &is_group);
        leave(p);
        if (!is_group) return t; // (int) => bool? renvoie un bool? : le « ? » a déjà été lu
    } else if (t.builtin != TY_ERROR || at(p, TOK_IDENT)) t.name = advance(p)->text;
    else if (!reserved(p)) error(p, t.span, "type attendu");
    while (!p->panic) {
        if (at(p, TOK_QUESTION)) {
            if (t.nullable) error(p, cur(p)->span, "ce type accepte déjà null : un seul « ? » suffit");
            advance(p);
            t.nullable = true;
        } else if (accept(p, TOK_LBRACKET)) {
            if (at(p, TOK_INT))
                error(p, cur(p)->span, "les tableaux de taille fixe n'existent pas encore ; écrivez « [] »");
            TypeRef *elem = NEW(TypeRef), *key = NULL;
            *elem = t;
            if (!at(p, TOK_RBRACKET) && !p->panic) { // valeur[clé]
                key = NEW(TypeRef);
                if (enter(p)) *key = parse_type(p);
                leave(p);
            }
            expect(p, TOK_RBRACKET, key ? "après le type des clés : valeur[clé]" : "dans un type de tableau : type[]");
            t = (TypeRef){.span = t.span, .name = t.name, .elem = elem, .key = key};
        } else break;
        t.span = span_join(t.span, prev(p)->span);
    }
    if (at(p, TOK_ARROW)) error(p, cur(p)->span, "un type de fonction s'écrit avec des parenthèses : (int) => bool");
    return t;
}

// --- Expressions ------------------------------------------------------------------------

static Expr *parse_string(Parser *p) {
    Span begin = advance(p)->span;
    Expr *e = new_expr(EX_INTERP, begin);
    while (!p->panic) {
        Token *t = cur(p);
        if (t->kind == TOK_STR_TEXT) {
            Expr *s = new_expr(EX_STRING, t->span);
            s->str.text = t->text;
            s->str.len = t->text_len;
            vec_push(&e->parts, s);
            advance(p);
        } else if (t->kind == TOK_INTERP_BEGIN) {
            advance(p);
            if (at(p, TOK_INTERP_END)) {
                error(p, span_join(t->span, cur(p)->span), "interpolation vide");
                break;
            }
            vec_push(&e->parts, parse_expr(p));
            expect(p, TOK_INTERP_END, "pour fermer l'interpolation");
        } else {
            expect(p, TOK_STR_END, "");
            break;
        }
    }
    e->span = span_join(begin, prev(p)->span);
    // Une chaîne sans interpolation est un simple littéral.
    if (e->parts.len == 0) {
        e->kind = EX_STRING;
        e->str.text = "";
        e->str.len = 0;
    } else if (e->parts.len == 1 && e->parts.data[0]->kind == EX_STRING) {
        Span span = e->span;
        *e = *e->parts.data[0];
        e->span = span;
    }
    return e;
}

// Expressions séparées par des virgules, jusqu'à `end` non compris.
static ExprList parse_list(Parser *p, TokenKind end) {
    ExprList list = {0};
    while (!at(p, end) && !p->panic) {
        vec_push(&list, parse_expr(p));
        if (!accept(p, TOK_COMMA)) break;
    }
    return list;
}

static ExprList parse_args(Parser *p) {
    expect(p, TOK_LPAREN, "avant les arguments");
    ExprList args = parse_list(p, TOK_RPAREN);
    expect(p, TOK_RPAREN, "après les arguments");
    return args;
}

static Expr *parse_object(Parser *p, Token *name) {
    Expr *e = new_expr(EX_OBJECT, name->span);
    e->object.name = name->text;
    e->object.name_span = name->span;
    expect(p, TOK_LBRACE, "");
    while (!at(p, TOK_RBRACE) && !p->panic) {
        FieldInit f = {0};
        f.name = expect_name(p, "de champ", &f.span);
        expect(p, TOK_COLON, "après le nom du champ");
        f.value = parse_expr(p);
        vec_push(&e->object.fields, f);
        if (!accept(p, TOK_COMMA)) break;
    }
    expect(p, TOK_RBRACE, "ou « , » après la valeur du champ");
    e->span = span_join(name->span, prev(p)->span);
    return e;
}

// [a, b] est un tableau, [clé: valeur] un dictionnaire ; [] dépend du type attendu.
static Expr *parse_array_or_map(Parser *p, Span open) {
    ExprList first = {0}, values = {0};
    bool is_map = false;
    while (!at(p, TOK_RBRACKET) && !p->panic) {
        vec_push(&first, parse_expr(p));
        if (first.len == 1) is_map = accept(p, TOK_COLON);
        else if (is_map) expect(p, TOK_COLON, "après la clé : [clé: valeur, ...]");
        if (is_map) vec_push(&values, parse_expr(p));
        if (!accept(p, TOK_COMMA)) break;
    }
    expect(p, TOK_RBRACKET, is_map ? "ou « , » après une valeur du dictionnaire" : "ou « , » après un élément du tableau");
    Expr *e = new_expr(is_map ? EX_MAP : EX_ARRAY, span_join(open, prev(p)->span));
    if (is_map) {
        e->map.keys = first;
        e->map.values = values;
    } else {
        e->elems = first;
    }
    return e;
}

static Expr *parse_primary(Parser *p) {
    Token *t = cur(p);
    Expr *e;
    switch (t->kind) {
    case TOK_INT:
        advance(p);
        e = new_expr(EX_INT, t->span);
        if (t->ival > INT64_MAX)
            error(p, t->span, "entier trop grand pour le type int (64 bits)");
        e->ival = (int64_t)t->ival;
        return e;
    case TOK_FLOAT:
        advance(p);
        e = new_expr(EX_FLOAT, t->span);
        e->fval = t->fval;
        return e;
    case TOK_CHAR:
        advance(p);
        e = new_expr(EX_CHAR, t->span);
        e->ival = (int64_t)t->ival;
        return e;
    case TOK_TRUE: case TOK_FALSE:
        advance(p);
        e = new_expr(EX_BOOL, t->span);
        e->bval = t->kind == TOK_TRUE;
        return e;
    case TOK_NULL: advance(p); return new_expr(EX_NULL, t->span);
    case TOK_THIS: advance(p); return new_expr(EX_THIS, t->span);
    case TOK_STR_BEGIN: return parse_string(p);
    case TOK_MATCH: {
        ExprList values = {0};
        e = new_expr(EX_MATCH, t->span);
        e->match.match = parse_match(p, &values);
        e->match.values = values;
        return e;
    }
    case TOK_LPAREN:
        advance(p);
        e = parse_expr(p);
        expect(p, TOK_RPAREN, "pour fermer la parenthèse");
        e->span = span_join(t->span, prev(p)->span); // les parenthèses comprises
        return e;
    case TOK_LBRACKET:
        advance(p);
        return parse_array_or_map(p, t->span);
    case TOK_IF:
        error(p, t->span, "au milieu d'un calcul, un « if » se met entre parenthèses : 1 + (if (condition) 2 else 3)");
        p->panic = false; // l'intention est claire
        return parse_if_value(p);
    case TOK_IDENT:
        advance(p);
        if (at(p, TOK_LPAREN)) {
            e = new_expr(EX_CALL, t->span);
            e->call.name = t->text;
            e->call.name_span = t->span;
            e->call.args = parse_args(p);
            e->span = span_join(t->span, prev(p)->span);
            return e;
        }
        if (at(p, TOK_LBRACE)) return parse_object(p, t);
        e = new_expr(EX_NAME, t->span);
        e->name = t->text;
        return e;
    default: break;
    }
    if (builtin_type(t->kind) != TY_ERROR) { // conversion : int(x)
        e = new_expr(EX_CONVERT, t->span);
        e->conv.target = (TypeRef){.span = t->span, .builtin = builtin_type(t->kind), .name = t->text};
        advance(p);
        expect(p, TOK_LPAREN, "après le type : une conversion s'écrit type(valeur)");
        e->conv.value = p->panic ? new_expr(EX_NULL, t->span) : parse_expr(p);
        expect(p, TOK_RPAREN, "après la valeur à convertir");
        e->span = span_join(t->span, prev(p)->span);
        return e;
    }
    if (!reserved(p)) error(p, t->span, "expression attendue");
    return new_expr(EX_NULL, t->span);
}

static Expr *parse_postfix(Parser *p) {
    Expr *e = parse_primary(p);
    while (!p->panic) {
        if (accept(p, TOK_DOT)) {
            Span name_span;
            const char *name = expect_name(p, "après « . »", &name_span);
            Expr *n;
            if (at(p, TOK_LPAREN)) {
                n = new_expr(EX_CALL, e->span);
                n->call.receiver = e;
                n->call.name = name;
                n->call.name_span = name_span;
                n->call.args = parse_args(p);
            } else {
                n = new_expr(EX_FIELD, e->span);
                n->field.base = e;
                n->field.name = name;
                n->field.name_span = name_span;
            }
            n->span = span_join(e->span, prev(p)->span);
            e = n;
        } else if (accept(p, TOK_LBRACKET)) {
            Expr *n = new_expr(EX_INDEX, e->span);
            n->index.base = e;
            n->index.index = parse_expr(p);
            expect(p, TOK_RBRACKET, "après l'indice");
            n->span = span_join(e->span, prev(p)->span);
            e = n;
        } else if (at(p, TOK_LPAREN)) { // f(1)(2), actions[0](), action!()
            Expr *n = new_expr(EX_APPLY, e->span);
            n->apply.callee = e;
            n->apply.args = parse_args(p);
            n->span = span_join(e->span, prev(p)->span);
            e = n;
        } else if (at(p, TOK_BANG)) {
            Expr *n = new_expr(EX_UNWRAP, span_join(e->span, advance(p)->span));
            n->operand = e;
            e = n;
        } else break;
    }
    return e;
}

static Expr *parse_unary(Parser *p) {
    Token *t = cur(p);
    if (t->kind != TOK_MINUS && t->kind != TOK_BANG) return parse_postfix(p);
    advance(p);
    if (t->kind == TOK_MINUS && at(p, TOK_INT) && cur(p)->ival <= (uint64_t)INT64_MAX + 1) {
        // -9223372036854775808 n'est valide qu'avec son signe.
        Token *n = advance(p);
        Expr *e = new_expr(EX_INT, span_join(t->span, n->span));
        e->ival = (int64_t)(0 - n->ival);
        return e;
    }
    Expr *e = new_expr(EX_UNARY, t->span);
    e->bin.op = t->kind == TOK_MINUS ? OP_NEG : OP_NOT;
    e->bin.lhs = enter(p) ? parse_unary(p) : new_expr(EX_NULL, t->span);
    leave(p);
    e->span = span_join(t->span, e->bin.lhs->span);
    return e;
}

static int binary_op(TokenKind k, Op *op) { // renvoie la priorité, 0 si aucune
    switch (k) {
    case TOK_OROR: *op = OP_OR; return 1;
    case TOK_ANDAND: *op = OP_AND; return 2;
    case TOK_EQ: *op = OP_EQ; return 3;
    case TOK_NE: *op = OP_NE; return 3;
    case TOK_LT: *op = OP_LT; return 4;
    case TOK_LE: *op = OP_LE; return 4;
    case TOK_GT: *op = OP_GT; return 4;
    case TOK_GE: *op = OP_GE; return 4;
    case TOK_PLUS: *op = OP_ADD; return 5;
    case TOK_MINUS: *op = OP_SUB; return 5;
    case TOK_STAR: *op = OP_MUL; return 6;
    case TOK_SLASH: *op = OP_DIV; return 6;
    case TOK_PERCENT: *op = OP_MOD; return 6;
    default: return 0;
    }
}

static Expr *parse_binary(Parser *p, int min_prec) {
    Expr *lhs = parse_unary(p);
    Op op;
    int prec;
    while (!p->panic && (prec = binary_op(cur(p)->kind, &op)) >= min_prec && prec > 0) {
        advance(p);
        Expr *rhs = parse_binary(p, prec + 1);
        Expr *e = new_expr(EX_BINARY, span_join(lhs->span, rhs->span));
        e->bin.op = op;
        e->bin.lhs = lhs;
        e->bin.rhs = rhs;
        lhs = e;
    }
    return lhs;
}

// nom: type ; le type est facultatif si `typed` est faux.
static Param parse_param(Parser *p, bool typed) {
    Param a = {0};
    if (builtin_type(cur(p)->kind) != TY_ERROR && p->toks[p->pos + 1].kind == TOK_IDENT)
        error(p, cur(p)->span, "un paramètre s'écrit « %s: %s »", p->toks[p->pos + 1].text, cur(p)->text);
    a.name = expect_name(p, "de paramètre", &a.span);
    a.is_typed = typed || at(p, TOK_COLON);
    if (!a.is_typed) return a;
    expect(p, TOK_COLON, "après le nom du paramètre : nom: type");
    a.type_ref = parse_type(p);
    return a;
}

// Une fonction commence ici : x =>, (), (x), (x, ou (x:. Une parenthèse suivie d'un
// nom seul n'en est une que si « => » vient après.
static bool at_lambda(Parser *p) {
    const Token *t = cur(p); // la liste finit par TOK_EOF : on s'arrête au premier jeton inattendu
    if (t->kind == TOK_IDENT) return t[1].kind == TOK_ARROW;
    if (t->kind != TOK_LPAREN) return false;
    if (t[1].kind == TOK_RPAREN) return true;
    if (builtin_type(t[1].kind) != TY_ERROR) return t[2].kind == TOK_IDENT; // (int x) : message utile
    if (t[1].kind != TOK_IDENT) return false;
    return t[2].kind == TOK_COLON || t[2].kind == TOK_COMMA || (t[2].kind == TOK_RPAREN && t[3].kind == TOK_ARROW);
}

static Expr *parse_lambda(Parser *p) { // x => expression, (x: int, y: int) => { ... }
    Expr *e = new_expr(EX_LAMBDA, cur(p)->span);
    Lambda *l = e->lambda = NEW(Lambda);
    if (accept(p, TOK_LPAREN)) {
        while (!at(p, TOK_RPAREN) && !p->panic) {
            Param a = parse_param(p, false);
            vec_push(&l->params, a);
            if (!accept(p, TOK_COMMA)) break;
        }
        expect(p, TOK_RPAREN, "après les paramètres");
    } else {
        Param a = parse_param(p, false);
        vec_push(&l->params, a);
    }
    expect(p, TOK_ARROW, "après les paramètres d'une fonction");
    l->is_block = at(p, TOK_LBRACE);
    if (l->is_block) l->block = parse_block(p);
    else l->body = parse_expr(p);
    e->span = span_join(e->span, prev(p)->span);
    if (!l->is_block && (at(p, TOK_ASSIGN) || at(p, TOK_PLUS_ASSIGN) || at(p, TOK_MINUS_ASSIGN)
                         || at(p, TOK_STAR_ASSIGN) || at(p, TOK_SLASH_ASSIGN) || at(p, TOK_PERCENT_ASSIGN)
                         || at(p, TOK_PLUSPLUS) || at(p, TOK_MINUSMINUS)))
        error(p, cur(p)->span, "dans une fonction, une affectation s'écrit entre accolades : x => { ... }");
    return e;
}

// if (condition) valeur else valeur ; « else if » vient de la deuxième valeur.
static Expr *parse_if_value(Parser *p) {
    Expr *e = new_expr(EX_IF, advance(p)->span);
    e->cond.test = parse_condition(p, "if");
    for (int i = 0; i < 2; i++) {
        if (i) expect(p, TOK_ELSE, "après la première valeur : if (condition) valeur else valeur");
        if (at(p, TOK_LBRACE))
            error(p, cur(p)->span, "ce « if » produit une valeur, sans accolades : if (condition) valeur else valeur");
        vec_push(&e->cond.values, parse_expr(p));
    }
    e->span = span_join(e->span, prev(p)->span);
    return e;
}

static Expr *parse_expr(Parser *p) {
    Expr *e = !enter(p) || p->panic ? new_expr(EX_NULL, cur(p)->span)
            : at(p, TOK_IF) ? parse_if_value(p) : at_lambda(p) ? parse_lambda(p) : parse_binary(p, 1);
    leave(p);
    return e;
}

// --- Instructions --------------------------------------------------------------------------

static Stmt *parse_let(Parser *p) {
    Span start = cur(p)->span;
    Stmt *s = new_stmt(ST_LET, start);
    s->let.is_weak = accept(p, TOK_WEAK);
    if (at(p, TOK_LET) || at(p, TOK_VAR)) s->let.is_var = advance(p)->kind == TOK_VAR;
    else expect(p, TOK_VAR, "après « weak »");
    s->let.name = expect_name(p, "de variable", &s->let.name_span);
    if (accept(p, TOK_COLON)) {
        s->let.has_type = true;
        s->let.type_ref = parse_type(p);
    }
    if (accept(p, TOK_ASSIGN)) s->let.init = parse_expr(p);
    s->span = span_join(start, prev(p)->span);
    return s;
}

// Déclaration, affectation ou appel, sans le « ; » final.
static Stmt *parse_simple(Parser *p) {
    if (at(p, TOK_LET) || at(p, TOK_VAR) || at(p, TOK_WEAK)) return parse_let(p);
    Expr *e = parse_expr(p);
    Op op = OP_NONE;
    bool assign = true, step = false;
    switch (cur(p)->kind) {
    case TOK_ASSIGN: break;
    case TOK_PLUS_ASSIGN: op = OP_ADD; break;
    case TOK_MINUS_ASSIGN: op = OP_SUB; break;
    case TOK_STAR_ASSIGN: op = OP_MUL; break;
    case TOK_SLASH_ASSIGN: op = OP_DIV; break;
    case TOK_PERCENT_ASSIGN: op = OP_MOD; break;
    case TOK_PLUSPLUS: op = OP_ADD; step = true; break;
    case TOK_MINUSMINUS: op = OP_SUB; step = true; break;
    default: assign = false;
    }
    if (!assign || p->panic) {
        Stmt *s = new_stmt(ST_EXPR, e->span);
        s->expr = e;
        return s;
    }
    Token *t = advance(p);
    Stmt *s = new_stmt(ST_ASSIGN, e->span);
    s->assign.target = e;
    s->assign.op = op;
    if (step) { // i++ est une autre écriture de i += 1
        s->assign.value = new_expr(EX_INT, t->span);
        s->assign.value->ival = 1;
    } else {
        s->assign.value = parse_expr(p);
    }
    s->span = span_join(e->span, prev(p)->span);
    return s;
}

static Expr *parse_condition(Parser *p, const char *keyword) {
    expect(p, TOK_LPAREN, arena_printf("après « %s »", keyword));
    Expr *e = parse_expr(p);
    if (at(p, TOK_ASSIGN)) error(p, cur(p)->span, "une comparaison s'écrit « == »");
    expect(p, TOK_RPAREN, "après la condition");
    return e;
}

static Pattern parse_pattern(Parser *p) {
    Pattern pat = {.kind = PAT_LITERAL, .span = cur(p)->span};
    if (accept(p, TOK_NULL)) {
        pat.kind = PAT_NULL;
    } else if (at(p, TOK_IDENT)) {
        pat.kind = PAT_CASE;
        pat.name = advance(p)->text;
        if (accept(p, TOK_DOT)) { // Direction.Nord est accepté aussi
            Span span;
            pat.enum_name = pat.name;
            pat.name = expect_name(p, "de cas", &span);
        }
        if (accept(p, TOK_LPAREN)) {
            pat.has_bindings = true;
            while (!at(p, TOK_RPAREN) && !p->panic) {
                Binding b = {0};
                b.name = expect_name(p, "pour cette donnée du cas", &b.span);
                vec_push(&pat.bindings, b);
                if (!accept(p, TOK_COMMA)) break;
            }
            expect(p, TOK_RPAREN, "après les noms donnés aux données du cas");
        }
    } else if (at(p, TOK_IF)) {
        error(p, pat.span, "un motif est un cas ou une valeur ; une condition se teste après « => »");
    } else {
        pat.literal = parse_unary(p);
    }
    pat.span = span_join(pat.span, prev(p)->span);
    return pat;
}

// Comme instruction (values == NULL), chaque cas contient une instruction ; comme
// expression, une valeur, ajoutée à `values`.
static Match *parse_match(Parser *p, ExprList *values) {
    Match *m = NEW(Match);
    m->span = advance(p)->span;
    m->value = parse_condition(p, "match");
    if (!enter(p) || !expect(p, TOK_LBRACE, "pour ouvrir le « match »")) {
        leave(p);
        return m;
    }
    while (!at(p, TOK_RBRACE) && !at(p, TOK_EOF) && !p->panic) {
        Arm arm = {.span = cur(p)->span};
        int before = p->pos;
        if (accept(p, TOK_ELSE)) {
            arm.is_else = true;
        } else {
            do {
                Pattern pat = parse_pattern(p);
                vec_push(&arm.patterns, pat);
            } while (!p->panic && accept(p, TOK_COMMA));
        }
        expect(p, TOK_ARROW, "après le motif : motif => ...");
        if (!values) {
            arm.body = p->panic ? new_stmt(ST_BLOCK, arm.span) : parse_stmt(p);
        } else {
            if (at(p, TOK_LBRACE))
                error(p, cur(p)->span, "ce « match » produit une valeur : écrivez une expression après « => »");
            vec_push(values, parse_expr(p));
            expect(p, TOK_SEMICOLON, "après la valeur du cas");
        }
        vec_push(&m->arms, arm);
        if (p->panic && !values) {
            sync_stmt(p);
            if (p->pos == before) advance(p);
        }
    }
    if (p->panic) skip_braces(p); // l'analyse reprendra après l'accolade fermante de ce match
    leave(p);
    expect(p, TOK_RBRACE, "pour fermer le « match »");
    return m;
}

static Stmt *parse_if(Parser *p) {
    Stmt *s = new_stmt(ST_IF, advance(p)->span);
    s->if_.cond = parse_condition(p, "if");
    s->if_.then = parse_block(p);
    // Dans un match, « else => » est le cas suivant, pas la suite de ce if.
    if (at(p, TOK_ELSE) && p->toks[p->pos + 1].kind != TOK_ARROW) {
        advance(p);
        if (at(p, TOK_IF)) {
            s->if_.otherwise = enter(p) ? parse_if(p) : new_stmt(ST_BLOCK, s->span);
            leave(p);
        } else {
            s->if_.otherwise = new_stmt(ST_BLOCK, cur(p)->span);
            s->if_.otherwise->block = parse_block(p);
        }
    }
    return s;
}

static Stmt *parse_for(Parser *p) {
    Stmt *s = new_stmt(ST_FOR, advance(p)->span);
    expect(p, TOK_LPAREN, "après « for »");
    bool declared = at(p, TOK_LET) || at(p, TOK_VAR);
    Token *next = &p->toks[p->pos + declared];
    if (next[0].kind == TOK_IDENT && (next[1].kind == TOK_IN || (declared && next[1].kind == TOK_COMMA))) {
        const char *name = p->toks[p->pos + declared].text;
        if (!at(p, TOK_LET)) {
            error(p, cur(p)->span, "la variable d'un parcours se déclare avec « let » : for (let %s in ...)", name);
            p->panic = false; // l'intention est claire : la suite s'analyse normalement
        }
        if (declared) advance(p);
        s->kind = ST_FOREACH;
        s->each.name = expect_name(p, "de variable", &s->each.name_span);
        if (accept(p, TOK_COMMA)) s->each.value_name = expect_name(p, "de variable", &s->each.value_span);
        expect(p, TOK_IN, "dans l'en-tête du parcours : for (let clé, valeur in dictionnaire)");
        s->each.array = parse_expr(p);
        expect(p, TOK_RPAREN, "après ce qu'il faut parcourir");
        s->each.body = parse_block(p);
        return s;
    }
    if (!at(p, TOK_SEMICOLON)) s->loop.init = parse_simple(p);
    expect(p, TOK_SEMICOLON, "après l'initialisation : for (init; condition; pas)");
    if (!at(p, TOK_SEMICOLON)) s->loop.cond = parse_expr(p);
    expect(p, TOK_SEMICOLON, "après la condition : for (init; condition; pas)");
    if (!at(p, TOK_RPAREN)) s->loop.step = parse_simple(p);
    expect(p, TOK_RPAREN, "après l'en-tête du for");
    s->loop.body = parse_block(p);
    return s;
}

static Stmt *parse_stmt(Parser *p) {
    Token *t = cur(p);
    Stmt *s;
    switch (t->kind) {
    case TOK_IF: return parse_if(p);
    case TOK_FOR: return parse_for(p);
    case TOK_MATCH:
        s = new_stmt(ST_MATCH, t->span);
        s->match = parse_match(p, NULL);
        return s;
    case TOK_WHILE:
        s = new_stmt(ST_WHILE, advance(p)->span);
        s->loop.cond = parse_condition(p, "while");
        s->loop.body = parse_block(p);
        return s;
    case TOK_LBRACE:
        s = new_stmt(ST_BLOCK, t->span);
        s->block = parse_block(p);
        return s;
    case TOK_RETURN:
        s = new_stmt(ST_RETURN, advance(p)->span);
        if (!at(p, TOK_SEMICOLON)) s->expr = parse_expr(p);
        s->span = span_join(t->span, prev(p)->span);
        break;
    case TOK_BREAK: s = new_stmt(ST_BREAK, advance(p)->span); break;
    case TOK_CONTINUE: s = new_stmt(ST_CONTINUE, advance(p)->span); break;
    default: s = parse_simple(p); break;
    }
    expect(p, TOK_SEMICOLON, "à la fin de l'instruction");
    return s;
}

static bool at_declaration(Parser *p) {
    TokenKind k = cur(p)->kind;
    if (k == TOK_PRIVATE) k = p->toks[p->pos + 1].kind;
    return k == TOK_METHOD || k == TOK_CONSTRUCTOR || k == TOK_ENUM || k == TOK_CLASS || k == TOK_STRUCT;
}

// Après une erreur, avance jusqu'à un endroit où l'analyse peut reprendre.
static void skip_braces(Parser *p) {
    for (int depth = 1; depth && !at(p, TOK_EOF) && !at_declaration(p); advance(p))
        depth += at(p, TOK_LBRACE) - at(p, TOK_RBRACE);
}

// Une valeur est attendue après ce jeton : un « if » ou un « match » n'y est pas une instruction.
static bool needs_value(TokenKind k) {
    Op op;
    return k == TOK_ELSE || k == TOK_ASSIGN || k == TOK_LPAREN || k == TOK_LBRACKET || k == TOK_COMMA || k == TOK_COLON
        || binary_op(k, &op) > 0;
}

// Après une accolade fermante, l'instruction fautive n'est pas finie : } else { ... }, }); ou };
static bool goes_on(Parser *p) {
    if (at(p, TOK_ELSE)) return p->toks[p->pos + 1].kind != TOK_ARROW; // sinon, cas suivant d'un match
    return at(p, TOK_RPAREN) || at(p, TOK_RBRACKET) || at(p, TOK_COMMA) || at(p, TOK_DOT) || at(p, TOK_SEMICOLON);
}

static void sync_stmt(Parser *p) {
    int depth = 0;
    p->panic = false;
    while (!at(p, TOK_EOF) && !at_declaration(p)) {
        TokenKind before = prev(p)->kind, k = cur(p)->kind;
        if (depth == 0) {
            if (k == TOK_RBRACE || k == TOK_LET || k == TOK_VAR || k == TOK_WHILE || k == TOK_FOR || k == TOK_RETURN
                || k == TOK_BREAK || k == TOK_CONTINUE) return;
            if ((k == TOK_IF || k == TOK_MATCH) && !needs_value(before)) return;
        }
        advance(p);
        if (k == TOK_LBRACE) depth++;
        if (k == TOK_RBRACE) depth--;
        if (depth == 0 && (k == TOK_SEMICOLON || (k == TOK_RBRACE && !goes_on(p)))) return;
    }
}

static Block parse_block(Parser *p) {
    Block b = {0};
    b.close = cur(p)->span;
    if (p->panic || !expect(p, TOK_LBRACE, "pour ouvrir le bloc")) return b;
    if (enter(p)) {
        while (!at(p, TOK_RBRACE) && !at(p, TOK_EOF) && !at_declaration(p)) {
            int before = p->pos;
            vec_push(&b.stmts, parse_stmt(p));
            if (p->panic) {
                sync_stmt(p);
                if (p->pos == before) advance(p); // garantit la progression
            }
        }
    }
    leave(p);
    b.close = cur(p)->span;
    if (at_declaration(p))
        error(p, cur(p)->span, "« %s » dans le corps d'une méthode ; il manque sans doute « } » avant",
              cur(p)->text);
    else
        expect(p, TOK_RBRACE, "pour fermer le bloc");
    return b;
}

// --- Déclarations ----------------------------------------------------------------------------

// method(TYPE) nom(params) { ... }   ou   constructor(params) { ... }
static Method *parse_method(Parser *p, TypeDecl *owner) {
    Method *m = NEW(Method);
    Token *keyword = advance(p);
    m->owner = owner;
    m->ret_ref = (TypeRef){.span = keyword->span, .builtin = TY_VOID, .name = "void"};
    if (keyword->kind == TOK_CONSTRUCTOR) {
        m->is_constructor = true;
        m->name = owner->name;
        m->span = keyword->span;
        if (at(p, TOK_IDENT))
            error(p, cur(p)->span, "un constructeur n'a pas de nom : constructor(...) { ... }");
        expect(p, TOK_LPAREN, "après « constructor »");
    } else {
        if (accept(p, TOK_LPAREN)) {
            m->ret_ref = parse_type(p);
            expect(p, TOK_RPAREN, "après le type de retour");
        }
        m->name = expect_name(p, "de méthode", &m->span);
        expect(p, TOK_LPAREN, "après le nom de la méthode");
    }
    while (!at(p, TOK_RPAREN) && !p->panic) {
        Param a = parse_param(p, true);
        vec_push(&m->params, a);
        if (!accept(p, TOK_COMMA)) break;
    }
    expect(p, TOK_RPAREN, "après les paramètres");
    m->body = parse_block(p);
    return m;
}

static void parse_field(Parser *p, TypeDecl *d) {
    Field *f = NEW(Field);
    f->owner = d;
    f->index = d->fields.len;
    f->is_var = true; // dans une struct, la mutabilité vient de la variable
    if (d->is_class) {
        f->is_weak = accept(p, TOK_WEAK);
        if (at(p, TOK_LET) || at(p, TOK_VAR)) f->is_var = advance(p)->kind == TOK_VAR;
        else if (!reserved(p))
            error(p, cur(p)->span, "« let », « var », « method » ou « constructor » attendu dans une classe");
    } else if (at(p, TOK_LET) || at(p, TOK_VAR) || at(p, TOK_WEAK)) {
        error(p, cur(p)->span, "un champ de struct s'écrit « nom: type; », sans « %s »", cur(p)->text);
    }
    f->name = expect_name(p, "de champ", &f->span);
    expect(p, TOK_COLON, "après le nom du champ : nom: type");
    f->type_ref = parse_type(p);
    if (accept(p, TOK_ASSIGN)) f->init = parse_expr(p);
    expect(p, TOK_SEMICOLON, "après le champ");
    vec_push(&d->fields, f);
}

static TypeDecl *parse_type_decl(Parser *p) {
    TypeDecl *d = NEW(TypeDecl);
    d->is_class = advance(p)->kind == TOK_CLASS;
    d->name = expect_name(p, d->is_class ? "de classe" : "de struct", &d->span);
    d->type = (Type){.kind = d->is_class ? TY_CLASS : TY_STRUCT, .decl = d};
    if (!expect(p, TOK_LBRACE, "après le nom du type")) return d;
    while (!at(p, TOK_RBRACE) && !at(p, TOK_EOF) && !at(p, TOK_CLASS) && !at(p, TOK_STRUCT)
           && !at(p, TOK_ENUM)) {
        int before = p->pos;
        if (at(p, TOK_PRIVATE)) {
            TokenKind next = p->toks[p->pos + 1].kind;
            if (next == TOK_CLASS || next == TOK_STRUCT || next == TOK_ENUM) break; // « } » oubliée
            error(p, cur(p)->span, "« private » cache une déclaration entière aux autres fichiers ; "
                                   "il n'existe pas encore pour les membres d'une classe");
            p->panic = false;
            advance(p);
        }
        if (at(p, TOK_METHOD) || at(p, TOK_CONSTRUCTOR)) {
            if (!d->is_class) {
                error(p, cur(p)->span, at(p, TOK_METHOD)
                      ? "les méthodes de struct ne font pas partie de Gallop 0.1"
                      : "une struct n'a pas de constructeur ; elle se crée avec %s { champ: valeur }", d->name);
                p->panic = false;
            }
            Method *m = parse_method(p, d);
            if (m->is_constructor) vec_push(&d->constructors, m);
            else vec_push(&d->methods, m);
        } else {
            parse_field(p, d);
        }
        if (p->panic) {
            sync_stmt(p);
            if (p->pos == before) advance(p);
        }
    }
    expect(p, TOK_RBRACE, arena_printf("pour fermer « %s »", d->name));
    return d;
}

// enum Nom { Cas, Cas(donnée: type, ...), ... }
static TypeDecl *parse_enum(Parser *p) {
    TypeDecl *d = NEW(TypeDecl);
    advance(p);
    d->is_enum = true;
    d->name = expect_name(p, "d'enum", &d->span);
    d->type = (Type){.kind = TY_ENUM, .decl = d};
    expect(p, TOK_LBRACE, "après le nom de l'enum");
    while (!at(p, TOK_RBRACE) && !p->panic) {
        EnumCase *c = NEW(EnumCase);
        c->owner = d;
        c->index = d->cases.len;
        c->name = expect_name(p, "de cas", &c->span);
        if (accept(p, TOK_LPAREN)) {
            if (at(p, TOK_RPAREN))
                error(p, cur(p)->span, "un cas sans données s'écrit sans parenthèses : %s", c->name);
            while (!at(p, TOK_RPAREN) && !p->panic) {
                Field *f = NEW(Field);
                f->owner = d;
                f->index = c->fields.len;
                f->name = expect_name(p, "de donnée", &f->span);
                expect(p, TOK_COLON, "après le nom de la donnée : nom: type");
                f->type_ref = parse_type(p);
                vec_push(&c->fields, f);
                d->has_data = true;
                if (!accept(p, TOK_COMMA)) break;
            }
            expect(p, TOK_RPAREN, "après les données du cas");
        }
        vec_push(&d->cases, c);
        if (!accept(p, TOK_COMMA)) break;
    }
    expect(p, TOK_RBRACE, "ou « , » après un cas d'enum");
    return d;
}

static bool at_type_decl(Parser *p) { return at(p, TOK_CLASS) || at(p, TOK_STRUCT) || at(p, TOK_ENUM); }

// import outils.texte;
static void parse_import(Parser *p, Module *module, bool is_late) {
    Token *keyword = advance(p);
    if (is_late) diag_error(keyword->span, "les « import » se placent au début du fichier");
    if (at(p, TOK_STR_BEGIN)) {
        error(p, cur(p)->span, "un fichier s'importe sans guillemets ni extension : import lexer;");
        return;
    }
    Import import = {.name = "", .span = cur(p)->span};
    do {
        Token *t = cur(p); // un fichier peut s'appeler match.gp : les mots-clés conviennent
        if (!t->text || t->kind == TOK_STR_TEXT) {
            error(p, t->span, "nom de fichier attendu : import lexer;");
            return;
        }
        advance(p);
        import.name = arena_printf("%s%s%s", import.name, *import.name ? "." : "", t->text);
        import.span = span_join(import.span, t->span);
    } while (accept(p, TOK_DOT));
    if (at(p, TOK_MINUS))
        error(p, cur(p)->span, "le nom d'un fichier importé ne contient que des lettres, des chiffres et « _ »");
    if (at(p, TOK_SLASH)) error(p, cur(p)->span, "les dossiers se séparent par un point : import outils.texte;");
    expect(p, TOK_SEMICOLON, "après le nom du fichier importé");
    if (!p->panic && !is_late) vec_push(&module->imports, import);
}

void parse(TokenList tokens, Program *prog, Module *module) {
    Parser parser = {.toks = tokens.data, .error_pos = -1}, *p = &parser;
    bool has_decl = false;
    while (!at(p, TOK_EOF)) {
        if (at(p, TOK_IMPORT)) {
            parse_import(p, module, has_decl);
        } else {
            bool is_private = accept(p, TOK_PRIVATE);
            has_decl |= !at(p, TOK_IMPORT);
            if (at(p, TOK_METHOD)) {
                Method *m = parse_method(p, NULL);
                m->module = module;
                m->is_private = is_private || !strcmp(m->name, "main");
                vec_push(&prog->methods, m);
            } else if (at_type_decl(p)) {
                TypeDecl *d = at(p, TOK_ENUM) ? parse_enum(p) : parse_type_decl(p);
                d->module = module;
                d->is_private = is_private;
                vec_push(&prog->types, d);
            } else {
                if (at(p, TOK_CONSTRUCTOR))
                    error(p, cur(p)->span, "un constructeur se déclare à l'intérieur d'une classe");
                else if (!reserved(p))
                    error(p, cur(p)->span, "« method », « class », « struct » ou « enum » attendu %s",
                          is_private ? "après « private »" : "ici");
                if (!at(p, TOK_IMPORT)) advance(p); // garantit la progression
            }
        }
        if (p->panic) { // reprend à la prochaine déclaration
            while (!at(p, TOK_EOF) && !at_declaration(p) && !at(p, TOK_IMPORT) && !at(p, TOK_PRIVATE)) advance(p);
            p->panic = false;
        }
    }
}
