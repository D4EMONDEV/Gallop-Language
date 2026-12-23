#include "codegen.h"

#include <inttypes.h>
#include <stdarg.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#include "runtime_embed.h" // généré par le Makefile : gallop_runtime[]
#include "sema.h"

// Comment les expressions sont traduites
// ---------------------------------------
// Le C ne garantit pas l'ordre d'évaluation des arguments ; Gallop, si : de gauche
// à droite. Tout appel ou lecture de champ est donc rangé dans une variable
// temporaire, et ce qui reste (variables, constantes, calculs purs) est du C sans
// effet de bord, représenté par une simple chaîne.
//
// Comptage de références
// ----------------------
// Une valeur est soit « possédée » (on détient une référence, à relâcher ou à
// transmettre), soit « empruntée » (quelqu'un d'autre la garde en vie).
//   - Lire une variable locale emprunte : rien ne peut la modifier au milieu d'une
//     instruction. Les paramètres sont eux aussi empruntés à l'appelant.
//   - Lire un champ d'objet retient la valeur, car un appel pourrait modifier ce
//     champ, sauf si la lecture est « transitoire », c'est-à-dire consommée
//     immédiatement, avant toute autre opération.
//   - Un appel ou une création renvoie une valeur possédée.
// Les temporaires possédés sont relâchés à la fin de l'instruction, sauf s'ils ont
// été transmis (affectés, renvoyés, rangés dans un champ).
//
// Fonctions x => ...
// ------------------
// Chacune devient une fonction C et un objet gp_func qui garde les variables utilisées.
// Une variable qui ne change jamais y est copiée. Une « var » est partagée : elle vit
// alors dans une boîte, un petit objet du tas, et se lit comme un champ d'objet, car
// n'importe quel appel peut la modifier.

typedef struct {
    const char *c;
    bool owned; // enregistrée dans `temps`
} Val;

typedef struct {
    const char *c; // nom C
    const Type *type;
    bool is_weak;
    bool is_walked; // dictionnaire en cours de parcours
    bool is_box;    // boîte d'une variable partagée
} Tracked;

typedef VEC(Tracked) TrackedList;
typedef VEC(const Type *) TypeList;

typedef struct Scope {
    struct Scope *outer;
    int first;           // premier élément de `locals` appartenant à ce bloc
    bool is_loop;
    int continue_label;  // -1 : un simple « continue » suffit
    bool label_used;
} Scope;

static CodegenOptions opts;
static Buf body, pool;
static Buf lambda_types, lambda_bodies; // fonctions x => ..., rencontrées en générant les méthodes
static VEC(const char *) lambda_infos;  // leurs gp_type et ceux des boîtes, pour --leak-check
static TypeList arrays, maps; // types T[] et T[K] utilisés par le code généré
static Buf *out;
static int indent;
static int next_temp;
static TrackedList temps;  // temporaires possédés de l'instruction en cours
static TrackedList locals; // variables à relâcher en sortie de bloc
static Scope *scope;
static bool in_constructor;
static const Type *this_type; // type de « self »

static bool gen_block(const Block *b);
static Val gen(const Expr *e, bool transient);
static const char *gen_condition(const Expr *e);

// --- Écriture ------------------------------------------------------------------------

static void emit(const char *fmt, ...) PRINTF_LIKE(1, 2);
static void emit(const char *fmt, ...) {
    va_list ap, ap2;
    va_start(ap, fmt);
    va_copy(ap2, ap);
    int n = vsnprintf(NULL, 0, fmt, ap);
    va_end(ap);
    char *line = malloc((size_t)n + 1);
    if (!line) fatal("mémoire insuffisante");
    vsnprintf(line, (size_t)n + 1, fmt, ap2);
    va_end(ap2);
    for (int i = 0; i < indent; i++) buf_puts(out, "    ");
    buf_write(out, line, (size_t)n);
    buf_puts(out, "\n");
    free(line);
}

// Littéral de chaîne C. L'octal sur trois chiffres évite toute ambiguïté.
static const char *c_string(const char *s, int len) {
    Buf b = {0};
    buf_puts(&b, "\"");
    for (int i = 0; i < len; i++) {
        unsigned char c = (unsigned char)s[i];
        if (c == '\n') buf_puts(&b, "\\n");
        else if (c < 0x20 || c >= 0x7F || c == '"' || c == '\\' || c == '?') buf_printf(&b, "\\%03o", c);
        else buf_write(&b, s + i, 1);
    }
    buf_puts(&b, "\"");
    const char *r = arena_strndup(b.data, b.len);
    buf_free(&b);
    return r;
}

// Position « fichier:ligne » pour les erreurs d'exécution.
static const char *where(Span s) {
    const char *t = arena_printf("%s:%d", s.src->path, span_line(s));
    return c_string(t, (int)strlen(t));
}

// Donne un numéro à un type, une méthode, une variable ou une fonction x => ... la première
// fois que son nom C est écrit. `last` : le dernier numéro donné à un nom de cette sorte.
static int number(const int *id, int *last) {
    if (!*id) *(int *)id = ++*last;
    return *id;
}

static int last_type, last_method, last_local, last_lambda;

// Nom C lisible et unique : le numéro évite les conflits avec les surcharges, les
// variables masquées et les mots-clés du C.
static const char *c_name(const char *name, int id) {
    Buf b = {0};
    for (const char *p = name; *p; p++) {
        if ((unsigned char)*p < 0x80) buf_write(&b, p, 1);
        else buf_printf(&b, "u%02x", (unsigned char)*p);
    }
    buf_printf(&b, "_%d", id);
    const char *r = arena_strndup(b.data, b.len);
    buf_free(&b);
    return r;
}

static const char *c_decl(const TypeDecl *d) {
    return arena_printf("gp_%s_%s", d->is_class ? "class" : d->is_enum ? "enum" : "struct", c_name(d->name, number(&d->id, &last_type)));
}

// Un enum sans données est un entier. Dès qu'un de ses cas en transporte, c'est un
// pointeur vers un objet immuable { tag, données du cas } ; il peut ainsi se contenir
// lui-même (un arbre, par exemple). Les cas sans données sont alors des constantes.
static bool is_data_enum(const Type *t) { return t->kind == TY_ENUM && t->decl->has_data; }

static const Type *without_null(const Type *t) { return t->kind == TY_NULLABLE ? t->elem : t; }

// T? est un simple pointeur, éventuellement NULL, si T est lui-même un pointeur.
// Sinon c'est une struct { has, value }, ce que teste cette fonction.
static bool is_value_opt(const Type *t) {
    return t->kind == TY_NULLABLE && t->elem->kind != TY_STRING && t->elem->kind != TY_CLASS
        && t->elem->kind != TY_ARRAY && t->elem->kind != TY_MAP && t->elem->kind != TY_FUNC && !is_data_enum(t->elem);
}

static const char *c_opt(const Type *t) { // la struct qui représente T?, pour ce T
    switch (t->kind) {
    case TY_BOOL: return "gp_opt_bool";
    case TY_CHAR: return "gp_opt_char";
    case TY_INT: return "gp_opt_int";
    case TY_FLOAT: return "gp_opt_float";
    case TY_DOUBLE: return "gp_opt_double";
    default: return arena_printf("gp_opt_%s", c_decl(t->decl));
    }
}

static const char *c_null(const Type *t) {
    return is_value_opt(t) ? arena_printf("((%s){0})", c_opt(t->elem)) : "NULL";
}

static const char *c_type(const Type *t) {
    switch (t->kind) {
    case TY_CHAR: return "uint32_t ";
    case TY_NULLABLE: return is_value_opt(t) ? arena_printf("%s ", c_opt(t->elem)) : c_type(t->elem);
    case TY_VOID: return "void ";
    case TY_BOOL: return "bool ";
    case TY_INT: return "int64_t ";
    case TY_FLOAT: return "float ";
    case TY_DOUBLE: return "double ";
    case TY_STRING: return "gp_string *";
    case TY_STRUCT: return arena_printf("%s ", c_decl(t->decl));
    case TY_CLASS: return arena_printf("%s *", c_decl(t->decl));
    case TY_ENUM: return arena_printf(t->decl->has_data ? "%s *" : "%s ", c_decl(t->decl));
    case TY_ARRAY: return "gp_array *";
    case TY_MAP: return "gp_map *";
    case TY_FUNC: return "gp_func *";
    case TY_NULL: case TY_UNTYPED: case TY_LAMBDA: case TY_ERROR: break;
    }
    return "void *";
}

static const char *c_field(const Field *f) { return c_name(f->name, f->index); }

static const char *c_local(const Local *l) { // « gp_ » est réservé aux noms ajoutés ici
    const char *name = c_name(l->name, number(&l->id, &last_local));
    return strncmp(name, "gp_", 3) ? name : arena_printf("_%s", name);
}


static const char *c_method(const Method *m) {
    const char *name = c_name(m->name, number(&m->id, &last_method));
    return m->owner ? arena_printf("gp_method_%s_%s", c_name(m->owner->name, m->owner->id), name)
                    : arena_printf("gp_method_%s", name);
}

// Note qu'un type T[] ou T[K] est utilisé : il faudra écrire ses fonctions.
static int use(const Type *t, TypeList *list) {
    if (!t->id) {
        vec_push(list, t);
        *(int *)&t->id = list->len;
    }
    return t->id;
}

static const char *c_array(const Type *t) { return arena_printf("gp_array_%d", use(t, &arrays)); }
static const char *c_map(const Type *t) { return arena_printf("gp_map_%d", use(t, &maps)); }

static const char *new_temp(void) { return arena_printf("t%d", next_temp++); }

// --- Références ------------------------------------------------------------------------

static void emit_retain(const Type *t, const char *v) {
    if (!type_has_refs(t)) return;
    if (is_value_opt(t)) emit_retain(t->elem, arena_printf("(%s).value", v));
    else if (t->kind == TY_STRUCT) emit("%s_retain(%s);", c_decl(t->decl), v);
    else emit("gp_retain(%s);", v);
}

static void emit_release(const Type *t, const char *v, bool is_weak) {
    if (is_weak) emit("gp_weak_release(%s);", v);
    else if (!type_has_refs(t)) return;
    else if (is_value_opt(t)) emit_release(t->elem, arena_printf("(%s).value", v), false);
    else if (t->kind == TY_STRUCT) emit("%s_release(%s);", c_decl(t->decl), v);
    else emit("gp_release(%s);", v);
}

static Val own(const Type *t, const char *name) {
    if (!type_has_refs(t)) return (Val){name, false};
    Tracked tr = {.c = name, .type = t};
    vec_push(&temps, tr);
    return (Val){name, true};
}

static void release_temps(int mark) {
    for (int i = temps.len - 1; i >= mark; i--) emit_release(temps.data[i].type, temps.data[i].c, false);
    temps.len = mark;
}

