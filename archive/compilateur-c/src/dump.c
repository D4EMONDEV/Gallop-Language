#include "dump.h"
#include "sema.h"

#include <stdio.h>
#include <stdlib.h>
#include <string.h>

// Pour chaque octet du fichier : sa ligne, sa colonne et son rang en caractères.
static struct Place { int line, column, rank; } *places;

static void index_places(const Source *src) {
    static const Source *indexed;
    if (src == indexed) return;
    indexed = src;
    places = arena_alloc(((size_t)src->len + 1) * sizeof *places);
    struct Place at = {1, 1, 0};
    for (int i = 0; i <= src->len; i++) {
        places[i] = at;
        if (((unsigned char)src->text[i + (i < src->len)] & 0xC0) == 0x80 && i < src->len) continue; // milieu d'un caractère
        at.rank++;
        at.column++;
        if (src->text[i] == '\n') at = (struct Place){at.line + 1, 1, at.rank};
    }
}

static const char *place(Span s) {
    const struct Place *from = &places[s.pos], *to = &places[s.pos + s.len];
    return arena_printf("%d:%d+%d", from->line, from->column, to->rank - from->rank);
}

// Texte entre guillemets, sur une seule ligne.
static const char *quoted(const char *s, int len) {
    Buf b = {0};
    buf_puts(&b, "\"");
    for (int i = 0; i < len; i++) {
        switch (s[i]) {
        case '\n': buf_puts(&b, "\\n"); break;
        case '\t': buf_puts(&b, "\\t"); break;
        case '\r': buf_puts(&b, "\\r"); break;
        case '\0': buf_puts(&b, "\\0"); break;
        case '"': case '\\': buf_puts(&b, "\\"); // fallthrough
        default: buf_write(&b, &s[i], 1);
        }
    }
    buf_puts(&b, "\"");
    const char *text = arena_strndup(b.data, b.len);
    buf_free(&b);
    return text;
}

// --- Jetons ------------------------------------------------------------------------

static const char *describe(const Token *t) {
    switch (t->kind) {
    case TOK_IDENT: return arena_printf("nom %s", t->text);
    case TOK_RESERVED: return arena_printf("réservé %s", t->text);
    case TOK_INT: return arena_printf("entier %lld", (long long)t->ival);
    case TOK_FLOAT: return arena_printf("décimal %s", double_text(t->fval));
    case TOK_CHAR: return arena_printf("caractère %llu", (unsigned long long)t->ival);
    case TOK_STR_BEGIN: return "début de chaîne";
    case TOK_STR_TEXT: return arena_printf("texte %s", quoted(t->text, t->text_len));
    case TOK_STR_END: return "fin de chaîne";
    default: return token_name(t->kind);
    }
}

void print_tokens(const Source *src, TokenList toks) {
    index_places(src);
    for (int i = 0; i < toks.len; i++) printf("%s %s\n", place(toks.data[i].span), describe(&toks.data[i]));
}

// --- Arbre ---------------------------------------------------------------------------

static int depth;
static bool typed; // l'arbre est passé par sema : montrer ce qu'elle a établi

static void print_expr(const Expr *e);
static void print_stmt(const Stmt *s);

static void node(const char *text, Span at) { printf("%*s%s %s\n", depth * 2, "", text, place(at)); }

static void value(const char *text, const Expr *e) {
    node(typed ? arena_printf("%s : %s", text, type_name(e->type)) : text, e->span);
}

// Un nœud qui porte un nom a deux positions : la sienne, puis celle du nom.
static void named(const char *text, Span at, Span name) {
    printf("%*s%s %s %s\n", depth * 2, "", text, place(at), place(name));
}

static void nothing(void) { printf("%*srien\n", depth * 2, ""); }

static void print_type(const TypeRef *t) {
    const char *what = t->ret ? "fonction" : t->key ? "dictionnaire" : t->elem ? "tableau" : t->name;
    node(arena_printf("type %s%s", what, t->nullable ? "?" : ""), t->span);
    depth++;
    if (t->elem) print_type(t->elem);
    if (t->key) print_type(t->key);
    for (int i = 0; i < t->params.len; i++) print_type(&t->params.data[i]);
    if (t->ret) print_type(t->ret);
    depth--;
}