static void disown(const char *name) {
    for (int i = temps.len - 1; i >= 0; i--) {
        if (temps.data[i].c != name) continue;
        memmove(&temps.data[i], &temps.data[i + 1], (size_t)(temps.len - i - 1) * sizeof *temps.data);
        temps.len--;
        return;
    }
}

// Évalue e et transmet la propriété du résultat à l'appelant.
static const char *gen_owned(const Expr *e) {
    Val v = gen(e, false);
    if (v.owned) disown(v.c);
    else emit_retain(e->type, v.c);
    return v.c;
}

static void track_local(const char *name, const Type *t, bool is_weak) {
    if (!type_has_refs(t)) return;
    Tracked tr = {.c = name, .type = t, .is_weak = is_weak};
    vec_push(&locals, tr);
}

static void release_locals(int first, const char *except) {
    for (int i = locals.len - 1; i >= first; i--) {
        if (locals.data[i].c == except) continue;
        if (locals.data[i].is_walked) emit("%s->walkers--;", locals.data[i].c);
        if (locals.data[i].is_box) emit("gp_release(%s);", locals.data[i].c);
        else emit_release(locals.data[i].type, locals.data[i].c, locals.data[i].is_weak);
    }
}

// --- Emplacements : variables, champs et éléments ----------------------------------------------------

typedef struct {
    const char *c;
    bool stable; // rien ne peut le modifier avant la fin de l'instruction
    // Vérification d'indice à émettre juste avant l'accès, ou NULL. Elle ne peut pas
    // être faite plus tôt : dans t[i] = f(), f peut raccourcir le tableau.
    const char *check;
} Place;

static bool is_simple(const Expr *e);

// `hold` : l'objet qui contient le champ doit rester en vie pendant que d'autres
// expressions sont évaluées (cible d'une affectation).
static Place gen_place(const Expr *e, bool hold) {
    if (e->kind == EX_LOCAL) {
        // Variable T? dont sema a prouvé qu'elle n'est pas null : on accède au T.
        bool narrowed = is_value_opt(e->local->type) && e->type != e->local->type, boxed = e->local->is_boxed;
        return (Place){arena_printf("%s%s%s", c_local(e->local), boxed ? "->value" : "", narrowed ? ".value" : ""),
                       !boxed, NULL};
    }
    if (e->kind == EX_INDEX) {
        const char *a = gen(e->index.base, !hold && is_simple(e->index.index)).c;
        const char *i = gen(e->index.index, !hold).c;
        return (Place){arena_printf("((%s*)%s->data)[%s]", c_type(e->type), a, i), false,
                       arena_printf("gp_check_index(%s, %s, %s);", i, a, where(e->span))};
    }
    const Expr *base = e->field.base;
    const char *field = c_field(e->field.field);
    if (base->type->kind == TY_CLASS) {
        Val b = gen(base, !hold);
        return (Place){arena_printf("%s->%s", b.c, field), false, NULL};
    }
    if (base->kind == EX_LOCAL || base->kind == EX_FIELD || base->kind == EX_INDEX) {
        Place b = gen_place(base, hold);
        return (Place){arena_printf("%s.%s", b.c, field), b.stable, b.check};
    }
    return (Place){arena_printf("%s.%s", gen(base, false).c, field), true, NULL};
}

static bool is_weak_place(const Expr *e) {
    return e->kind == EX_LOCAL ? e->local->is_weak : e->kind == EX_FIELD && e->field.field->is_weak;
}

static Val gen_load(const Expr *e, bool transient) {
    Place p = gen_place(e, false);
    if (p.check) emit("%s", p.check);
    if (is_weak_place(e)) {
        const char *t = new_temp();
        emit("%s%s = gp_weak_load(%s);", c_type(e->type), t, p.c);
        return own(e->type, t);
    }
    if (p.stable || transient) return (Val){p.c, false};
    const char *t = new_temp();
    emit("%s%s = %s;", c_type(e->type), t, p.c);
    emit_retain(e->type, t);
    return own(e->type, t);
}

// --- Expressions ------------------------------------------------------------------------------

// Évaluer cette expression ne peut exécuter aucun code utilisateur.
static bool is_simple(const Expr *e) {
    switch (e->kind) {
    case EX_INT: case EX_FLOAT: case EX_BOOL: case EX_CHAR: case EX_STRING: case EX_NULL: case EX_THIS:
        return true;
    case EX_LOCAL: return !e->local->is_weak;
    case EX_CASE: return e->case_.args.len == 0;
    default: return false;
    }
}

static const char *gen_string_literal(const char *s, int len) {
    const char *name = arena_printf("gp_literal_%d", next_temp++);
    int chars = 0;
    for (int i = 0; i < len; i++) chars += ((unsigned char)s[i] & 0xC0) != 0x80;
    buf_printf(&pool, "static gp_string %s = {{GP_IMMORTAL, 1, &gp_type_string}, %d, %d, 0, 0, %s};\n", name, len,
               chars, c_string(s, len));
    return arena_printf("(&%s)", name);
}

static const char *gen_int(int64_t v) {
    if (v == INT64_MIN) return "INT64_MIN";
    return arena_printf(v < 0 ? "(%" PRId64 "LL)" : "%" PRId64 "LL", v);
}

static const char *gen_real(double v, const Type *t) {
    const char *s = double_text(v);
    return t->kind == TY_FLOAT ? arena_printf("((float)%s)", s) : arena_printf(v < 0 ? "(%s)" : "%s", s);
}

static const char *const c_ops[] = {
    [OP_ADD] = "+", [OP_SUB] = "-", [OP_MUL] = "*", [OP_DIV] = "/", [OP_MOD] = "%",
    [OP_EQ] = "==", [OP_NE] = "!=", [OP_LT] = "<", [OP_LE] = "<=", [OP_GT] = ">", [OP_GE] = ">=",
    [OP_AND] = "&&", [OP_OR] = "||",
};

static const char *gen_arith(Op op, const Type *t, const char *a, const char *b, Span at) {
    if (t->kind == TY_INT && (op == OP_DIV || op == OP_MOD)) {
        const char *r = new_temp();
        emit("int64_t %s = %s(%s, %s, %s);", r, op == OP_DIV ? "gp_div" : "gp_mod", a, b, where(at));
        return r;
    }
    return arena_printf("(%s %s %s)", a, c_ops[op], b);
}

static const char *gen_part(const Expr *e, bool transient) {
    if (e->kind == EX_STRING)
        return arena_printf("gp_part_text(%s, %d)", c_string(e->str.text, e->str.len), e->str.len);
    if (e->type->kind == TY_ENUM) return arena_printf("%s_part(%s)", c_decl(e->type->decl), gen(e, transient).c);
    const char *kind = "string";
    switch (e->type->kind) {
    case TY_CHAR: kind = "char"; break;
    case TY_INT: kind = "int"; break;
    case TY_FLOAT: kind = "float"; break;
    case TY_DOUBLE: kind = "double"; break;
    case TY_BOOL: kind = "bool"; break;
    default: break;
    }
    return arena_printf("gp_part_%s(%s)", kind, gen(e, transient).c);
}

static Val gen_interp(const Expr *e) {
    int n = e->parts.len;
    VEC(const char *) parts = {0};
    for (int i = 0; i < n; i++) {
        bool last = true; // plus rien ne sera exécuté après cette lecture
        for (int j = i + 1; j < n; j++) last &= is_simple(e->parts.data[j]);
        vec_push(&parts, gen_part(e->parts.data[i], last));
    }
    Buf list = {0};
    for (int i = 0; i < n; i++) buf_printf(&list, "%s%s", i ? ", " : "", parts.data[i]);
    const char *t = new_temp();
    emit("gp_string *%s = gp_interp(%d, (gp_part[]){%s});", t, n, list.data);
    buf_free(&list);
    return own(&ty_string, t);
}

static Val gen_logical(const Expr *e, bool transient) {
    const char *a = gen(e->bin.lhs, transient).c;
    bool is_and = e->bin.op == OP_AND;
    // Essaie d'abord d'écrire « a && b » ; si b a besoin d'instructions, elles ne
    // doivent s'exécuter que selon la valeur de a : on passe alors par un if.
    size_t start = out->len;
    const char *t = new_temp();
    emit("bool %s = %s;", t, a);
    emit("if (%s%s) {", is_and ? "" : "!", t);
    size_t inner = out->len;
    int mark = temps.len;
    indent++;
    const char *b = gen(e->bin.rhs, transient).c;
    if (out->len == inner) {
        indent--;
        out->len = start;
        out->data[start] = '\0';
        return (Val){arena_printf("(%s %s %s)", a, c_ops[e->bin.op], b), false};
    }
    emit("%s = %s;", t, b);
    release_temps(mark);
    indent--;
    emit("}");
    return (Val){t, false};
}

static Val gen_binary(const Expr *e, bool transient) {
    Op op = e->bin.op;
    const Expr *l = e->bin.lhs, *r = e->bin.rhs;
    if (op == OP_AND || op == OP_OR) return gen_logical(e, transient);
    if (l->kind == EX_NULL || r->kind == EX_NULL) {
        const Expr *x = l->kind == EX_NULL ? r : l;
        const char *v = gen(x, transient).c;
        if (is_value_opt(x->type)) return (Val){arena_printf("(%s%s.has)", op == OP_EQ ? "!" : "", v), false};
        if (x->type->kind != TY_NULLABLE) return (Val){op == OP_NE ? "true" : "false", false}; // déjà testée
        return (Val){arena_printf("(%s %s NULL)", v, c_ops[op]), false};
    }
    // Un calcul est rendu sous forme d'expression C, évaluée là où l'appelant la
    // place : ses opérandes ne sont transitoires que si le résultat l'est aussi.
    const char *a = gen(l, transient && is_simple(r)).c;
    const char *b = gen(r, transient).c;
    if (l->type->kind == TY_STRING)
        return (Val){arena_printf("%sgp_string_eq(%s, %s)", op == OP_NE ? "!" : "", a, b), false};
    return (Val){gen_arith(op, l->type, a, b, e->span), false};
}

static Val gen_array(const Expr *e) {
    int n = e->elems.len;
    VEC(const char *) values = {0};
    for (int i = 0; i < n; i++) vec_push(&values, gen_owned(e->elems.data[i]));
    const char *t = new_temp(), *elem = c_type(e->type->elem);
    emit("gp_array *%s = gp_array_new(&%s_type, %d, sizeof(%s));", t, c_array(e->type), n, elem);
    for (int i = 0; i < n; i++) emit("((%s*)%s->data)[%d] = %s;", elem, t, i, values.data[i]);
    return own(e->type, t);
}

// --- Dictionnaires ----