static void print_exprs(const ExprList *list) {
    for (int i = 0; i < list->len; i++) print_expr(list->data[i]);
}

static void print_block(const Block *b) {
    node("bloc", b->close);
    depth++;
    for (int i = 0; i < b->stmts.len; i++) print_stmt(b->stmts.data[i]);
    depth--;
}

static void variable(const char *what, const Local *l) {
    node(arena_printf("%s %s: %s%s", what, l->name, type_name(l->type), l->is_boxed ? ", partagée" : ""), l->span);
}

static void print_param(const Param *a) {
    if (typed) {
        variable("paramètre", a->local);
        return;
    }
    node(arena_printf("paramètre %s", a->name), a->span);
    depth++;
    if (a->is_typed) print_type(&a->type_ref);
    depth--;
}

static void print_pattern(const Pattern *pat) {
    if (pat->kind == PAT_CASE && typed) {
        node(arena_printf("motif %s", pat->which->name), pat->span);
        depth++;
        for (int i = 0; i < pat->bindings.len; i++)
            if (pat->bindings.data[i].local) variable("donnée", pat->bindings.data[i].local);
            else node("donnée ignorée", pat->bindings.data[i].span);
        depth--;
        return;
    }
    if (pat->kind == PAT_CASE) {
        node(arena_printf("motif %s%s%s%s", pat->enum_name ? pat->enum_name : "", pat->enum_name ? "." : "",
                          pat->name, pat->has_bindings ? "()" : ""), pat->span);
        depth++;
        for (int i = 0; i < pat->bindings.len; i++)
            node(arena_printf("donnée %s", pat->bindings.data[i].name), pat->bindings.data[i].span);
        depth--;
        return;
    }
    node(pat->kind == PAT_NULL ? "motif null" : "motif valeur", pat->span);
    depth++;
    if (pat->kind == PAT_LITERAL) print_expr(pat->literal);
    depth--;
}

// `values` : une valeur par cas, ou NULL si chaque cas contient une instruction.
static void print_match(const Match *m, const ExprList *values) {
    node("match", m->span);
    depth++;
    print_expr(m->value);
    for (int i = 0; i < m->arms.len; i++) {
        const Arm *arm = &m->arms.data[i];
        node(arm->is_else ? "else" : "cas", arm->span);
        depth++;
        for (int j = 0; j < arm->patterns.len; j++) print_pattern(&arm->patterns.data[j]);
        if (values) print_expr(values->data[i]);
        else print_stmt(arm->body);
        depth--;
    }
    depth--;
}

static const char *op_text(Op op) {
    static const char *const text[] = {
        [OP_NONE] = "=", [OP_ADD] = "+", [OP_SUB] = "-", [OP_MUL] = "*", [OP_DIV] = "/", [OP_MOD] = "%",
        [OP_EQ] = "==", [OP_NE] = "!=", [OP_LT] = "<", [OP_LE] = "<=", [OP_GT] = ">", [OP_GE] = ">=",
        [OP_AND] = "&&", [OP_OR] = "||", [OP_NEG] = "-", [OP_NOT] = "!",
    };
    return text[op];
}

static const char *signature(const Method *m) {
    const char *s = arena_printf("%s(", m->is_constructor ? "constructor" : m->name);
    for (int i = 0; i < m->params.len; i++)
        s = arena_printf("%s%s%s: %s", s, i ? ", " : "", m->params.data[i].name, type_name(m->params.data[i].local->type));
    return arena_printf("%s) => %s", s, type_name(m->ret));
}