// Suffixe des fonctions du runtime : une clé est soit une chaîne, soit un entier.
static const char *map_kind(const Type *map) { return map->key->kind == TY_STRING ? "text" : "int"; }

static const char *map_key(const Type *map, const char *m, const char *i) {
    if (map->key->kind == TY_STRING) return arena_printf("%s->keys[%s].s", m, i);
    return arena_printf("(%s)%s->keys[%s].i", c_type(map->key), m, i);
}

static const char *map_value(const Type *map, const char *m, const char *i) {
    return arena_printf("((%s*)%s->values)[%s]", c_type(map->elem), m, i);
}

static const char *emit_map_find(const Type *map, const char *m, const char *key) {
    const char *i = new_temp();
    emit("int64_t %s = gp_map_find_%s(%s, %s);", i, map_kind(map), m, key);
    return i;
}

// Range la valeur v, dont la référence est transmise au dictionnaire.
static void emit_map_set(const Type *map, const char *m, const char *key, const char *v) {
    const char *i = new_temp(), *place = map_value(map, m, i);
    emit("int64_t %s = gp_map_slot_%s(%s, %s, sizeof(%s));", i, map_kind(map), m, key, c_type(map->elem));
    if (!type_has_refs(map->elem)) {
        emit("%s = %s;", place, v);
        return;
    }
    const char *old = new_temp(); // à zéro pour une nouvelle clé
    emit("%s%s = %s;", c_type(map->elem), old, place);
    emit("%s = %s;", place, v);
    emit_release(map->elem, old, false);
}

static Val gen_map(const Expr *e) {
    const char *t = new_temp();
    emit("gp_map *%s = gp_map_new(&%s_type);", t, c_map(e->type));
    Val map = own(e->type, t);
    for (int i = 0; i < e->map.keys.len; i++) {
        const char *key = gen(e->map.keys.data[i], false).c;
        emit_map_set(e->type, t, key, gen_owned(e->map.values.data[i]));
    }
    return map;
}

static Val gen_map_get(const Expr *e, bool transient) {
    const Expr *base = e->index.base, *index = e->index.index;
    const Type *map = base->type;
    const char *m = gen(base, is_simple(index)).c, *key = gen(index, true).c;
    const char *i = emit_map_find(map, m, key), *t = new_temp(), *v = map_value(map, m, i);
    if (e->type != map->elem && is_value_opt(e->type)) v = arena_printf("(%s){true, %s}", c_opt(e->type->elem), v);
    emit("%s%s = %s;", c_type(e->type), t, c_null(e->type));
    emit("if (%s >= 0) %s = %s;", i, t, v);
    if (transient) return (Val){t, false};
    emit_retain(e->type, t);
    return own(e->type, t);
}

static Val gen_map_call(const Expr *e) {
    const Expr *receiver = e->call.receiver;
    const Type *map = receiver->type;
    const ExprList *args = &e->call.args;
    bool simple = true;
    for (int i = 0; i < args->len; i++) simple &= is_simple(args->data[i]);
    const char *m = gen(receiver, simple).c, *a[2] = {NULL, NULL}, *t = new_temp();
    for (int i = 0; i < args->len; i++) a[i] = gen(args->data[i], false).c;
    switch (e->call.builtin) {
    case BUILTIN_MAP_CONTAINS:
        return (Val){arena_printf("(%s >= 0)", emit_map_find(map, m, a[0])), false};
    case BUILTIN_MAP_GET: {
        const char *i = emit_map_find(map, m, a[0]);
        emit("%s%s = %s;", c_type(e->type), t, a[1]);
        emit("if (%s >= 0) %s = %s;", i, t, map_value(map, m, i));
        emit_retain(e->type, t);
        return own(e->type, t);
    }
    case BUILTIN_MAP_REMOVE: {
        const char *i = emit_map_find(map, m, a[0]);
        emit("if (%s >= 0) {", i);
        indent++;
        emit("%s->hashes[%s] = 0;", m, i);
        emit("%s->len--;", m);
        // Copiées d'abord : relâcher une valeur peut libérer d'autres objets.
        const char *key = new_temp(), *v = new_temp();
        emit("%s%s = %s;", c_type(map->key), key, map_key(map, m, i));
        emit("%s%s = %s;", c_type(map->elem), v, map_value(map, m, i));
        emit_release(map->key, key, false);
        emit_release(map->elem, v, false);
        indent--;
        emit("}");
        return (Val){arena_printf("(%s >= 0)", i), false};
    }
    case BUILTIN_MAP_KEYS: case BUILTIN_MAP_VALUES: {
        const char *elem = c_type(e->type->elem), *n = new_temp(), *i = new_temp(), *x = new_temp();
        emit("gp_array *%s = gp_array_new(&%s_type, %s->len, sizeof(%s));", t, c_array(e->type), m, elem);
        emit("for (int64_t %s = 0, %s = 0; %s < %s->used; %s++) {", i, n, i, m, i);
        indent++;
        emit("if (!%s->hashes[%s]) continue;", m, i);
        emit("%s%s = %s;", elem, x, e->call.builtin == BUILTIN_MAP_KEYS ? map_key(map, m, i) : map_value(map, m, i));
        emit_retain(e->type->elem, x);
        emit("((%s*)%s->data)[%s++] = %s;", elem, t, n, x);
        indent--;
        emit("}");
        return own(e->type, t);
    }
    default:
        emit("gp_map *%s = %s_copy(%s);", t, c_map(e->type), m);
        return own(e->type, t);
    }
}

// Suffixe des fonctions de tri et champ de gp_rank pour ce type de critère.
static const char *sort_kind(const Type *t) {
    return t->kind == TY_STRING ? "text" : t->kind == TY_INT || t->kind == TY_CHAR ? "int" : "real";
}
static const char *sort_field(const Type *t) {
    return t->kind == TY_STRING ? "s" : t->kind == TY_INT || t->kind == TY_CHAR ? "i" : "d";
}

static Val gen_sort(const Expr *e) { // éléments eux-mêmes comme critère
    const Type *elem = e->call.receiver->type->elem;
    const char *a = gen(e->call.receiver, true).c, *t = new_temp(), *r = new_temp(), *i = new_temp();
    emit("gp_array *%s = %s;", t, a);
    emit("gp_rank *%s = gp_ranks_new(%s->len);", r, t);
    emit("for (int64_t %s = 0; %s < %s->len; %s++) {", i, i, t, i);
    emit("    %s[%s].key.%s = ((%s*)%s->data)[%s];", r, i, sort_field(elem), c_type(elem), t, i);
    emit("    %s[%s].at = %s;", r, i, i);
    emit("}");
    emit("gp_sort_%s(%s, %s->len);", sort_kind(elem), r, t);
    emit("gp_array_arrange(%s, %s, %s->len, sizeof(%s), NULL);", t, r, t, c_type(elem));
    emit("free(%s);", r);
    return (Val){"", false};
}

// Méthodes dont l'argument est une expression : elle est écrite dans une boucle, sans
// appel. Elle peut contenir n'importe quel appel, qui peut lui-même modifier le tableau :
// la longueur et les éléments sont donc relus à chaque tour, et l'élément retenu.
static Val gen_lambda_call(const Expr *e) {
    const Lambda *lambda = e->call.args.data[0]->lambda;
    const Expr *expr = lambda->body;
    const Type *elem = e->call.receiver->type->elem, *type = expr->type;
    const char *x = c_local(lambda->params.data[0].local), *a = new_temp(), *r = new_temp(), *i = new_temp(), *n = NULL;
    Builtin b = e->call.builtin;
    const char *source = gen(e->call.receiver, false).c;
    emit("gp_array *%s = %s;", a, source);
    if (lambda->bound) { // la fonction ou l'objet à utiliser pour chaque élément
        const char *v = gen_owned(lambda->bound_value), *bound = c_local(lambda->bound);
        emit("%s%s = %s;", c_type(lambda->bound->type), bound, v);
        own(lambda->bound->type, bound);
    }
    switch (b) {
    case BUILTIN_SORT_BY:
        n = new_temp();
        emit("int64_t %s = %s->len;", n, a);
        emit("gp_rank *%s = gp_ranks_new(%s);", r, n);
        break;
    case BUILTIN_FILTER: case BUILTIN_MAP_EACH:
        emit("gp_array *%s = gp_array_new(&%s_type, 0, sizeof(%s));", r, c_array(e->type), c_type(e->type->elem));
        break;
    case BUILTIN_FIND: emit("%s%s = %s;", c_type(e->type), r, c_null(e->type)); break;
    default: emit("bool %s = %s;", r, b == BUILTIN_ALL ? "true" : "false"); break;
    }
    emit("for (int64_t %s = 0; %s < %s->len; %s++) {", i, i, a, i);
    indent++;
    if (n) emit("if (%s >= %s) break;", i, n); // signalé par gp_array_arrange
    emit("%s%s = ((%s*)%s->data)[%s];", c_type(elem), x, c_type(elem), a, i);
    emit_retain(elem, x);
    int mark = temps.len;
    if (b == BUILTIN_SORT_BY || b == BUILTIN_MAP_EACH) {
        const char *v = gen_owned(expr), *t = new_temp();
        emit("%s%s = %s;", c_type(type), t, v);
        release_temps(mark);
        emit_release(elem, x, false);
        if (n) {
            emit("%s[%s].key.%s = %s;", r, i, sort_field(type), t);
            emit("%s[%s].at = %s;", r, i, i);
        } else {
            emit("if (%s->len == %s->cap) gp_array_grow(%s, sizeof(%s));", r, r, r, c_type(type));
            emit("((%s*)%s->data)[%s->len++] = %s;", c_type(type), r, r, t);
        }
    } else {
        const char *c = gen_condition(expr);
        emit("if (%s%s) {", b == BUILTIN_ALL ? "!" : "", c);
        indent++;
        if (b == BUILTIN_FILTER) { // la référence de x passe au résultat
            emit("if (%s->len == %s->cap) gp_array_grow(%s, sizeof(%s));", r, r, r, c_type(elem));
            emit("((%s*)%s->data)[%s->len++] = %s;", c_type(elem), r, r, x);
            if (type_has_refs(elem)) emit("continue;");
        } else {
            if (b == BUILTIN_FIND)
                emit("%s = %s;", r, e->type != elem && is_value_opt(e->type)
                     ? arena_printf("(%s){true, %s}", c_opt(e->type->elem), x) : x);
            else {
                emit("%s = %s;", r, b == BUILTIN_ANY ? "true" : "false");
                emit_release(elem, x, false);
            }
            emit("break;");
        }
        indent--;
        emit("}");
        emit_release(elem, x, false);
    }
    indent--;
    emit("}");
    if (!n) return own(e->type, r);
    emit("gp_sort_%s(%s, %s->len == %s ? %s : 0);", sort_kind(type), r, a, n, n);
    emit("gp_array_arrange(%s, %s, %s, sizeof(%s), %s);", a, r, n, c_type(elem), where(e->span));
    if (type_has_refs(type)) emit("for (int64_t %s = 0; %s < %s; %s++) gp_release(%s[%s].key.s);", i, i, n, i, r, i);
    emit("free(%s);", r);
    return (Val){"", false};
}

static Val gen_array_edit(const Expr *e) { // insert, removeAt, slice
    const Expr *receiver = e->call.receiver;
    const ExprList *args = &e->call.args;
    const Type *elem = receiver->type->elem;
    bool simple = true;
    for (int i = 0; i < args->len; i++) simple &= is_simple(args->data[i]);
    const char *a = gen(receiver, simple).c, *type = c_type(elem), *t = new_temp();
    const char *i = gen(args->data[0], simple).c;
    if (e->call.builtin == BUILTIN_INSERT) {
        const char *v = gen_owned(args->data[1]), *at = new_temp();
        emit("int64_t %s = %s;", at, i);
        emit("gp_array_open(%s, %s, sizeof(%s), %s);", a, at, type, where(e->span));
        emit("((%s*)%s->data)[%s] = %s;", type, a, at, v);
        return (Val){"", false};
    }
    if (e->call.builtin == BUILTIN_REMOVE_AT) { // la référence du tableau passe à l'appelant
        const char *at = new_temp();
        emit("int64_t %s = %s;", at, i);
        emit("gp_check_index(%s, %s, %s);", at, a, where(e->span));
        emit("%s%s = ((%s*)%s->data)[%s];", type, t, type, a, at);
        emit("gp_array_close(%s, %s, sizeof(%s));", a, at, type);
        return own(e->type, t);
    }
    const char *end = args->len > 1 ? gen(args->data[1], false).c : arena_printf("%s->len", a);
    emit("gp_array *%s = gp_array_slice(%s, %s, %s, sizeof(%s), %s);", t, a, i, end, type, where(e->span));
    if (type_has_refs(elem)) {
        const char *k = new_temp();
        emit("for (int64_t %s = 0; %s < %s->len; %s++) {", k, k, t, k);
        indent++;
        emit_retain(elem, arena_printf("((%s*)%s->data)[%s]", type, t, k));
        indent--;
        emit("}");
    }
    return own(e->type, t);
}

static Val gen_array_search(const Expr *e) { // indexOf, contains
    const Expr *receiver = e->call.receiver, *arg = e->call.args.data[0];
    const Type *elem = receiver->type->elem;
    const char *a = gen(receiver, is_simple(arg)).c, *v = gen(arg, false).c;
    const char *x = new_temp(), *at = new_temp(), *i = new_temp();
    emit("%s%s = %s;", c_type(elem), x, v);
    emit("int64_t %s = -1;", at);
    emit("for (int64_t %s = 0; %s < %s->len && %s < 0; %s++)", i, i, a, at, i);
    const char *item = arena_printf("((%s*)%s->data)[%s]", c_type(elem), a, i);
    emit(elem->kind == TY_STRING ? "    if (gp_string_eq(%s, %s)) %s = %s;" : "    if (%s == %s) %s = %s;", item, x, at, i);
    if (e->call.builtin == BUILTIN_ARRAY_CONTAINS) return (Val){arena_printf("(%s >= 0)", at), false};
    return (Val){arena_printf("((gp_opt_int){%s >= 0, %s >= 0 ? %s : 0})", at, at, at), false};
}

static Val gen_array_call(const Expr *e) {
    const Expr *receiver = e->call.receiver;
    switch (e->call.builtin) {
    case BUILTIN_PUSH: case BUILTIN_POP: case BUILTIN_COPY: break;
    case BUILTIN_INSERT: case BUILTIN_REMOVE_AT: case BUILTIN_SLICE: return gen_array_edit(e);
    case BUILTIN_ARRAY_INDEX_OF: case BUILTIN_ARRAY_CONTAINS: return gen_array_search(e);
    case BUILTIN_SORT: return gen_sort(e);
    case BUILTIN_REVERSE:
        emit("gp_array_reverse(%s, sizeof(%s));", gen(receiver, true).c, c_type(receiver->type->elem));
        return (Val){"", false};
    case BUILTIN_JOIN: {
        const Expr *sep = e->call.args.data[0];
        const char *a = gen(receiver, is_simple(sep)).c, *s = gen(sep, true).c, *t = new_temp();
        emit("gp_string *%s = gp_array_join(%s, %s);", t, a, s);
        return own(e->type, t);
    }
    default: return gen_lambda_call(e);
    }
    const char *elem = c_type(receiver->type->elem);
    if (e->call.builtin == BUILTIN_PUSH) {
        const Expr *arg = e->call.args.data[0];
        const char *a = gen(receiver, is_simple(arg)).c, *v = gen_owned(arg);
        emit("if (%s->len == %s->cap) gp_array_grow(%s, sizeof(%s));", a, a, a, elem);
        emit("((%s*)%s->data)[%s->len++] = %s;", elem, a, a, v);
        return (Val){"", false};
    }
    const char *t = new_temp(), *a = gen(receiver, true).c;
    if (e->call.builtin == BUILTIN_POP) { // la référence du tableau passe à l'appelant
        emit("gp_check_pop(%s, %s);", a, where(e->span));
        emit("%s%s = ((%s*)%s->data)[--%s->len];", c_type(e->type), t, elem, a, a);
    } else {
        emit("gp_array *%s = %s_copy(%s);", t, c_array(e->type), a);
    }
    return own(e->type, t);
}

static Val gen_string_call(const Expr *e) {
    const ExprList *args = &e->call.args;
    bool simple = true;
    for (int i = 0; i < args->len; i++) simple &= is_simple(args->data[i]);
    const char *s = gen(e->call.receiver, simple).c, *a[2] = {NULL, NULL};
    for (int i = 0; i < args->len; i++) a[i] = gen(args->data[i], false).c;
    const char *call = NULL;
    switch (e->call.builtin) {
    case BUILTIN_SUBSTRING:
        call = arena_printf("substring(%s, %s, %s, %s)", s, a[0],
                            a[1] ? a[1] : arena_printf("gp_string_length(%s)", s), where(e->span));
        break;
    case BUILTIN_SPLIT:
        call = arena_printf("split(%s, %s, &%s_type, %s)", s, a[0], c_array(e->type), where(e->span));
        break;
    case BUILTIN_INDEX_OF: call = arena_printf("index_of(%s, %s)", s, a[0]); break;
    case BUILTIN_CONTAINS: call = arena_printf("contains(%s, %s)", s, a[0]); break;
    case BUILTIN_STARTS_WITH: call = arena_printf("starts_with(%s, %s)", s, a[0]); break;
    case BUILTIN_ENDS_WITH: call = arena_printf("ends_with(%s, %s)", s, a[0]); break;
    case BUILTIN_TRIM: call = arena_printf("trim(%s)", s); break;
    case BUILTIN_TO_INT: call = arena_printf("to_int(%s)", s); break;
    default: call = arena_printf("to_double(%s)", s); break;
    }
    const char *t = new_temp();
    emit("%s%s = gp_string_%s;", c_type(e->type), t, call);
    return own(e->type, t);
}

static const char *c_params(const Lambda *l) {
    const char *s = "gp_func *env";
    for (int i = 0; i < l->params.len; i++) {
        const Local *p = l->params.data[i].local;
        s = arena_printf("%s, %s%s", s, c_type(p->type), c_local(p));
    }
    return s;
}

// Type C d'une variable telle que la garde une fonction x => ...
static const char *c_captured(const Local *l) {
    return l->is_boxed ? arena_printf("gp_box_%d *", l->id) : c_type(l->type);
}

static void declare_box(const Local *l) {
    Buf *saved = out;
    int saved_indent = indent;
    out = &lambda_types;
    indent = 0;
    const char *name = arena_printf("gp_box_%d", l->id);
    emit("typedef struct { gp_obj head; %svalue; } %s;", c_type(l->type), name);
    bool refs = l->is_weak || type_has_refs(l->type);
    if (refs) {
        emit("static void %s_drop(void *object) {", name);
        indent++;
        emit_release(l->type, arena_printf("((%s *)object)->value", name), l->is_weak);
        indent--;
        emit("}");
    }
    const char *label = arena_printf("variable %s", l->name);
    emit("static gp_type %s_type = {%s, %s, 0};", name, c_string(label, (int)strlen(label)),
         refs ? arena_printf("%s_drop", name) : "NULL");
    vec_push(&lambda_infos, name);
    out = saved;
    indent = saved_indent;
}

// Écrit la fonction C de x => ... et la description de l'objet qui la représente.
static void gen_lambda_function(const Expr *e, const char *name, bool keeps) {
    const Lambda *l = e->lambda;
    const Type *ret = e->type->elem;
    Buf code = {0}, *saved_out = out;
    TrackedList saved_temps = temps, saved_locals = locals;
    int saved_indent = indent;
    bool saved_constructor = in_constructor;
    temps = locals = (TrackedList){0};
    in_constructor = false;

    out = &lambda_types;
    indent = 0;
    if (keeps) {
        emit("typedef struct {");
        indent++;
        emit("gp_func base;");
        if (l->uses_this) emit("%s *self;", c_decl(this_type->decl));
        for (int i = 0; i < l->captures.len; i++)
            emit("%s%s;", c_captured(l->captures.data[i]), c_local(l->captures.data[i]));
        indent--;
        emit("} %s;", name);
        emit("static void %s_drop(void *object) {", name);
        indent++;
        emit("%s *f = object;", name);
        if (l->uses_this) emit("gp_release(f->self);");
        for (int i = 0; i < l->captures.len; i++) {
            const Local *c = l->captures.data[i];
            const char *field = arena_printf("f->%s", c_local(c));
            if (c->is_boxed) emit("gp_release(%s);", field);
            else emit_release(c->type, field, false);
        }
        indent--;
        emit("}");
    }
    const char *label = arena_printf("fonction (%s:%d)", e->span.src->path, span_line(e->span));
    emit("static gp_type %s_type = {%s, %s, 0};", name, c_string(label, (int)strlen(label)),
         keeps ? arena_printf("%s_drop", name) : "NULL");
    emit("static %s%s_code(%s);", c_type(ret), name, c_params(l));
    vec_push(&lambda_infos, name);

    out = &code;
    emit("static %s%s_code(%s) {", c_type(ret), name, c_params(l));
    indent++;
    // Les variables gardées sont empruntées à la fonction, que l'appelant garde en vie.
    if (l->uses_this) emit("%s *self = ((%s *)env)->self;", c_decl(this_type->decl), name);
    for (int i = 0; i < l->captures.len; i++) {
        const Local *c = l->captures.data[i];
        emit("%s%s = ((%s *)env)->%s;", c_captured(c), c_local(c), name, c_local(c));
    }
    if (l->is_block) {
        indent--;
        gen_block(&l->block);
    } else {
        bool is_void = ret->kind == TY_VOID;
        const char *v = is_void ? gen(l->body, true).c : gen_owned(l->body);
        if (temps.len && !is_void) {
            const char *t = new_temp();
            emit("%s%s = %s;", c_type(ret), t, v);
            v = t;
        }
        release_temps(0);
        if (!is_void) emit("return %s;", v);
        indent--;
    }
    emit("}\n");
    buf_puts(&lambda_bodies, code.data);
    buf_free(&code);

    out = saved_out;
    temps = saved_temps;
    locals = saved_locals;
    indent = saved_indent;
    in_constructor = saved_constructor;
}