// Ce que sema écrit autrement que le parser : ce qui est appelé, lu ou converti. NULL pour le reste.
static const char *typed_text(const Expr *e) {
    const Method *m = e->call.method;
    switch (e->kind) {
    case EX_FIELD: return arena_printf("champ %s", e->field.field->name);
    case EX_CALL:
        if (e->call.builtin) return arena_printf("appel intégré %s", e->call.name);
        if (m->is_constructor) return arena_printf("appel %s", signature(m));
        return m->owner ? arena_printf("appel .%s", signature(m))
                        : arena_printf("appel %s de %s", signature(m), m->module->file);
    case EX_LAMBDA: return e->lambda->uses_this ? "fonction avec this" : "fonction";
    case EX_OBJECT: return arena_printf("objet %s", type_name(&e->object.decl->type));
    case EX_CONVERT: return e->conv.implicit ? "adaptation" : "conversion";
    default: return NULL;
    }
}

static void print_lambda(const Lambda *l) {
    if (l->bound) { // évalué une seule fois, quand la fonction est créée
        variable("lié", l->bound);
        depth++;
        print_expr(l->bound_value);
        depth--;
    }
    for (int i = 0; i < l->captures.len; i++) node(arena_printf("garde %s", l->captures.data[i]->name), l->captures.data[i]->span);
    for (int i = 0; i < l->params.len; i++) print_param(&l->params.data[i]);
    if (l->is_block) print_block(&l->block);
    else print_expr(l->body);
}

static void print_expr(const Expr *e) {
    const char *text = typed ? typed_text(e) : NULL;
    if (text) value(text, e);
    else switch (e->kind) {
    case EX_INT: value(arena_printf("entier %lld", (long long)e->ival), e); return;
    case EX_FLOAT: value(arena_printf("décimal %s", double_text(e->fval)), e); return;
    case EX_BOOL: value(e->bval ? "true" : "false", e); return;
    case EX_CHAR: value(arena_printf("caractère %lld", (long long)e->ival), e); return;
    case EX_STRING: value(arena_printf("texte %s", quoted(e->str.text, e->str.len)), e); return;
    case EX_NULL: value("null", e); return;
    case EX_THIS: value("this", e); return;
    case EX_NAME: node(arena_printf("nom %s", e->name), e->span); return;
    case EX_LOCAL: value(arena_printf("variable %s %s", e->local->name, place(e->local->span)), e); return;
    case EX_MATCH:
        if (typed) value("choix", e);
        print_match(e->match.match, &e->match.values);
        return;
    case EX_IF: value("if en valeur", e); break;
    case EX_INTERP: value("interpolation", e); break;
    case EX_FIELD: named(arena_printf("champ %s", e->field.name), e->span, e->field.name_span); break;
    case EX_ARRAY: value("tableau", e); break;
    case EX_MAP: value("dictionnaire", e); break;
    case EX_INDEX: value("indice", e); break;
    case EX_CALL:
        named(arena_printf("appel %s%s", e->call.receiver ? "." : "", e->call.name), e->span, e->call.name_span);
        break;
    case EX_APPLY: value("appel d'une valeur", e); break;
    case EX_LAMBDA: node("fonction", e->span); break;
    case EX_OBJECT: named(arena_printf("objet %s", e->object.name), e->span, e->object.name_span); break;
    case EX_UNARY: value(arena_printf("unaire %s", op_text(e->bin.op)), e); break;
    case EX_BINARY: value(arena_printf("binaire %s", op_text(e->bin.op)), e); break;
    case EX_UNWRAP: value("non null", e); break;
    case EX_CONVERT: node(arena_printf("conversion %s", e->conv.target.name), e->span); break;
    case EX_LENGTH: value("longueur", e); break;
    case EX_CASE: value(arena_printf("cas %s", e->case_.which->name), e); break;
    }
    depth++;
    switch (e->kind) {
    case EX_IF: print_expr(e->cond.test); print_exprs(&e->cond.values); break;
    case EX_INTERP: print_exprs(&e->parts); break;
    case EX_FIELD: print_expr(e->field.base); break;
    case EX_ARRAY: print_exprs(&e->elems); break;
    case EX_MAP:
        for (int i = 0; i < e->map.keys.len; i++) {
            print_expr(e->map.keys.data[i]);
            print_expr(e->map.values.data[i]);
        }
        break;
    case EX_INDEX: print_expr(e->index.base); print_expr(e->index.index); break;
    case EX_CALL:
        if (e->call.receiver) print_expr(e->call.receiver);
        print_exprs(&e->call.args);
        break;
    case EX_APPLY: print_expr(e->apply.callee); print_exprs(&e->apply.args); break;
    case EX_LAMBDA:
        print_lambda(e->lambda);
        break;
    case EX_CASE: print_exprs(&e->case_.args); break;
    case EX_OBJECT:
        for (int i = 0; i < e->object.fields.len; i++) {
            node(arena_printf("champ %s", e->object.fields.data[i].name), e->object.fields.data[i].span);
            depth++;
            print_expr(e->object.fields.data[i].value);
            depth--;
        }
        break;
    case EX_UNARY: print_expr(e->bin.lhs); break;
    case EX_BINARY: print_expr(e->bin.lhs); print_expr(e->bin.rhs); break;
    case EX_UNWRAP: case EX_LENGTH: print_expr(e->operand); break;
    case EX_CONVERT: print_expr(e->conv.value); break;
    default: break;
    }
    depth--;
}