static Val gen_lambda(const Expr *e) {
    const Lambda *l = e->lambda;
    const char *name = arena_printf("gp_lambda_%d", number(&l->id, &last_lambda));
    bool keeps = l->captures.len || l->uses_this;
    gen_lambda_function(e, name, keeps);
    if (!keeps) { // rien à garder : un seul objet suffit
        buf_printf(&lambda_types, "static gp_func %s_value = {{GP_IMMORTAL, 1, &%s_type}, (void (*)(void))%s_code};\n",
                   name, name, name);
        return (Val){arena_printf("(&%s_value)", name), false};
    }
    const char *bound = l->bound ? gen_owned(l->bound_value) : NULL, *f = new_temp(), *t = new_temp();
    emit("%s *%s = gp_alloc(sizeof(%s), &%s_type);", name, f, name, name);
    emit("%s->base.code = (void (*)(void))%s_code;", f, name);
    if (l->uses_this) {
        emit("gp_retain(self);");
        emit("%s->self = self;", f);
    }
    for (int i = 0; i < l->captures.len; i++) {
        const Local *c = l->captures.data[i];
        const char *v = c == l->bound ? bound : c_local(c);
        if (c->is_boxed) emit("gp_retain(%s);", v);
        else if (v != bound) emit_retain(c->type, v);
        emit("%s->%s = %s;", f, c_local(c), v);
    }
    emit("gp_func *%s = &%s->base;", t, f);
    return own(e->type, t);
}

static Val gen_apply(const Expr *e) {
    const ExprList *args = &e->apply.args;
    const Type *type = e->apply.callee->type;
    const char *f = gen(e->apply.callee, false).c, *list = f, *types = "gp_func *";
    for (int i = 0; i < args->len; i++) {
        list = arena_printf("%s, %s", list, gen(args->data[i], false).c);
        types = arena_printf("%s, %s", types, c_type(type->params.data[i]));
    }
    const char *call = arena_printf("((%s(*)(%s))%s->code)(%s)", c_type(type->elem), types, f, list);
    if (type->elem->kind == TY_VOID) {
        emit("%s;", call);
        return (Val){"", false};
    }
    const char *t = new_temp();
    emit("%s%s = %s;", c_type(e->type), t, call);
    return own(e->type, t);
}

// Fichiers et système : un chemin ou un nom, parfois suivi d'un texte ou d'un tableau.
static Val gen_system_call(const Expr *e) {
    const ExprList *args = &e->call.args;
    const Expr *second = args->len > 1 ? args->data[1] : NULL;
    const char *name = args->len ? gen(args->data[0], !second || is_simple(second)).c : NULL, *call = NULL;
    const char *t = new_temp(), *content = second ? gen(second, true).c : NULL;
    switch (e->call.builtin) {
    case BUILTIN_READ_FILE: call = arena_printf("gp_read_file(%s)", name); break;
    case BUILTIN_READ_LINES: call = arena_printf("gp_read_lines(%s, &%s_type)", name, c_array(e->type->elem)); break;
    case BUILTIN_FILE_EXISTS: call = arena_printf("gp_file_exists(%s)", name); break;
    case BUILTIN_DELETE_FILE: call = arena_printf("gp_delete(%s, unlink)", name); break;
    case BUILTIN_DELETE_FOLDER: call = arena_printf("gp_delete(%s, rmdir)", name); break;
    case BUILTIN_CREATE_TEMP_FOLDER: call = "gp_create_temp_folder()"; break;
    case BUILTIN_GET_ENV: call = arena_printf("gp_get_env(%s)", name); break;
    case BUILTIN_RUN_PROGRAM: call = arena_printf("gp_run_program(%s, %s)", name, content); break;
    default:
        call = arena_printf("gp_write_file(%s, %s, \"%s\")", name, content,
                            e->call.builtin == BUILTIN_APPEND_FILE ? "ab" : "wb");
    }
    emit("%s%s = %s;", c_type(e->type), t, call);
    return own(e->type, t);
}

static Val gen_call(const Expr *e) {
    const ExprList *args = &e->call.args;
    if (e->call.builtin && e->call.receiver) {
        TypeKind kind = e->call.receiver->type->kind;
        return kind == TY_STRING ? gen_string_call(e) : kind == TY_MAP ? gen_map_call(e) : gen_array_call(e);
    }
    if (e->call.builtin == BUILTIN_READLINE) {
        if (args->len) emit("gp_print(%s);", gen(args->data[0], true).c);
        const char *t = new_temp();
        emit("gp_string *%s = gp_read_line();", t);
        return own(e->type, t);
    }
    if (e->call.builtin >= BUILTIN_READ_FILE && e->call.builtin <= BUILTIN_RUN_PROGRAM) return gen_system_call(e);
    if (e->call.builtin) {
        Builtin b = e->call.builtin;
        const char *print = b == BUILTIN_PRINTLN ? "gp_println" : b == BUILTIN_PRINTF ? "gp_print"
                          : b == BUILTIN_EPRINTLN ? "gp_eprintln" : "gp_eprint";
        emit("%s(%s);", print, args->len ? gen(args->data[0], true).c : "NULL");
        return (Val){"", false};
    }
    Buf list = {0};
    if (e->call.receiver) buf_puts(&list, gen(e->call.receiver, false).c);
    for (int i = 0; i < args->len; i++) {
        const char *a = gen(args->data[i], false).c;
        buf_printf(&list, "%s%s", list.len ? ", " : "", a);
    }
    const char *callee = c_method(e->call.method), *params = list.data ? list.data : "";
    Val v = {"", false};
    if (e->type->kind == TY_VOID) {
        emit("%s(%s);", callee, params);
    } else {
        const char *t = new_temp();
        emit("%s%s = %s(%s);", c_type(e->type), t, callee, params);
        v = own(e->type, t);
    }
    buf_free(&list);
    return v;
}

// Évalue la valeur par défaut d'un champ, prête à y être rangée.
static const char *gen_field_default(const Field *f) {
    const char *t = new_temp();
    emit("%s%s = %s_default_%d();", c_type(f->type), t, c_decl(f->owner), f->index);
    if (f->is_weak) { // l'objet par défaut n'a pas d'autre propriétaire
        emit("gp_weak_retain(%s);", t);
        emit("gp_release(%s);", t);
    }
    return t;
}

static Val gen_object(const Expr *e) {
    const TypeDecl *d = e->object.decl;
    const char **values = arena_alloc(((size_t)d->fields.len + 1) * sizeof *values);
    // Les valeurs sont évaluées dans l'ordre où elles sont écrites.
    for (int i = 0; i < e->object.fields.len; i++) {
        const FieldInit *fi = &e->object.fields.data[i];
        const char *v;
        if (fi->field->is_weak) {
            v = gen(fi->value, false).c;
            emit("gp_weak_retain(%s);", v);
        } else {
            v = gen_owned(fi->value);
        }
        values[fi->field->index] = v;
    }
    for (int i = 0; i < d->fields.len; i++) {
        const Field *f = d->fields.data[i];
        if (!values[i]) values[i] = f->init ? gen_field_default(f) : c_null(f->type);
    }
    const char *t = new_temp(), *type = c_decl(d);
    if (d->is_class) {
        emit("%s *%s = gp_alloc(sizeof(%s), &%s_type);", type, t, type, type);
        for (int i = 0; i < d->fields.len; i++)
            emit("%s->%s = %s;", t, c_field(d->fields.data[i]), values[i]);
        return own(&d->type, t);
    }
    Buf list = {0};
    for (int i = 0; i < d->fields.len; i++)
        buf_printf(&list, "%s.%s = %s", i ? ", " : "", c_field(d->fields.data[i]), values[i]);
    emit("%s %s = {%s};", type, t, list.data ? list.data : "0");
    buf_free(&list);
    return own(&d->type, t);
}

static Val gen_case(const Expr *e) {
    const EnumCase *c = e->case_.which;
    if (!c->owner->has_data) return (Val){arena_printf("%d", c->index), false};
    const char *type = c_decl(c->owner);
    if (!c->fields.len) return (Val){arena_printf("(&%s_case_%d)", type, c->index), false};
    VEC(const char *) values = {0};
    for (int i = 0; i < c->fields.len; i++) vec_push(&values, gen_owned(e->case_.args.data[i]));
    const char *t = new_temp();
    emit("%s *%s = gp_alloc(sizeof(%s), &%s_type);", type, t, type, type);
    emit("%s->tag = %d;", t, c->index);
    for (int i = 0; i < c->fields.len; i++)
        emit("%s->u.c%d.%s = %s;", t, c->index, c_field(c->fields.data[i]), values.data[i]);
    return own(e->type, t);
}

// --- Match ----

// Prépare les tests sur la valeur `v` : pour un enum, son tag est lu une fois, -1
// représentant null. Renvoie le nom C sur lequel portent les tests.
static const char *gen_match_key(const Type *type, const char *v) {
    const Type *t = without_null(type);
    if (t->kind != TY_ENUM) return v;
    const char *k = new_temp();
    const char *tag = arena_printf(is_data_enum(t) ? "%s->tag" : is_value_opt(type) ? "(int32_t)%s.value" : "%s", v);
    if (type->kind != TY_NULLABLE) emit("int32_t %s = %s;", k, tag);
    else emit("int32_t %s = %s%s ? %s : -1;", k, v, is_value_opt(type) ? ".has" : "", tag);
    return k;
}

static const char *gen_pattern(const Pattern *p, const Type *type, const char *key) {
    const Type *t = without_null(type);
    bool nullable = type->kind == TY_NULLABLE, opt = is_value_opt(type);
    if (t->kind == TY_ENUM) return arena_printf("%s == %d", key, p->kind == PAT_NULL ? -1 : p->which->index);
    if (p->kind == PAT_NULL) return arena_printf("!%s%s", key, opt ? ".has" : "");
    const char *x = gen(p->literal, true).c;
    const char *test = t->kind == TY_STRING ? arena_printf("gp_string_eq(%s, %s)", key, x)
                                            : arena_printf("%s%s == %s", key, opt ? ".value" : "", x);
    return nullable ? arena_printf("(%s%s && %s)", key, opt ? ".has" : "", test) : test;
}

// Ouvre le bloc C du cas i. Sema a vérifié que tout est traité : le dernier n'a donc
// pas besoin de test. Les données nommées sont empruntées à la valeur examinée.
static void open_arm(const Match *m, int i, const char *v, const char *key) {
    const Arm *arm = &m->arms.data[i];
    if (i == m->arms.len - 1) {
        emit(i ? "} else {" : "{");
    } else {
        Buf test = {0};
        for (int j = 0; j < arm->patterns.len; j++)
            buf_printf(&test, "%s%s", j ? " || " : "", gen_pattern(&arm->patterns.data[j], m->value->type, key));
        emit("%sif (%s) {", i ? "} else " : "", test.data);
        buf_free(&test);
    }
    indent++;
    for (int j = 0; j < arm->patterns.len; j++) {
        const Pattern *p = &arm->patterns.data[j];
        for (int k = 0; k < p->bindings.len; k++) {
            const Local *l = p->bindings.data[k].local;
            if (l) emit("%s%s = %s->u.c%d.%s;", c_type(l->type), c_local(l), v, p->which->index,
                        c_field(p->which->fields.data[k]));
        }
    }
}

static Val gen_match_value(const Expr *e) {
    const Match *m = e->match.match;
    const Type *type = m->value->type;
    const char *v = new_temp(), *r = new_temp(), *value = gen(m->value, false).c;
    emit("%s%s = %s;", c_type(type), v, value);
    const char *key = gen_match_key(type, v);
    emit("%s%s;", c_type(e->type), r);
    for (int i = 0; i < m->arms.len; i++) {
        open_arm(m, i, v, key);
        int mark = temps.len;
        const char *x = gen_owned(e->match.values.data[i]);
        emit("%s = %s;", r, x);
        release_temps(mark);
        indent--;
    }
    emit("}");
    return own(e->type, r);
}

static Val gen_if_value(const Expr *e) {
    const char *r = new_temp(), *test = gen_condition(e->cond.test);
    emit("%s%s;", c_type(e->type), r);
    emit("if (%s) {", test);
    for (int i = 0; i < 2; i++) {
        if (i) emit("} else {");
        int mark = temps.len;
        indent++;
        const char *x = gen_owned(e->cond.values.data[i]);
        emit("%s = %s;", r, x);
        release_temps(mark);
        indent--;
    }
    emit("}");
    return own(e->type, r);
}

static Val gen_convert(const Expr *e, bool transient) {
    const Type *to = e->type, *from = e->conv.value->type;
    Val v = gen(e->conv.value, transient);
    if (is_value_opt(to)) return (Val){arena_printf("((%s){true, %s})", c_opt(to->elem), v.c), false};
    if (to->kind == TY_NULLABLE || to == from) return v; // même représentation
    if (to->kind == TY_CHAR) {
        const char *t = new_temp();
        emit("uint32_t %s = gp_to_char(%s, %s);", t, v.c, where(e->span));
        return (Val){t, false};
    }
    if (from->kind == TY_CHAR) return (Val){arena_printf("((int64_t)%s)", v.c), false};
    if (to->kind == TY_INT) return (Val){arena_printf("gp_to_int(%s)", v.c), false};
    return (Val){arena_printf("((%s)%s)", to->kind == TY_FLOAT ? "float" : "double", v.c), false};
}

static Val gen_unwrap(const Expr *e, bool transient) {
    Val v = gen(e->operand, transient);
    const Type *t = e->operand->type;
    if (t->kind != TY_NULLABLE) return v; // sema l'avait déjà prouvé
    if (!v.owned && !is_simple(e->operand)) { // champ lu de façon transitoire
        const char *copy = new_temp();
        emit("%s%s = %s;", c_type(t), copy, v.c);
        v.c = copy;
    }
    bool opt = is_value_opt(t);
    emit("if (!%s%s) gp_panic(%s, \"valeur null utilisée avec « ! »\");", v.c, opt ? ".has" : "", where(e->span));
    // La valeur est empruntée au T?, qui reste en vie jusqu'à la fin de l'instruction.
    return opt ? (Val){arena_printf("%s.value", v.c), false} : v;
}

// `transient` : l'appelant consomme la valeur avant d'exécuter quoi que ce soit
// d'autre ; un champ peut alors être lu sans retenir de référence.
static Val gen(const Expr *e, bool transient) {
    switch (e->kind) {
    case EX_INT: return (Val){gen_int(e->ival), false};
    case EX_FLOAT: return (Val){gen_real(e->fval, e->type), false};
    case EX_BOOL: return (Val){e->bval ? "true" : "false", false};
    case EX_CHAR: return (Val){arena_printf("%" PRId64 "u", e->ival), false};
    case EX_NULL: return (Val){c_null(e->type), false};
    case EX_STRING: return (Val){gen_string_literal(e->str.text, e->str.len), false};
    case EX_THIS: return (Val){"self", false};
    case EX_INTERP: return gen_interp(e);
    case EX_LOCAL: case EX_FIELD: return gen_load(e, transient);
    case EX_INDEX: {
        if (e->index.base->type->kind == TY_ARRAY) return gen_load(e, transient);
        if (e->index.base->type->kind == TY_MAP) return gen_map_get(e, transient);
        const char *s = gen(e->index.base, is_simple(e->index.index)).c, *i = gen(e->index.index, true).c;
        const char *t = new_temp();
        emit("uint32_t %s = gp_string_at(%s, %s, %s);", t, s, i, where(e->span));
        return (Val){t, false};
    }
    case EX_ARRAY: return gen_array(e);
    case EX_MAP: return gen_map(e);
    case EX_LENGTH: {
        const char *t = new_temp(), *s = gen(e->operand, true).c;
        if (e->operand->type->kind == TY_STRING) emit("int64_t %s = gp_string_length(%s);", t, s);
        else emit("int64_t %s = %s->len;", t, s);
        return (Val){t, false};
    }
    case EX_CALL: return gen_call(e);
    case EX_APPLY: return gen_apply(e);
    case EX_LAMBDA: return gen_lambda(e);
    case EX_OBJECT: return gen_object(e);
    case EX_CASE: return gen_case(e);
    case EX_MATCH: return gen_match_value(e);
    case EX_IF: return gen_if_value(e);
    case EX_BINARY: return gen_binary(e, transient);
    case EX_UNARY:
        return (Val){arena_printf("(%s%s)", e->bin.op == OP_NOT ? "!" : "-", gen(e->bin.lhs, transient).c), false};
    case EX_UNWRAP: return gen_unwrap(e, transient);
    case EX_CONVERT: return gen_convert(e, transient);
    case EX_NAME: break;
    }
    fatal("erreur interne : expression non résolue");
}

// --- Instructions ---------------------------------------------------------------------------------

static void gen_stmt(const Stmt *s);

static void push_scope(Scope *s) {
    s->outer = scope;
    s->first = locals.len;
    s->continue_label = -1;
    scope = s;
}

static void pop_scope(bool ends) {
    if (!ends) release_locals(scope->first, NULL);
    locals.len = scope->first;
    scope = scope->outer;
}

static bool gen_stmts(const Block *b, Scope *s) { // renvoie true si la fin est inaccessible
    bool ends = false;
    push_scope(s);
    for (int i = 0; i < b->stmts.len && !ends; i++) {
        gen_stmt(b->stmts.data[i]);
        ends = b->stmts.data[i]->ends; // le code inaccessible n'est pas généré
    }
    pop_scope(ends);
    return ends;
}

static bool gen_block(const Block *b) {
    Scope s = {0};
    indent++;
    bool ends = gen_stmts(b, &s);
    indent--;
    return ends;
}

// Évalue une condition et relâche aussitôt ses temporaires.
static const char *gen_condition(const Expr *e) {
    int mark = temps.len;
    const char *c = gen(e, true).c;
    if (temps.len > mark) {
        const char *t = new_temp();
        emit("bool %s = %s;", t, c);
        release_temps(mark);
        c = t;
    }
    return c;
}

static void gen_let(const Stmt *s) {
    const Local *l = s->let.local;
    const char *name = c_local(l), *v;
    if (l->is_weak) {
        v = gen(s->let.init, false).c;
        emit("gp_weak_retain(%s);", v);
    } else {
        v = gen_owned(s->let.init);
    }
    if (!l->is_boxed) {
        emit("%s%s = %s;", c_type(l->type), name, v);
        track_local(name, l->type, l->is_weak);
        return;
    }
    declare_box(l);
    emit("gp_box_%d *%s = gp_alloc(sizeof(gp_box_%d), &gp_box_%d_type);", l->id, name, l->id, l->id);
    emit("%s->value = %s;", name, v);
    Tracked box = {.c = name, .type = l->type, .is_box = true};
    vec_push(&locals, box);
}

// Chaque tour d'un for a sa propre variable : une fonction créée pendant un tour garde
// celle de ce tour. Sans effet visible si aucune fonction n'a été gardée.
static void gen_fresh_box(const Local *l) {
    const char *name = c_local(l), *t = new_temp();
    emit("if (%s->head.rc > 1) {", name);
    indent++;
    emit("gp_box_%d *%s = gp_alloc(sizeof(gp_box_%d), &gp_box_%d_type);", l->id, t, l->id, l->id);
    emit("%s->value = %s->value;", t, name);
    if (l->is_weak) emit("gp_weak_retain(%s->value);", t);
    else emit_retain(l->type, arena_printf("%s->value", t));
    emit("gp_release(%s);", name);
    emit("%s = %s;", name, t);
    indent--;
    emit("}");
}

static void gen_assign(const Stmt *s) {
    const Expr *target = s->assign.target, *value = s->assign.value;
    const Type *t = target->type;
    if (target->kind == EX_INDEX && target->index.base->type->kind == TY_MAP) {
        const Expr *base = target->index.base, *index = target->index.index;
        const char *m = gen(base, is_simple(index) && is_simple(value)).c;
        const char *key = gen(index, is_simple(value)).c;
        emit_map_set(base->type, m, key, gen_owned(value));
        return;
    }
    // Ordre : l'objet cible, puis la valeur, puis la lecture-modification-écriture.
    Place place = gen_place(target, !is_simple(value));
    const char *p = place.c, *check = place.check ? place.check : "";
    if (s->assign.op != OP_NONE) {
        const char *v = gen(value, true).c;
        if (*check) emit("%s", check);
        if (t->kind == TY_STRING)
            emit("gp_string_append%s(&%s, %s);", value->type->kind == TY_CHAR ? "_char" : "", p, v);
        else emit("%s = %s;", p, gen_arith(s->assign.op, t, p, v, s->span));
        return;
    }
    bool weak = is_weak_place(target);
    if (!weak && !type_has_refs(t)) {
        const char *v = gen(value, true).c;
        if (*check) emit("%s", check);
        emit("%s = %s;", p, v);
        return;
    }
    const char *v;
    if (weak) {
        v = gen(value, false).c;
        emit("gp_weak_retain(%s);", v);
    } else {
        v = gen_owned(value);
    }
    // L'ancienne valeur est relâchée en dernier : elle peut contenir la nouvelle.
    const char *old = new_temp();
    if (*check) emit("%s", check);
    emit("%s%s = %s;", c_type(t), old, p);
    emit("%s = %s;", p, v);
    emit_release(t, old, weak);
}