static const char *let_text(bool is_weak, bool is_var) { return is_weak ? (is_var ? "weak var" : "weak let") : is_var ? "var" : "let"; }

static void stmt(const char *text, const Stmt *s) {
    node(typed && s->ends ? arena_printf("%s, sans suite", text) : text, s->span);
}

static void print_stmt(const Stmt *s) {
    switch (s->kind) {
    case ST_LET:
        if (typed) variable(let_text(s->let.is_weak, s->let.is_var), s->let.local);
        else named(arena_printf("%s %s", let_text(s->let.is_weak, s->let.is_var), s->let.name), s->span, s->let.name_span);
        depth++;
        if (s->let.has_type && !typed) print_type(&s->let.type_ref);
        if (s->let.init) print_expr(s->let.init);
        else nothing();
        break;
    case ST_ASSIGN:
        node(arena_printf("affectation %s", op_text(s->assign.op)), s->span);
        depth++;
        print_expr(s->assign.target);
        print_expr(s->assign.value);
        break;
    case ST_EXPR: node("expression", s->span); depth++; print_expr(s->expr); break;
    case ST_BLOCK: stmt("instructions", s); depth++; print_block(&s->block); break;
    case ST_IF:
        stmt("if", s);
        depth++;
        print_expr(s->if_.cond);
        print_block(&s->if_.then);
        if (s->if_.otherwise) print_stmt(s->if_.otherwise);
        break;
    case ST_WHILE: stmt("while", s); depth++; print_expr(s->loop.cond); print_block(&s->loop.body); break;
    case ST_FOR:
        stmt("for", s);
        depth++;
        if (s->loop.init) print_stmt(s->loop.init);
        else nothing();
        if (s->loop.cond) print_expr(s->loop.cond);
        else nothing();
        if (s->loop.step) print_stmt(s->loop.step);
        else nothing();
        print_block(&s->loop.body);
        break;
    case ST_FOREACH:
        if (typed) node("parcours", s->span);
        else named(arena_printf("parcours %s", s->each.name), s->span, s->each.name_span);
        depth++;
        if (typed) variable("élément", s->each.local);
        if (typed && s->each.value_name) variable("valeur", s->each.value_local);
        else if (s->each.value_name) node(arena_printf("valeur %s", s->each.value_name), s->each.value_span);
        print_expr(s->each.array);
        print_block(&s->each.body);
        break;
    case ST_MATCH: stmt("choix", s); depth++; print_match(s->match, NULL); break;
    case ST_RETURN: node("return", s->span); depth++; if (s->expr) print_expr(s->expr); break;
    case ST_BREAK: node("break", s->span); return;
    case ST_CONTINUE: node("continue", s->span); return;
    }
    depth--;
}

static void print_method(const Method *m) {
    node(arena_printf("%s %s%s", m->is_constructor ? "constructeur" : "méthode", m->name,
                      m->is_private && strcmp(m->name, "main") ? " private" : ""),
         m->span);
    depth++;
    print_type(&m->ret_ref);
    for (int i = 0; i < m->params.len; i++) print_param(&m->params.data[i]);
    print_block(&m->body);
    depth--;
}