static void gen_loop(const Stmt *s) {
    Scope outer = {0}, inner = {.is_loop = true};
    emit("{");
    indent++;
    push_scope(&outer); // la variable du for vit dans son propre bloc
    if (s->loop.init) gen_stmt(s->loop.init);
    emit("while (1) {");
    indent++;
    if (s->loop.cond) {
        const char *c = gen_condition(s->loop.cond);
        if (strcmp(c, "true")) emit("if (!%s) break;", c);
    }
    const Local *shared = s->loop.init && s->loop.init->kind == ST_LET && s->loop.init->let.local->is_boxed
                        ? s->loop.init->let.local : NULL;
    int label = s->loop.step || shared ? next_temp++ : -1;
    emit("{");
    indent++;
    push_scope(&inner);
    inner.continue_label = label;
    bool ends = false;
    for (int i = 0; i < s->loop.body.stmts.len && !ends; i++) {
        gen_stmt(s->loop.body.stmts.data[i]);
        ends = s->loop.body.stmts.data[i]->ends;
    }
    pop_scope(ends);
    indent--;
    emit("}");
    if (inner.label_used) emit("next_%d:;", label);
    if (shared) gen_fresh_box(shared);
    if (s->loop.step) gen_stmt(s->loop.step);
    indent--;
    emit("}");
    pop_scope(s->ends);
    indent--;
    emit("}");
}

static void gen_foreach(const Stmt *s) {
    Scope outer = {0}, inner = {.is_loop = true};
    const Local *l = s->each.local;
    const char *a = new_temp(), *i = new_temp(), *x = c_local(l);
    emit("{");
    indent++;
    push_scope(&outer);
    int mark = temps.len;
    const char *v = gen_owned(s->each.array); // gardé en vie pendant tout le parcours
    const Type *type = s->each.array->type;
    bool text = type->kind == TY_STRING, is_map = type->kind == TY_MAP;
    emit("%s%s = %s;", c_type(s->each.array->type), a, v);
    release_temps(mark);
    track_local(a, s->each.array->type, false);
    emit("int64_t %s = 0;", i);
    if (is_map) {
        emit("%s->walkers++;", a);
        locals.data[locals.len - 1].is_walked = true;
    }
    emit("while (%s < %s->%s) {", i, a, is_map ? "used" : "len"); // le corps peut modifier le tableau
    indent++;
    push_scope(&inner);
    if (is_map) {
        emit("if (!%s->hashes[%s]) { %s++; continue; }", a, i, i); // entrée supprimée
        emit("%s%s = %s;", c_type(l->type), x, map_key(type, a, i));
        const Local *vl = s->each.value_local;
        if (vl) {
            emit("%s%s = %s;", c_type(vl->type), c_local(vl), map_value(type, a, i));
            emit_retain(vl->type, c_local(vl));
            track_local(c_local(vl), vl->type, false);
        }
        emit("%s++;", i);
    } else if (text) emit("uint32_t %s = gp_utf8_next(%s->data, &%s);", x, a, i);
    else emit("%s%s = ((%s*)%s->data)[%s++];", c_type(l->type), x, c_type(l->type), a, i);
    emit_retain(l->type, x);
    track_local(x, l->type, false);
    bool ends = false;
    for (int k = 0; k < s->each.body.stmts.len && !ends; k++) {
        gen_stmt(s->each.body.stmts.data[k]);
        ends = s->each.body.stmts.data[k]->ends;
    }
    pop_scope(ends);
    indent--;
    emit("}");
    pop_scope(false);
    indent--;
    emit("}");
}

static void gen_match(const Stmt *s) {
    const Match *m = s->match;
    const Expr *value = m->value;
    const char *v = new_temp();
    Scope outer = {0};
    emit("{");
    indent++;
    push_scope(&outer);
    int mark = temps.len;
    if (value->kind == EX_LOCAL && !value->local->is_var) {
        emit("%s%s = %s;", c_type(value->type), v, gen(value, true).c); // rien ne peut la modifier
    } else {
        const char *x = gen_owned(value); // gardée en vie : un cas peut modifier la variable
        emit("%s%s = %s;", c_type(value->type), v, x);
        track_local(v, value->type, false);
    }
    release_temps(mark);
    const char *key = gen_match_key(value->type, v);
    for (int i = 0; i < m->arms.len; i++) {
        const Stmt *arm = m->arms.data[i].body;
        open_arm(m, i, v, key);
        indent--;
        if (arm->kind == ST_BLOCK) {
            gen_block(&arm->block);
        } else {
            indent++;
            gen_stmt(arm);
            indent--;
        }
    }
    emit("}");
    pop_scope(s->ends);
    indent--;
    emit("}");
}

static void gen_jump(bool is_break) {
    Scope *s = scope;
    while (!s->is_loop) s = s->outer;
    release_locals(s->first, NULL);
    if (is_break) emit("break;");
    else if (s->continue_label < 0) emit("continue;");
    else {
        s->label_used = true;
        emit("goto next_%d;", s->continue_label);
    }
}

static void gen_return(const Stmt *s, int mark) {
    if (!s->expr) {
        release_locals(0, NULL);
        emit(in_constructor ? "return self;" : "return;");
        return;
    }
    const Expr *e = s->expr;
    const char *moved = NULL, *v;
    // Renvoyer une variable locale transmet sa référence sans toucher au compteur. Un
    // paramètre, une donnée de motif ou une variable d'une fonction englobante est emprunté.
    if (e->kind == EX_LOCAL && !e->local->is_weak && !e->local->is_boxed)
        for (int i = 0; i < locals.len; i++)
            if (!strcmp(locals.data[i].c, c_local(e->local))) moved = locals.data[i].c;
    v = moved ? gen_place(e, false).c : gen_owned(e);
    if (temps.len > mark || locals.len > (moved ? 1 : 0)) {
        const char *t = new_temp();
        emit("%s%s = %s;", c_type(e->type), t, v);
        release_temps(mark);
        release_locals(0, moved);
        v = t;
    }
    emit("return %s;", v);
}

static void gen_if(const Stmt *s) {
    const char *c = gen_condition(s->if_.cond);
    emit("if (%s) {", c);
    gen_block(&s->if_.then);
    if (s->if_.otherwise) {
        emit("} else {");
        indent++;
        gen_stmt(s->if_.otherwise);
        indent--;
    }
    emit("}");
}

static void gen_stmt(const Stmt *s) {
    int mark = temps.len;
    if (opts.debug) {
        const char *path = s->span.src->path;
        buf_printf(out, "#line %d %s\n", span_line(s->span), c_string(path, (int)strlen(path)));
    }
    switch (s->kind) {
    case ST_LET: gen_let(s); break;
    case ST_ASSIGN: gen_assign(s); break;
    case ST_EXPR: gen(s->expr, true); break;
    case ST_BLOCK:
        emit("{");
        gen_block(&s->block);
        emit("}");
        break;
    case ST_IF: gen_if(s); break;
    case ST_WHILE: case ST_FOR: gen_loop(s); break;
    case ST_FOREACH: gen_foreach(s); break;
    case ST_MATCH: gen_match(s); break;
    case ST_RETURN: gen_return(s, mark); break;
    case ST_BREAK: gen_jump(true); break;
    case ST_CONTINUE: gen_jump(false); break;
    }
    release_temps(mark);
}

// --- Déclarations ------------------------------------------------------------------------------------

static const char *method_header(const Method *m) {
    Buf b = {0};
    buf_printf(&b, "static %s%s(", c_type(m->ret), c_method(m));
    bool self = m->owner && !m->is_constructor;
    if (self) buf_printf(&b, "%s *self", c_decl(m->owner));
    for (int i = 0; i < m->params.len; i++) {
        const Local *l = m->params.data[i].local;
        buf_printf(&b, "%s%s%s", i || self ? ", " : "", c_type(l->type), c_local(l));
    }
    if (!self && !m->params.len) buf_puts(&b, "void");
    buf_puts(&b, ")");
    const char *r = arena_strndup(b.data, b.len);
    buf_free(&b);
    return r;
}

static void gen_method(const Method *m) {
    emit("%s {", method_header(m));
    in_constructor = m->is_constructor;
    this_type = m->owner ? &m->owner->type : NULL;
    indent++;
    if (in_constructor) {
        // Les champs partent de zéro, ce que les affectations peuvent relâcher sans
        // risque ; sema garantit qu'aucun n'est lu avant d'avoir sa vraie valeur.
        const char *type = c_decl(m->owner);
        emit("%s *self = gp_alloc(sizeof(%s), &%s_type);", type, type, type);
        emit("memset((char *)self + sizeof(gp_obj), 0, sizeof(%s) - sizeof(gp_obj));", type);
        for (int i = 0; i < m->owner->fields.len; i++) {
            const Field *f = m->owner->fields.data[i];
            if (!f->init) continue;
            const char *v = gen_field_default(f);
            emit("self->%s = %s;", c_field(f), v);
        }
    }
    indent--;
    bool ends = gen_block(&m->body);
    if (in_constructor && !ends) emit("    return self;");
    emit("}\n");
    in_constructor = false;
}

// Les enums sans données sont déclarés en premier : une struct peut en contenir.
static void gen_plain_enum(const TypeDecl *d) {
    const char *name = c_decl(d);
    emit("typedef int32_t %s;", name);
    emit("typedef struct { bool has; %s value; } %s;", name, c_opt(&d->type));
    emit("static gp_part %s_part(%s v) {", name, name);
    indent++;
    emit("switch (v) {");
    for (int i = 0; i < d->cases.len; i++) {
        int len = (int)strlen(d->cases.data[i]->name);
        emit("%s: return gp_part_text(%s, %d);", i == d->cases.len - 1 ? "default" : arena_printf("case %d", i),
             c_string(d->cases.data[i]->name, len), len);
    }
    emit("}");
    indent--;
    emit("}\n");
}

static void gen_type(const TypeDecl *d) {
    const char *name = c_decl(d);
    if (d->is_enum) {
        emit("struct %s {", name);
        indent++;
        emit("gp_obj head;");
        emit("int32_t tag;");
        emit("union {");
        indent++;
        for (int i = 0; i < d->cases.len; i++) {
            const EnumCase *c = d->cases.data[i];
            if (!c->fields.len) continue;
            emit("struct {");
            indent++;
            for (int j = 0; j < c->fields.len; j++)
                emit("%s%s;", c_type(c->fields.data[j]->type), c_field(c->fields.data[j]));
            indent--;
            emit("} c%d;", i);
        }
        indent--;
        emit("} u;");
        indent--;
        emit("};\n");
        return;
    }
    emit("struct %s {", name);
    indent++;
    if (d->is_class) emit("gp_obj head;");
    else if (!d->fields.len) emit("char empty;"); // le C n'a pas de struct vide
    for (int i = 0; i < d->fields.len; i++)
        emit("%s%s;", c_type(d->fields.data[i]->type), c_field(d->fields.data[i]));
    indent--;
    emit("};\n");
    if (!d->is_class) emit("typedef struct { bool has; %s value; } %s;\n", name, c_opt(&d->type));
}

// Fonctions qui retiennent ou relâchent les références contenues dans un type.
static void gen_type_refs(const TypeDecl *d) {
    const char *name = c_decl(d);
    if (d->is_enum) {
        if (d->has_refs) {
            emit("static void %s_drop(void *object) {", name);
            indent++;
            emit("%s *self = object;", name);
            emit("switch (self->tag) {");
            for (int i = 0; i < d->cases.len; i++) {
                const EnumCase *c = d->cases.data[i];
                emit("case %d:", i);
                indent++;
                for (int j = 0; j < c->fields.len; j++)
                    emit_release(c->fields.data[j]->type, arena_printf("self->u.c%d.%s", i, c_field(c->fields.data[j])),
                                 false);
                emit("break;");
                indent--;
            }
            emit("}");
            indent--;
            emit("}");
        }
        emit("static gp_type %s_type = {%s, %s, 0};", name, c_string(type_name(&d->type), (int)strlen(type_name(&d->type))),
             d->has_refs ? arena_printf("%s_drop", name) : "NULL");
        for (int i = 0; i < d->cases.len; i++)
            if (!d->cases.data[i]->fields.len)
                emit("static %s %s_case_%d = {{GP_IMMORTAL, 1, &%s_type}, %d};", name, name, i, name, i);
        return;
    }
    if (d->is_class) {
        if (d->has_refs) {
            emit("static void %s_drop(void *object) {", name);
            indent++;
            emit("%s *self = object;", name);
            for (int i = 0; i < d->fields.len; i++) {
                const Field *f = d->fields.data[i];
                emit_release(f->type, arena_printf("self->%s", c_field(f)), f->is_weak);
            }
            indent--;
            emit("}");
        }
        emit("static gp_type %s_type = {%s, %s, 0};\n", name, c_string(type_name(&d->type), (int)strlen(type_name(&d->type))),
             d->has_refs ? arena_printf("%s_drop", name) : "NULL");
        return;
    }
    if (!d->has_refs) return;
    for (int pass = 0; pass < 2; pass++) {
        emit("static inline void %s_%s(%s v) {", name, pass ? "release" : "retain", name);
        indent++;
        for (int i = 0; i < d->fields.len; i++) {
            const Field *f = d->fields.data[i];
            const char *v = arena_printf("v.%s", c_field(f));
            if (pass) emit_release(f->type, v, false);
            else emit_retain(f->type, v);
        }
        indent--;
        emit("}\n");
    }
}

static void gen_array_type(const Type *t) {
    const char *name = c_array(t), *elem = c_type(t->elem);
    bool refs = type_has_refs(t->elem);
    const char *item = arena_printf("((%s*)a->data)[i]", elem);
    emit("static void %s_drop(void *object) {", name);
    indent++;
    emit("gp_array *a = object;");
    if (refs) {
        emit("for (int64_t i = 0; i < a->len; i++) {");
        indent++;
        emit_release(t->elem, item, false);
        indent--;
        emit("}");
    }
    emit("free(a->data);");
    indent--;
    emit("}");
    const char *label = type_name(t);
    emit("static gp_type %s_type = {%s, %s_drop, 0};", name, c_string(label, (int)strlen(label)), name);
    emit("static gp_array *%s_copy(const gp_array *source) {", name);
    indent++;
    emit("gp_array *a = gp_array_clone(source, sizeof(%s));", elem);
    if (refs) {
        emit("for (int64_t i = 0; i < a->len; i++) {");
        indent++;
        emit_retain(t->elem, item);
        indent--;
        emit("}");
    }
    emit("return a;");
    indent--;
    emit("}\n");
}

static void gen_map_type(const Type *t) {
    const char *name = c_map(t), *key = map_key(t, "m", "i"), *value = map_value(t, "m", "i");
    bool refs = type_has_refs(t->elem) || type_has_refs(t->key);
    const char *label = type_name(t);
    for (int pass = 0; pass < 2; pass++) {
        if (pass == 0) {
            emit("static void %s_drop(void *object) {", name);
            emit("    gp_map *m = object;");
        } else {
            emit("static gp_type %s_type = {%s, %s_drop, 0};", name, c_string(label, (int)strlen(label)), name);
            emit("static gp_map *%s_copy(const gp_map *source) {", name);
            emit("    gp_map *m = gp_map_clone(source, sizeof(%s));", c_type(t->elem));
        }
        indent++;
        if (refs) {
            emit("for (int64_t i = 0; i < m->used; i++) {");
            indent++;
            emit("if (!m->hashes[i]) continue;");
            if (pass) {
                emit_retain(t->key, key);
                emit_retain(t->elem, value);
            } else {
                emit_release(t->key, key, false);
                emit_release(t->elem, value, false);
            }
            indent--;
            emit("}");
        }
        emit(pass ? "return m;" : "gp_map_free(m);");
        indent--;
        emit("}");
    }
}

static void gen_default(const TypeDecl *d, const Field *f) {
    emit("static %s%s_default_%d(void) {", c_type(f->type), c_decl(d), f->index);
    indent++;
    const char *v = gen_owned(f->init), *t = new_temp();
    emit("%s%s = %s;", c_type(f->type), t, v);
    release_temps(0);
    emit("return %s;", t);
    indent--;
    emit("}\n");
}

static void gen_main(const Program *prog) {
    bool takes_args = prog->main->params.len > 0;
    emit("int main(%s) {", takes_args ? "int argc, char **argv" : "void");
    indent++;
    const char *call = c_method(prog->main), *args = takes_args ? "args" : "";
    if (takes_args) emit("gp_array *args = gp_program_args(argc, argv, &%s_type);", c_array(prog->main->params.data[0].local->type));
    if (prog->main->ret->kind == TY_INT) emit("int code = (int)%s(%s);", call, args);
    else emit("%s(%s);", call, args);
    if (takes_args) emit("gp_release(args);");
    if (opts.leak_check) {
        Buf types = {0};
        buf_puts(&types, "&gp_type_string");
        int n = 1;
        for (int i = 0; i < prog->types.len; i++)
            if (prog->types.data[i]->is_class || prog->types.data[i]->has_data) {
                buf_printf(&types, ", &%s_type", c_decl(prog->types.data[i]));
                n++;
            }
        for (int i = 0; i < arrays.len; i++, n++) buf_printf(&types, ", &%s_type", c_array(arrays.data[i]));
        for (int i = 0; i < maps.len; i++, n++) buf_printf(&types, ", &%s_type", c_map(maps.data[i]));
        for (int i = 0; i < lambda_infos.len; i++, n++) buf_printf(&types, ", &%s_type", lambda_infos.data[i]);
        emit("gp_report_leaks((gp_type *const[]){%s}, %d);", types.data, n);
        buf_free(&types);
    }
    emit("return %s;", prog->main->ret->kind == TY_INT ? "code" : "0");
    indent--;
    emit("}");
}

void codegen(const Program *prog, CodegenOptions options, Buf *result) {
    opts = options;
    int types = prog->types.len;
    TypeDecl *const *type = prog->types.data;

    out = result;
    emit("// Généré par Gallop " GALLOP_VERSION ". À compiler avec : cc -O2 -fwrapv -w fichier.c -lm");
    if (opts.leak_check) emit("#define GP_LEAK_CHECK");
    buf_puts(out, gallop_runtime);
    emit("\n// ===== Programme =====\n");
    #define IS_PLAIN_ENUM(d) ((d)->is_enum && !(d)->has_data)
    for (int i = 0; i < types; i++)
        if (IS_PLAIN_ENUM(type[i])) gen_plain_enum(type[i]);
        else emit("typedef struct %s %s;", c_decl(type[i]), c_decl(type[i]));
    for (int i = 0; i < types; i++) if (!IS_PLAIN_ENUM(type[i])) gen_type(type[i]);
    for (int i = 0; i < types; i++) if (!IS_PLAIN_ENUM(type[i])) gen_type_refs(type[i]);
    for (int i = 0; i < types; i++) {
        for (int j = 0; j < type[i]->fields.len; j++)
            if (type[i]->fields.data[j]->init)
                emit("static %s%s_default_%d(void);", c_type(type[i]->fields.data[j]->type), c_decl(type[i]), j);
        for (int j = 0; j < type[i]->constructors.len; j++) emit("%s;", method_header(type[i]->constructors.data[j]));
        for (int j = 0; j < type[i]->methods.len; j++) emit("%s;", method_header(type[i]->methods.data[j]));
    }
    for (int i = 0; i < prog->methods.len; i++) emit("%s;", method_header(prog->methods.data[i]));

    // Les littéraux, les types T[] et les fonctions x => ... découverts en générant les méthodes doivent les précéder.
    out = &body;
    for (int i = 0; i < types; i++) {
        for (int j = 0; j < type[i]->fields.len; j++)
            if (type[i]->fields.data[j]->init) gen_default(type[i], type[i]->fields.data[j]);
        for (int j = 0; j < type[i]->constructors.len; j++) gen_method(type[i]->constructors.data[j]);
        for (int j = 0; j < type[i]->methods.len; j++) gen_method(type[i]->methods.data[j]);
    }
    for (int i = 0; i < prog->methods.len; i++) gen_method(prog->methods.data[i]);
    gen_main(prog);

    out = result;
    buf_puts(out, "\n");
    for (int i = 0; i < arrays.len; i++) gen_array_type(arrays.data[i]);
    for (int i = 0; i < maps.len; i++) gen_map_type(maps.data[i]);
    if (pool.data) buf_puts(out, pool.data);
    if (lambda_types.data) buf_puts(out, lambda_types.data);
    buf_puts(out, "\n");
    if (lambda_bodies.data) buf_puts(out, lambda_bodies.data);
    buf_puts(out, body.data);
    buf_free(&pool);
    buf_free(&lambda_types);
    buf_free(&lambda_bodies);
    buf_free(&body);
}