static void print_field(const char *what, const Field *f) {
    node(arena_printf("%s %s", what, f->name), f->span);
    depth++;
    print_type(&f->type_ref);
    if (f->init) print_expr(f->init);
    depth--;
}

static void print_type_decl(const TypeDecl *d) {
    node(arena_printf("%s %s%s", d->is_class ? "class" : d->is_enum ? "enum" : "struct", d->name,
                      d->is_private ? " private" : ""), d->span);
    depth++;
    for (int i = 0; i < d->cases.len; i++) {
        node(arena_printf("cas %s", d->cases.data[i]->name), d->cases.data[i]->span);
        depth++;
        for (int j = 0; j < d->cases.data[i]->fields.len; j++) print_field("donnée", d->cases.data[i]->fields.data[j]);
        depth--;
    }
    for (int i = 0; i < d->fields.len; i++)
        print_field(arena_printf("champ %s", let_text(d->fields.data[i]->is_weak, d->fields.data[i]->is_var)),
                    d->fields.data[i]);
    for (int i = 0; i < d->constructors.len; i++) print_method(d->constructors.data[i]);
    for (int i = 0; i < d->methods.len; i++) print_method(d->methods.data[i]);
    depth--;
}

void print_tree(const Source *src, const Program *prog, const Module *module) {
    index_places(src);
    for (int i = 0; i < module->imports.len; i++)
        node(arena_printf("import %s", module->imports.data[i].name), module->imports.data[i].span);
    for (int i = 0; i < prog->types.len; i++) print_type_decl(prog->types.data[i]);
    for (int i = 0; i < prog->methods.len; i++) print_method(prog->methods.data[i]);
}

// --- Types ---------------------------------------------------------------------------

static void print_fields(const char *what, Field *const *fields, int n) {
    for (int i = 0; i < n; i++) {
        node(arena_printf("%s %s: %s", what, fields[i]->name, type_name(fields[i]->type)), fields[i]->span);
        depth++;
        if (fields[i]->init) print_expr(fields[i]->init);
        depth--;
    }
}

static void print_typed_method(const Method *m, const char *role) {
    node(arena_printf("%s%s", signature(m), role), m->span);
    depth++;
    print_block(&m->body);
    depth--;
}

void print_types(const Program *prog) {
    typed = true;
    for (int i = 0; i < prog->modules.len; i++) {
        const Module *m = prog->modules.data[i];
        printf("fichier %s, module %s\n", m->file, m->name);
        for (int j = 0; j < m->imports.len; j++) printf("  importe %s\n", m->imports.data[j].module->file);
        for (int j = 0; j < m->types.len; j++) printf("  voit %s de %s\n", type_name(&m->types.data[j]->type), m->types.data[j]->module->file);
        for (int j = 0; j < m->methods.len; j++) printf("  voit %s de %s\n", signature(m->methods.data[j]), m->methods.data[j]->module->file);
    }
    for (int i = 0; i < prog->types.len; i++) {
        const TypeDecl *d = prog->types.data[i];
        index_places(d->module->src);
        node(arena_printf("%s %s%s", d->is_class ? "class" : d->is_enum ? "enum" : "struct", type_name(&d->type),
                          d->has_refs ? " avec références" : ""), d->span);
        depth++;
        for (int j = 0; j < d->cases.len; j++) {
            node(arena_printf("cas %s", d->cases.data[j]->name), d->cases.data[j]->span);
            depth++;
            print_fields("donnée", d->cases.data[j]->fields.data, d->cases.data[j]->fields.len);
            depth--;
        }
        print_fields("champ", d->fields.data, d->fields.len);
        for (int j = 0; j < d->constructors.len; j++) print_typed_method(d->constructors.data[j], "");
        for (int j = 0; j < d->methods.len; j++) print_typed_method(d->methods.data[j], "");
        depth--;
    }
    for (int i = 0; i < prog->methods.len; i++) {
        index_places(prog->methods.data[i]->module->src);
        print_typed_method(prog->methods.data[i], prog->methods.data[i] == prog->main ? ", point d'entrée" : "");
    }
}
