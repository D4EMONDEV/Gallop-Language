#include "sema.h"

#include <math.h>
#include <string.h>

Type ty_error = {.kind = TY_ERROR}, ty_void = {.kind = TY_VOID}, ty_null = {.kind = TY_NULL},
     ty_bool = {.kind = TY_BOOL}, ty_char = {.kind = TY_CHAR}, ty_int = {.kind = TY_INT}, ty_float = {.kind = TY_FLOAT},
     ty_double = {.kind = TY_DOUBLE}, ty_string = {.kind = TY_STRING},
     ty_untyped = {.kind = TY_UNTYPED}, ty_lambda = {.kind = TY_LAMBDA};

typedef struct Loop {
    struct Loop *outer;
    bool has_break;
} Loop;

typedef VEC(Local *) LocalList;

static Program *prog;
static Module *here;                     // fichier en cours d'analyse
static Method *method;                   // méthode en cours d'analyse, ou NULL
static Lambda *lambda;                   // fonction x => ... en cours d'analyse, ou NULL
static LocalList scope;                  // variables visibles, de la plus ancienne à la plus récente
static Loop *loop;

// Dans un constructeur : champs de l'objet en construction, par indice.
static bool *field_set;        // a reçu une valeur sur tous les chemins
static bool *field_maybe_set;  // a pu en recevoir une sur au moins un chemin
static const Expr *init_target; // cible de l'affectation simple en cours
static const Expr *stored_value; // valeur rangée telle quelle dans le champ `stored_field`
static int stored_field;

// Lectures d'une « var » de type T? comme si elle était un T, parce qu'un test l'a
// prouvé. C'est faux si une fonction x => ... peut la modifier entre-temps. Quand cette
// fonction est écrite plus haut, on le sait déjà et la variable reste un T?. Écrite plus
// bas, elle ne compte que si la lecture peut avoir lieu après sa création : dans une
// même boucle, ou dans une autre fonction. On note donc les lectures pour les revoir.
typedef struct {
    Local *local;
    Span span;
    bool captured; // lue par une fonction x => ... qui ne l'a pas déclarée
    bool settled;  // sans danger, ou déjà signalée
} Narrowed;
static VEC(Narrowed) narrowed;
static const char *let_name; // variable dont on analyse la valeur initiale

static void check_expr(Expr *e);
static bool check_match(Match *m, ExprList *values);
static void check_value(Expr *e);
static bool check_block(Block *b);
static bool check_stmt(Stmt *s);
static bool check_stmts(Block *b, int names_from);
static bool check_not_null(Expr *base);
static Type *unify_values(ExprList *values, Span at, const char *what);
static const char *null_advice(const Expr *e);
static int lambda_cost(const Expr *e, const Type *t);
static void adapt_lambda(Expr *e, Type *t);
static void explain_lambda(Expr *e, Type *t, const char *what);

// --- Types ----------------------------------------------------------------------------

static const char *elem_name(const Type *t) { // ((int) => bool)[] : tableau de fonctions
    return t->elem->kind == TY_FUNC ? arena_printf("(%s)", type_name(t->elem)) : type_name(t->elem);
}

const char *type_name(const Type *t) {
    switch (t->kind) {
    case TY_ERROR: return "?";
    case TY_VOID: return "void";
    case TY_NULL: return "null";
    case TY_BOOL: return "bool";
    case TY_CHAR: return "char";
    case TY_INT: return "int";
    case TY_FLOAT: return "float";
    case TY_DOUBLE: return "double";
    case TY_STRING: return "string";
    case TY_STRUCT: case TY_CLASS: case TY_ENUM: return t->decl->label ? t->decl->label : t->decl->name;
    case TY_NULLABLE: return arena_printf("%s?", elem_name(t));
    case TY_ARRAY: return arena_printf("%s[]", elem_name(t));
    case TY_MAP: return arena_printf("%s[%s]", elem_name(t), type_name(t->key));
    case TY_FUNC: {
        const char *s = "(";
        for (int i = 0; i < t->params.len; i++) s = arena_printf("%s%s%s", s, i ? ", " : "", type_name(t->params.data[i]));
        return arena_printf("%s) => %s", s, type_name(t->elem));
    }
    case TY_UNTYPED: return "[]";
    case TY_LAMBDA: return "fonction";
    }
    return "?";
}

Type *underlying(Type *t) { return t->kind == TY_NULLABLE ? t->elem : t; }

static bool is_nullable(const Type *t) { return t->kind == TY_NULLABLE; }

bool type_has_refs(const Type *t) {
    if (is_nullable(t)) return type_has_refs(t->elem);
    return t->kind == TY_STRING || t->kind == TY_CLASS || t->kind == TY_ARRAY || t->kind == TY_MAP || t->kind == TY_FUNC
        || (t->kind == TY_STRUCT && t->decl->has_refs) || (t->kind == TY_ENUM && t->decl->has_data);
}

static bool is_numeric(const Type *t) {
    return t->kind == TY_INT || t->kind == TY_FLOAT || t->kind == TY_DOUBLE;
}

static bool is_printable(const Type *t) {
    return is_numeric(t) || t->kind == TY_BOOL || t->kind == TY_CHAR || t->kind == TY_STRING || t->kind == TY_ERROR
        || (t->kind == TY_ENUM && !t->decl->has_data);
}

static Type *array_of(Type *elem) {
    if (!elem->array) {
        Type *t = NEW(Type);
        t->kind = TY_ARRAY;
        t->elem = elem;
        elem->array = t;
    }
    return elem->array;
}

static Type *map_of(Type *key, Type *elem) {
    for (int i = 0; i < prog->maps.len; i++)
        if (prog->maps.data[i]->key == key && prog->maps.data[i]->elem == elem) return prog->maps.data[i];
    Type *t = NEW(Type);
    t->kind = TY_MAP;
    t->key = key;
    t->elem = elem;
    vec_push(&prog->maps, t);
    return t;
}

static Type *func_of(Type *const *params, int n, Type *ret) {
    for (int i = 0; i < prog->funcs.len; i++) {
        Type *t = prog->funcs.data[i];
        bool same = t->elem == ret && t->params.len == n;
        for (int j = 0; same && j < n; j++) same = t->params.data[j] == params[j];
        if (same) return t;
    }
    Type *t = NEW(Type);
    t->kind = TY_FUNC;
    t->elem = ret;
    for (int i = 0; i < n; i++) vec_push(&t->params, params[i]);
    vec_push(&prog->funcs, t);
    return t;
}

// Une clé est une valeur simple et immuable. Pas de décimaux : nan != nan, et 0.1 + 0.2
// ne retrouverait pas 0.3.
static bool check_key_type(const Type *t, Span span) {
    if (t == &ty_error) return false;
    if (t == &ty_string || t == &ty_int || t == &ty_char || t == &ty_bool || (t->kind == TY_ENUM && !t->decl->has_data))
        return true;
    diag_error(span, "une clé de dictionnaire est de type string, int, char, bool ou enum sans données, pas « %s »",
               type_name(t));
    return false;
}

static Type *nullable_of(Type *t) {
    if (!t->opt) {
        t->opt = NEW(Type);
        t->opt->kind = TY_NULLABLE;
        t->opt->elem = t;
    }
    return t->opt;
}

// --- Fichiers -----------------------------------------------------------------------
// Un fichier voit ses déclarations et celles, non « private », des fichiers qu'il importe
// lui-même. Un même nom peut venir de deux fichiers : ce n'est une erreur que s'il est utilisé.

static bool visible(const Module *declared_in, bool is_private) {
    if (declared_in == here) return true;
    for (int i = 0; i < here->imports.len && !is_private; i++)
        if (here->imports.data[i].module == declared_in) return true;
    return false;
}

// Dresse, pour chaque fichier, la liste de ce qu'il peut utiliser.
static void list_visible(void) {
    for (int i = 0; i < prog->modules.len; i++) {
        here = prog->modules.data[i];
        for (int j = 0; j < prog->types.len; j++) {
            TypeDecl *d = prog->types.data[j];
            if (visible(d->module, d->is_private)) vec_push(&here->types, d);
        }
        for (int j = 0; j < prog->methods.len; j++) {
            Method *m = prog->methods.data[j];
            if (visible(m->module, m->is_private)) vec_push(&here->methods, m);
        }
    }
    for (int i = 0; i < prog->types.len; i++) // deux types différents ne doivent pas s'afficher pareil
        for (int j = 0; j < prog->types.len; j++) {
            TypeDecl *a = prog->types.data[i], *b = prog->types.data[j];
            if (a->module != b->module && !strcmp(a->name, b->name))
                a->label = arena_printf("%s (%s)", a->name, a->module->file);
        }
}

static TypeDecl *find_type(const char *name) {
    for (int i = 0; i < here->types.len; i++)
        if (!strcmp(here->types.data[i]->name, name)) return here->types.data[i];
    return NULL;
}

// Le type de ce nom déclaré dans le fichier courant, ou NULL.
static TypeDecl *own_type(const char *name) {
    for (int i = 0; i < here->types.len; i++)
        if (here->types.data[i]->module == here && !strcmp(here->types.data[i]->name, name)) return here->types.data[i];
    return NULL;
}

static void report_ambiguous(const char *name, Span at, const Module *a, Span a_span, const Module *b, Span b_span) {
    diag_error(at, "« %s » est déclaré dans %s et dans %s ; renommez l'un des deux, ou rendez-le « private »",
               name, a->file, b->file);
    diag_note(a_span, "dans %s", a->file);
    diag_note(b_span, "dans %s", b->file);
}

// Signale un nom que deux fichiers visibles déclarent. `or_method` : une méthode compte aussi.
// Deux méthodes de même nom sont des surcharges : resolve_overload s'en occupe.
static bool is_ambiguous(const char *name, Span at, bool or_method) {
    TypeDecl *first = find_type(name);
    if (!first) return false;
    for (int i = 0; i < here->types.len; i++) {
        TypeDecl *d = here->types.data[i];
        if (d->module == first->module || strcmp(d->name, name)) continue;
        report_ambiguous(name, at, first->module, first->span, d->module, d->span);
        return true;
    }
    for (int i = 0; i < here->methods.len && or_method; i++) {
        Method *m = here->methods.data[i];
        if (m->module == first->module || strcmp(m->name, name)) continue;
        report_ambiguous(name, at, first->module, first->span, m->module, m->span);
        return true;
    }
    return false;
}

// Fin de message pour un nom inconnu ici mais déclaré dans un autre fichier du programme.
static const char *suggest_import(const char *name) {
    const Module *m = NULL;
    bool is_private = false;
    for (int i = 0; i < prog->types.len; i++) {
        TypeDecl *d = prog->types.data[i];
        if (strcmp(d->name, name) || (m && !is_private)) continue;
        m = d->module;
        is_private = d->is_private;
    }
    for (int i = 0; i < prog->methods.len; i++) {
        Method *f = prog->methods.data[i];
        if (strcmp(f->name, name) || (m && !is_private)) continue;
        m = f->module;
        is_private = f->is_private;
    }
    if (!m || !strcmp(name, "main")) return "";
    return is_private ? arena_printf(" ; ce nom est « private » dans %s", m->file)
                      : arena_printf(" ; ce nom vient de %s : ajoutez « import %s; »", m->file, m->name);
}

static EnumCase *find_case(TypeDecl *d, const char *name) {
    for (int i = 0; i < d->cases.len; i++)
        if (!strcmp(d->cases.data[i]->name, name)) return d->cases.data[i];
    return NULL;
}

// Fin de message pour un cas écrit sans le nom de son enum : Nord au lieu de Direction.Nord.
static const char *suggest_case(const char *name) {
    for (int i = 0; i < here->types.len; i++)
        if (find_case(here->types.data[i], name))
            return arena_printf(" ; écrivez %s.%s", here->types.data[i]->name, name);
    return suggest_import(name);
}

static Type *resolve_type(TypeRef *r, bool allow_void) {
    Type *t = &ty_error;
    if (r->ret) {
        bool valid = true;
        VEC(Type *) params = {0};
        for (int i = 0; i < r->params.len; i++) {
            vec_push(&params, resolve_type(&r->params.data[i], false));
            valid &= params.data[i] != &ty_error;
        }
        Type *ret = resolve_type(r->ret, true);
        if (!valid || ret == &ty_error) return &ty_error;
        t = func_of(params.data, params.len, ret);
        return r->nullable ? nullable_of(t) : t;
    }
    if (r->elem) {
        Type *elem = resolve_type(r->elem, false);
        if (elem == &ty_error) return elem;
        if (r->key) {
            Type *key = resolve_type(r->key, false);
            if (!check_key_type(key, r->key->span)) return &ty_error;
            t = map_of(key, elem);
        } else {
            t = array_of(elem);
        }
        return r->nullable ? nullable_of(t) : t;
    }
    switch (r->builtin) {
    case TY_VOID: t = &ty_void; break;
    case TY_BOOL: t = &ty_bool; break;
    case TY_CHAR: t = &ty_char; break;
    case TY_INT: t = &ty_int; break;
    case TY_FLOAT: t = &ty_float; break;
    case TY_DOUBLE: t = &ty_double; break;
    case TY_STRING: t = &ty_string; break;
    default: {
        TypeDecl *d = find_type(r->name);
        if (!d) diag_error(r->span, "type inconnu « %s »%s", r->name, suggest_import(r->name));
        if (!d || is_ambiguous(r->name, r->span, false)) return &ty_error;
        t = &d->type;
    }
    }
    if (t == &ty_void && (!allow_void || r->nullable)) {
        diag_error(r->span, "« void » n'est valide que comme type de retour");
        return &ty_error;
    }
    return r->nullable ? nullable_of(t) : t;
}

// --- Conversions implicites ---------------------------------------------------------------

// Un littéral décimal, ou un calcul entre littéraux décimaux, n'a pas de précision
// imposée : il vaut double par défaut mais devient float là où un float est attendu.
static bool is_flexible(const Expr *e) {
    if (e->kind == EX_FLOAT) return true;
    if (e->kind == EX_UNARY) return e->bin.op == OP_NEG && is_flexible(e->bin.lhs);
    return e->kind == EX_BINARY && e->type == &ty_double
        && is_flexible(e->bin.lhs) && is_flexible(e->bin.rhs);
}

// Les valeurs entre lesquelles choisit un « match » ou un « if », NULL pour le reste.
static ExprList *branches(const Expr *e) {
    return (ExprList *)(e->kind == EX_MATCH ? &e->match.values : e->kind == EX_IF ? &e->cond.values : NULL);
}

// Cette valeur peut-elle être null ? À demander avant de la convertir vers le type attendu.
static bool may_be_null(const Expr *e) {
    const ExprList *choices = branches(e);
    for (int i = 0; choices && i < choices->len; i++)
        if (may_be_null(choices->data[i])) return true;
    return e->type == &ty_null || is_nullable(e->type);
}

// Coût de la conversion implicite de e vers t ; -1 si elle est interdite.
// Seules les conversions qui élargissent le type sont implicites.
static int conversion_cost(const Expr *e, const Type *t) {
    const Type *from = e->type;
    if (from == t || from == &ty_error || t == &ty_error) return 0;
    if (e->kind == EX_CONVERT && e->conv.implicit) return conversion_cost(e->conv.value, t);
    const ExprList *choices = branches(e);
    if (choices) { // chaque valeur s'adapte au type attendu
        int worst = 0;
        for (int i = 0; i < choices->len; i++) {
            int cost = conversion_cost(choices->data[i], t);
            if (cost < 0) return -1;
            if (cost > worst) worst = cost;
        }
        return worst;
    }
    if (is_nullable(t)) {
        if (e->kind == EX_NULL) return 0;
        int cost = is_nullable(from) ? -1 : conversion_cost(e, t->elem);
        return cost < 0 ? -1 : cost + 1;
    }
    if (e->kind == EX_LAMBDA) return lambda_cost(e, t);
    if (e->kind == EX_ARRAY && t->kind == TY_MAP) return e->elems.len ? -1 : 0; // [] : dictionnaire vide
    if (e->kind == EX_MAP && t->kind == TY_MAP) {
        int worst = 0;
        for (int i = 0; i < e->map.keys.len; i++) {
            int key = conversion_cost(e->map.keys.data[i], t->key), value = conversion_cost(e->map.values.data[i], t->elem);
            if (key < 0 || value < 0) return -1;
            if (key > worst) worst = key;
            if (value > worst) worst = value;
        }
        return worst;
    }
    if (e->kind == EX_ARRAY && t->kind == TY_ARRAY) {
        // Un littéral s'adapte élément par élément. Une variable T[], jamais : le
        // tableau est partagé, et son autre propriétaire compte sur son type.
        int worst = 0;
        for (int i = 0; i < e->elems.len; i++) {
            int cost = conversion_cost(e->elems.data[i], t->elem);
            if (cost < 0) return -1;
            if (cost > worst) worst = cost;
        }
        return worst;
    }
    if (from == &ty_double && t == &ty_float && is_flexible(e)) return 1;
    if (from == &ty_int && t == &ty_float) return e->kind == EX_INT ? 1 : 3;
    if (from == &ty_int && t == &ty_double) return e->kind == EX_INT ? 2 : 4;
    if (from == &ty_float && t == &ty_double) return 3;
    return -1;
}

static void add_conversion(Expr **ep, Type *t) {
    Expr *c = NEW(Expr);
    c->kind = EX_CONVERT;
    c->span = (*ep)->span;
    c->type = t;
    c->conv.value = *ep;
    c->conv.implicit = true;
    *ep = c;
}

static void retype_flexible(Expr *e) {
    if (e->kind == EX_FLOAT) {
        if (isinf((float)e->fval)) diag_error(e->span, "nombre trop grand pour le type float");
    } else {
        retype_flexible(e->bin.lhs);
        if (e->kind == EX_BINARY) retype_flexible(e->bin.rhs);
    }
    e->type = &ty_float;
}

// Convertit e vers t si c'est permis. Renvoie false sans rien signaler sinon.
static bool coerce(Expr **ep, Type *t) {
    Expr *e = *ep;
    if (conversion_cost(e, t) < 0) return false;
    if (e->type == t || e->type == &ty_error || t == &ty_error) return true;
    if (e->kind == EX_CONVERT && e->conv.implicit) {
        *ep = e->conv.value;
        return coerce(ep, t);
    }
    ExprList *choices = branches(e);
    if (choices) {
        for (int i = 0; i < choices->len; i++) coerce(&choices->data[i], t);
        e->type = t;
    } else if (e->kind == EX_NULL) {
        e->type = t;
    } else if (is_nullable(t)) {
        coerce(ep, t->elem);
        add_conversion(ep, t);
    } else if (e->kind == EX_LAMBDA) {
        adapt_lambda(e, t);
    } else if (e->kind == EX_ARRAY && t->kind == TY_MAP) {
        e->kind = EX_MAP;
        e->map.keys = e->map.values = (ExprList){0};
        e->type = t;
    } else if (e->kind == EX_MAP) {
        for (int i = 0; i < e->map.keys.len; i++) {
            coerce(&e->map.keys.data[i], t->key);
            coerce(&e->map.values.data[i], t->elem);
        }
        e->type = t;
    } else if (e->kind == EX_ARRAY) {
        for (int i = 0; i < e->elems.len; i++) coerce(&e->elems.data[i], t->elem);
        e->type = t;
    } else if (t == &ty_float && is_flexible(e)) {
        retype_flexible(e);
    } else if (e->kind == EX_INT) {
        e->kind = EX_FLOAT;
        e->fval = (double)e->ival;
        e->type = t;
    } else {
        add_conversion(ep, t);
    }
    return true;
}

static bool coerce_or_error(Expr **ep, Type *t, const char *what) {
    if (coerce(ep, t)) return true;
    Expr *e = *ep;
    if (e->kind == EX_ARRAY && t->kind == TY_ARRAY) { // désigne l'élément fautif
        for (int i = 0; i < e->elems.len; i++)
            if (!coerce_or_error(&e->elems.data[i], t->elem, "élément de tableau")) return false;
    }
    if (e->kind == EX_MAP && t->kind == TY_MAP) {
        for (int i = 0; i < e->map.keys.len; i++)
            if (!coerce_or_error(&e->map.keys.data[i], t->key, "clé de dictionnaire")
                || !coerce_or_error(&e->map.values.data[i], t->elem, "valeur de dictionnaire")) return false;
    }
    ExprList *choices = branches(e);
    for (int i = 0; choices && i < choices->len; i++) // désigne la valeur fautive
        if (!coerce_or_error(&choices->data[i], t, what)) return false;
    if (e->kind == EX_LAMBDA) {
        explain_lambda(e, t, what);
        return false;
    }
    if (is_numeric(e->type) && is_numeric(t))
        diag_error(e->span, "%s : « %s » attendu, « %s » reçu ; conversion explicite : %s(...)",
                   what, type_name(t), type_name(e->type), type_name(t));
    else if (e->type->elem == t && is_nullable(e->type))
        diag_error(e->span, "%s : « %s » attendu, mais cette valeur %s", what, type_name(t), null_advice(e));
    else if (e->type == &ty_null)
        diag_error(e->span, "%s : « %s » ne peut pas être null ; déclarez le type « %s? »", what,
                   type_name(t), type_name(t));
    else if (t == &ty_string && is_printable(e->type))
        diag_error(e->span, "%s : « string » attendu, « %s » reçu ; utilisez string(...) ou \"${...}\"",
                   what, type_name(e->type));
    else
        diag_error(e->span, "%s : « %s » attendu, « %s » reçu", what, type_name(t), type_name(e->type));
    return false;
}

// --- Variables et analyse des null ----------------------------------------------------------
// Une variable de type T? est vue comme T là où un test garantit qu'elle n'est pas
// null. Seules les variables locales et les paramètres sont suivis : un champ peut
// être modifié par n'importe quel appel.

typedef struct {
    bool *nonnull;
    int *assigns;
    int len;
    bool *set, *maybe_set; // champs, dans un constructeur
} Flow;

static bool in_constructor(void) { return method && method->is_constructor && !lambda; }

static bool *copy_flags(const bool *flags, int n) {
    bool *copy = arena_alloc((size_t)n + 1);
    if (n) memcpy(copy, flags, (size_t)n);
    return copy;
}

static Flow flow_save(void) {
    Flow f = {.nonnull = arena_alloc((size_t)scope.len + 1),
              .assigns = arena_alloc(((size_t)scope.len + 1) * sizeof(int)), .len = scope.len};
    if (in_constructor()) {
        f.set = copy_flags(field_set, method->owner->fields.len);
        f.maybe_set = copy_flags(field_maybe_set, method->owner->fields.len);
    }
    for (int i = 0; i < scope.len; i++) {
        f.nonnull[i] = scope.data[i]->nonnull;
        f.assigns[i] = scope.data[i]->assign_count;
    }
    return f;
}

static void flow_restore(Flow f) {
    for (int i = 0; i < f.len && i < scope.len; i++) scope.data[i]->nonnull = f.nonnull[i];
    if (f.set) { // copie : le même état peut être restauré plusieurs fois
        field_set = copy_flags(f.set, method->owner->fields.len);
        field_maybe_set = copy_flags(f.maybe_set, method->owner->fields.len);
    }
}

// Garde uniquement ce qui est vrai sur les deux chemins.
static void flow_merge(Flow f) {
    for (int i = 0; i < f.len && i < scope.len; i++) scope.data[i]->nonnull &= f.nonnull[i];
    for (int i = 0; f.set && i < method->owner->fields.len; i++) {
        field_set[i] &= f.set[i];
        field_maybe_set[i] |= f.maybe_set[i];
    }
}

// Une boucle revient à son début avec les variables que son corps a modifiées : on
// oublie donc d'avance ce que l'on savait d'elles. Le corps n'étant pas encore
// analysé, la recherche se fait par nom, ce qui est prudent en cas de masquage.
static void flow_forget_assigned_in(const Stmt *s);

static void flow_forget_assigned_in_block(const Block *b) {
    for (int i = 0; i < b->stmts.len; i++) flow_forget_assigned_in(b->stmts.data[i]);
}

static void flow_forget_assigned_in(const Stmt *s) {
    if (!s) return;
    switch (s->kind) {
    case ST_ASSIGN: {
        const Expr *t = s->assign.target;
        if (s->assign.op != OP_NONE || (t->kind != EX_NAME && t->kind != EX_LOCAL)) return;
        const char *name = t->kind == EX_NAME ? t->name : t->local->name;
        for (int i = 0; i < scope.len; i++)
            if (!strcmp(scope.data[i]->name, name)) scope.data[i]->nonnull = false;
        return;
    }
    case ST_BLOCK: flow_forget_assigned_in_block(&s->block); return;
    case ST_IF:
        flow_forget_assigned_in_block(&s->if_.then);
        flow_forget_assigned_in(s->if_.otherwise);
        return;
    case ST_WHILE: case ST_FOR:
        flow_forget_assigned_in(s->loop.init);
        flow_forget_assigned_in(s->loop.step);
        flow_forget_assigned_in_block(&s->loop.body);
        return;
    case ST_FOREACH: flow_forget_assigned_in_block(&s->each.body); return;
    case ST_MATCH:
        for (int i = 0; i < s->match->arms.len; i++) flow_forget_assigned_in(s->match->arms.data[i].body);
        return;
    case ST_LET: case ST_EXPR: case ST_RETURN: case ST_BREAK: case ST_CONTINUE: return;
    }
}

static void flow_forget_assigned_since(Flow f) {
    for (int i = 0; i < f.len; i++)
        if (scope.data[i]->assign_count != f.assigns[i]) scope.data[i]->nonnull = false;
}

// Applique ce que l'on apprend quand la condition vaut `truth`.
static void flow_assume(const Expr *e, bool truth) {
    if (e->kind == EX_UNARY && e->bin.op == OP_NOT) {
        flow_assume(e->bin.lhs, !truth);
    } else if (e->kind == EX_BINARY) {
        const Expr *l = e->bin.lhs, *r = e->bin.rhs;
        if (e->bin.op == (truth ? OP_AND : OP_OR)) {
            flow_assume(l, truth);
            flow_assume(r, truth);
        } else if (e->bin.op == (truth ? OP_NE : OP_EQ)) {
            const Expr *x = r->kind == EX_NULL ? l : l->kind == EX_NULL ? r : NULL;
            while (x && x->kind == EX_CONVERT) x = x->conv.value;
            if (x && x->kind == EX_LOCAL && is_nullable(x->local->type) && !x->local->is_weak)
                x->local->nonnull = true;
        }
    }
}

// Cette variable est lue pour elle-même, sans supposer qu'elle n'est pas null.
static void widen(Expr *e) {
    if (e->kind != EX_LOCAL || !e->local->is_var || e->type == e->local->type) return;
    e->type = e->local->type;
    for (int i = narrowed.len - 1; i >= 0; i--)
        if (narrowed.data[i].local == e->local && narrowed.data[i].span.pos == e->span.pos) {
            narrowed.data[i].settled = true;
            return;
        }
}

// Fin de message pour une valeur T? utilisée comme un T.
static const char *null_advice(const Expr *e) {
    if (e->kind != EX_LOCAL || e->local->is_weak)
        return "peut être null ; copiez-la dans une variable « let » pour la tester, ou utilisez « ! »";
    if (e->local->written_by_lambda)
        return "peut être null, et une fonction « => » la modifie ; copiez-la dans une variable « let » pour la "
               "tester, ou utilisez « ! »";
    return "peut être null ; testez-la avec « != null » ou utilisez « ! »";
}

static void check_narrowed(Narrowed *n) {
    if (n->settled || !n->local->written_by_lambda) return;
    diag_error(n->span, "cette valeur de type « %s » peut redevenir null : une fonction « => » écrite plus loin la "
               "modifie ; copiez-la dans une variable « let » pour la tester, ou utilisez « ! »",
               type_name(n->local->type));
    n->settled = true;
}

// À la fin d'une boucle : lectures faites depuis `first`, de variables déclarées avant elle.
static void check_narrowed_in_loop(int first, int visible) {
    for (int i = first; i < narrowed.len; i++)
        for (int j = 0; j < visible; j++)
            if (scope.data[j] == narrowed.data[i].local) check_narrowed(&narrowed.data[i]);
}

static void check_narrowed_captures(void) { // à la fin d'une méthode
    for (int i = 0; i < narrowed.len; i++)
        if (narrowed.data[i].captured) check_narrowed(&narrowed.data[i]);
    narrowed.len = 0;
}

static Local *find_local(const char *name) {
    for (int i = scope.len - 1; i >= 0; i--)
        if (!strcmp(scope.data[i]->name, name)) return scope.data[i];
    return NULL;
}

static Local *add_local(const char *name, Span span, Type *type, int scope_start) {
    for (int i = scope_start; i < scope.len; i++)
        if (!strcmp(scope.data[i]->name, name)) {
            diag_error(span, "« %s » est déjà déclarée dans ce bloc", name);
            diag_note(scope.data[i]->span, "première déclaration ici");
        }
    Local *l = NEW(Local);
    l->name = name;
    l->span = span;
    l->type = type;
    l->owner = lambda;
    vec_push(&scope, l);
    return l;
}

// Une fonction x => ... qui utilise une variable extérieure doit la garder. Celles qui
// l'entourent aussi, pour pouvoir la lui donner.
static void use_local(Local *l) {
    for (Lambda *f = lambda; f && f != l->owner; f = f->outer) {
        bool known = false;
        for (int i = 0; i < f->captures.len; i++) known |= f->captures.data[i] == l;
        if (!known) vec_push(&f->captures, l);
        if (l->is_var) l->is_boxed = true;
    }
}

static Expr *local_expr(Local *l, Span span) {
    use_local(l);
    Expr *e = NEW(Expr);
    e->kind = EX_LOCAL;
    e->span = span;
    e->type = l->type;
    e->local = l;
    return e;
}

// --- Initialisation des champs dans un constructeur ----------------------------------------------
// Tant que tous les champs n'ont pas de valeur, l'objet est incomplet : on peut
// seulement affecter ses champs et relire ceux qui sont prêts. « this » ne peut
// donc pas s'échapper, et aucun autre code ne voit un champ non initialisé.

static const char *missing_fields(void) { // NULL si l'objet est complet
    const char *list = NULL;
    for (int i = 0; i < method->owner->fields.len; i++) {
        if (field_set[i]) continue;
        const char *name = method->owner->fields.data[i]->name;
        list = list ? arena_printf("%s, %s", list, name) : name;
    }
    return list;
}

static void check_this_complete(Span span) {
    const char *missing = in_constructor() ? missing_fields() : NULL;
    if (missing)
        diag_error(span, "l'objet n'est pas encore complet ; donnez d'abord une valeur à : %s", missing);
}

// Une fonction x => ... qui utilise « this » garde l'objet : il doit déjà être complet.
static void use_this(Span span) {
    if (!lambda) return;
    for (Lambda *f = lambda; f; f = f->outer) f->uses_this = true;
    const char *missing = method->is_constructor ? missing_fields() : NULL;
    if (missing)
        diag_error(span, "l'objet n'est pas encore complet et une fonction « => » l'utilise ; donnez d'abord une "
                   "valeur à : %s", missing);
}

static void check_field_read(const Expr *e) {
    if (!in_constructor() || e == init_target || e->field.base->kind != EX_THIS) return;
    if (!field_set[e->field.field->index])
        diag_error(e->field.name_span, "le champ « %s » est lu avant d'avoir reçu une valeur",
                   e->field.field->name);
}

// --- Champs et méthodes ----------------------------------------------------------------------

static Field *find_field(TypeDecl *d, const char *name) {
    for (int i = 0; i < d->fields.len; i++)
        if (!strcmp(d->fields.data[i]->name, name)) return d->fields.data[i];
    return NULL;
}

static bool has_method(TypeDecl *owner, const char *name) {
    int n = owner ? owner->methods.len : here->methods.len;
    Method **list = owner ? owner->methods.data : here->methods.data;
    for (int i = 0; i < n; i++)
        if (!strcmp(list[i]->name, name)) return true;
    return false;
}

static const char *signature(const Method *m) {
    Buf b = {0};
    buf_printf(&b, "%s(", m->name);
    for (int i = 0; i < m->params.len; i++)
        buf_printf(&b, "%s%s", i ? ", " : "", type_name(m->params.data[i].local->type));
    buf_puts(&b, ")");
    char *s = arena_strndup(b.data, b.len);
    buf_free(&b);
    return s;
}

// Compare deux surcharges applicables : vrai si `a` convient au moins aussi bien
// pour chaque argument, et mieux pour au moins un.
static bool better_overload(const Method *a, const Method *b, const ExprList *args) {
    bool strictly = false;
    for (int i = 0; i < args->len; i++) {
        int ca = conversion_cost(args->data[i], a->params.data[i].local->type);
        int cb = conversion_cost(args->data[i], b->params.data[i].local->type);
        if (ca > cb) return false;
        if (ca < cb) strictly = true;
    }
    return strictly;
}

static bool applicable(const Method *m, const ExprList *args) {
    if (m->params.len != args->len) return false;
    for (int i = 0; i < args->len; i++)
        if (conversion_cost(args->data[i], m->params.data[i].local->type) < 0) return false;
    return true;
}

static bool same_params(const Method *a, const Method *b) {
    if (a->params.len != b->params.len) return false;
    for (int i = 0; i < a->params.len; i++)
        if (a->params.data[i].local->type != b->params.data[i].local->type) return false;
    return true;
}

static void resolve_overload(Expr *e, Method **list, int n) {
    ExprList *args = &e->call.args;
    VEC(Method *) named = {0}, ok = {0};
    for (int i = 0; i < n; i++) {
        if (strcmp(list[i]->name, e->call.name)) continue;
        vec_push(&named, list[i]);
        if (applicable(list[i], args)) vec_push(&ok, list[i]);
    }
    for (int i = 0; i < args->len; i++)
        if (args->data[i]->type == &ty_error) return; // déjà signalé

    if (named.len == 1 && ok.len == 0) { // une seule candidate : message précis
        Method *m = named.data[0];
        if (m->params.len != args->len) {
            diag_error(e->call.name_span, "« %s » attend %d argument%s, %d reçu%s", signature(m),
                       m->params.len, m->params.len > 1 ? "s" : "", args->len,
                       args->len > 1 ? "s" : "");
        } else {
            for (int i = 0; i < args->len; i++)
                coerce_or_error(&args->data[i], m->params.data[i].local->type,
                                arena_printf("argument « %s » de « %s »", m->params.data[i].name, m->name));
        }
        e->type = m->ret;
        return;
    }

    Method *best = NULL;
    for (int i = 0; i < ok.len && !best; i++) {
        best = ok.data[i];
        for (int j = 0; j < ok.len; j++)
            if (j != i && !better_overload(ok.data[i], ok.data[j], args)) best = NULL;
    }
    for (int i = 0; i < ok.len && !best; i++) // la même méthode dans deux fichiers
        for (int j = 0; j < i; j++) {
            Method *a = ok.data[j], *b = ok.data[i];
            if (a->module == b->module || !same_params(a, b)) continue;
            report_ambiguous(signature(a), e->call.name_span, a->module, a->span, b->module, b->span);
            return;
        }
    if (!best) {
        Buf b = {0};
        for (int i = 0; i < args->len; i++)
            buf_printf(&b, "%s%s", i ? ", " : "", type_name(args->data[i]->type));
        diag_error(e->call.name_span, ok.len ? "appel ambigu : plusieurs surcharges de « %s » acceptent (%s)"
                                             : "aucune surcharge de « %s » n'accepte (%s)",
                   e->call.name, b.data ? b.data : "");
        buf_free(&b);
        int shown = ok.len ? ok.len : named.len;
        for (int i = 0; i < shown; i++) {
            Method *m = ok.len ? ok.data[i] : named.data[i];
            diag_note(m->span, "candidate : %s", signature(m));
        }
        return;
    }
    for (int i = 0; i < args->len; i++) coerce(&args->data[i], best->params.data[i].local->type);
    e->call.method = best;
    e->type = best->ret;
}

// --- Expressions --------------------------------------------------------------------------------

static Expr *new_this(Span span) { // sera vérifié avec l'expression qui le contient
    Expr *e = NEW(Expr);
    e->kind = EX_THIS;
    e->span = span;
    e->type = &method->owner->type;
    return e;
}

static Expr *this_expr(Span span) {
    use_this(span);
    return new_this(span);
}

// Complète un message quand une méthode a été nommée sans être appelée.
static const char *call_hint(const Expr *e) {
    const char *name = e->kind == EX_LAMBDA ? e->lambda->method_name : NULL;
    return name ? arena_printf(" ; « %s » est une méthode : pour l'appeler, écrivez %s()", name, name) : "";
}

// Transforme e en chaîne : "${e}". Une valeur déjà de type string reste telle quelle.
static void make_string(Expr *e) {
    if (e->type == &ty_string || e->type == &ty_error) return;
    Expr *part = NEW(Expr);
    *part = *e;
    *e = (Expr){.kind = EX_INTERP, .span = part->span, .type = &ty_string};
    vec_push(&e->parts, part);
}

static bool check_printable(const Expr *e) {
    if (is_printable(e->type)) return true;
    diag_error(e->span, "une valeur de type « %s » ne peut pas être affichée%s", type_name(e->type),
               is_nullable(e->type) && is_printable(e->type->elem) ? " ; testez d'abord qu'elle n'est pas null"
                                                                   : call_hint(e));
    return false;
}

static void make_printable(Expr *e) {
    if (check_printable(e)) make_string(e);
}

// --- Fonctions rangées dans des valeurs ----------------------------------------------------------
// Une fonction x => ... prend ses types dans le contexte, comme un littéral [] : son
// corps n'est donc analysé qu'une fois ce contexte connu, avec les variables visibles là
// où elle est écrite. Si tous ses paramètres sont typés, il l'est tout de suite, et ses
// valeurs renvoyées s'adaptent ensuite au type attendu, comme les cas d'un match.

// Méthodes intégrées pour les fichiers et le système, avec ce que désignent leurs arguments.
typedef struct {
    const char *name;
    Builtin builtin;
    int args;
    const char *params[2];
} SystemMethod;

static const SystemMethod *system_method(const char *name) {
    static const SystemMethod methods[] = {
        {"readFile", BUILTIN_READ_FILE, 1, {"chemin"}},
        {"readLines", BUILTIN_READ_LINES, 1, {"chemin"}},
        {"writeFile", BUILTIN_WRITE_FILE, 2, {"chemin", "texte"}},
        {"appendFile", BUILTIN_APPEND_FILE, 2, {"chemin", "texte"}},
        {"fileExists", BUILTIN_FILE_EXISTS, 1, {"chemin"}},
        {"deleteFile", BUILTIN_DELETE_FILE, 1, {"chemin"}},
        {"deleteFolder", BUILTIN_DELETE_FOLDER, 1, {"chemin"}},
        {"createTempFolder", BUILTIN_CREATE_TEMP_FOLDER, 0, {0}},
        {"getEnv", BUILTIN_GET_ENV, 1, {"nom"}},
        {"runProgram", BUILTIN_RUN_PROGRAM, 2, {"programme", "arguments"}},
    };
    for (size_t i = 0; i < sizeof methods / sizeof *methods; i++)
        if (!strcmp(methods[i].name, name)) return &methods[i];
    return NULL;
}

// printf et println affichent ; eprintf et eprintln font de même sur la sortie d'erreur.
static Builtin print_method(const char *name) {
    return !strcmp(name, "printf") ? BUILTIN_PRINTF : !strcmp(name, "println") ? BUILTIN_PRINTLN
         : !strcmp(name, "eprintf") ? BUILTIN_EPRINTF : !strcmp(name, "eprintln") ? BUILTIN_EPRINTLN : BUILTIN_NONE;
}

static bool is_builtin_name(const char *name) {
    return print_method(name) || !strcmp(name, "readLine") || system_method(name);
}

static const char *recursion_hint(void) {
    return lambda ? " ; une fonction qui s'appelle elle-même s'écrit avec « method »" : "";
}

static void remember_scope(Lambda *l) {
    l->outer = lambda;
    l->nonnull = arena_alloc((size_t)scope.len + 1);
    for (int i = 0; i < scope.len; i++) {
        vec_push(&l->scope, scope.data[i]);
        // Une « var » aura pu changer quand la fonction sera appelée.
        l->nonnull[i] = scope.data[i]->nonnull && !scope.data[i]->is_var;
    }
}

// Fixe le type renvoyé : `ret` s'il est connu, sinon le type commun aux valeurs
// renvoyées, ou NULL si c'est au contexte de décider (null, [] ou x => ...).
static Type *settle_returns(Expr *e, Type *ret) {
    Lambda *l = e->lambda;
    Span end = l->is_block ? l->block.close : l->body->span;
    if (!ret) {
        if (!l->returns.len) return l->is_block || l->body->type == &ty_void ? &ty_void : &ty_error;
        ExprList values = {0};
        for (int i = 0; i < l->returns.len; i++) vec_push(&values, *l->returns.data[i]);
        ret = unify_values(&values, e->span, "les valeurs renvoyées par une fonction");
        for (int i = 0; i < l->returns.len; i++) *l->returns.data[i] = values.data[i];
        if (ret == &ty_error) return ret;
        if (l->may_fall)
            diag_error(end, ret == &ty_untyped ? "cette fonction peut se terminer sans renvoyer de valeur"
                       : "cette fonction peut se terminer sans renvoyer de valeur de type « %s »", type_name(ret));
        return ret == &ty_untyped ? NULL : ret;
    }
    if (ret == &ty_error) return ret;
    if (ret == &ty_void) {
        if (l->is_block && l->returns.len)
            diag_error((*l->returns.data[0])->span, "la fonction attendue ici ne renvoie aucune valeur ; écrivez « return; »");
        else if (!l->is_block && l->body->type != &ty_void && l->body->type != &ty_error && l->body->kind != EX_CALL
                 && l->body->kind != EX_APPLY)
            diag_error(l->body->span, "la fonction attendue ici ne renvoie aucune valeur : cette expression n'a aucun effet");
        return ret;
    }
    if (l->is_block && l->may_fall)
        diag_error(end, "cette fonction peut se terminer sans renvoyer de valeur de type « %s »", type_name(ret));
    if (!l->is_block && l->body->type == &ty_void)
        diag_error(end, "valeur renvoyée : « %s » attendu, mais cet appel ne renvoie aucune valeur", type_name(ret));
    for (int i = 0; i < l->returns.len; i++) coerce_or_error(l->returns.data[i], ret, "valeur renvoyée");
    return ret;
}

// Analyse le corps avec ces types de paramètres. Voir settle_returns pour `ret` et le résultat.
static Type *check_lambda_body(Expr *e, Type *const *types, Type *ret) {
    Lambda *l = e->lambda, *outer = lambda;
    Flow before = flow_save();
    LocalList visible = scope;
    Loop *outer_loop = loop;
    if (e == stored_value) field_set[stored_field] = true; // personne ne l'appellera avant
    scope = (LocalList){0};
    for (int i = 0; i < l->scope.len; i++) {
        vec_push(&scope, l->scope.data[i]);
        scope.data[i]->nonnull = l->nonnull[i];
    }
    lambda = l;
    loop = NULL;
    int start = scope.len;
    for (int i = 0; i < l->params.len; i++) {
        Param *p = &l->params.data[i];
        if (p->local) continue; // méthode désignée par son nom
        p->local = add_local(p->name, p->span, types[i], start);
        p->local->is_param = true;
    }
    l->is_checked = true;
    if (l->is_block) {
        if (!check_stmts(&l->block, start)) l->may_fall = true;
    } else {
        check_expr(l->body);
        if (l->body->type != &ty_void) vec_push(&l->returns, &l->body);
    }
    ret = settle_returns(e, ret);
    lambda = outer;
    loop = outer_loop;
    scope = visible;
    flow_restore(before);
    return ret;
}

static void check_lambda(Expr *e) {
    Lambda *l = e->lambda;
    remember_scope(l);
    e->type = &ty_lambda;
    VEC(Type *) types = {0};
    for (int i = 0; i < l->params.len; i++) {
        Param *p = &l->params.data[i];
        if (!p->is_typed) continue;
        p->type = resolve_type(&p->type_ref, false);
        vec_push(&types, p->type);
        if (p->type == &ty_error) e->type = &ty_error;
    }
    if (types.len < l->params.len || e->type == &ty_error) return;
    Type *ret = check_lambda_body(e, types.data, NULL);
    if (ret) e->type = ret == &ty_error ? ret : func_of(types.data, types.len, ret);
}

static void methods_of(TypeDecl *owner, Method ***list, int *n) {
    *list = owner ? owner->methods.data : here->methods.data;
    *n = owner ? owner->methods.len : here->methods.len;
}

// Donne à une méthode désignée par son nom le corps x => méthode(x).
static void fill_method_ref(Expr *e, Type *const *types, int n, Type *ret) {
    Lambda *l = e->lambda, *outer = lambda;
    l->params.len = l->returns.len = 0;
    lambda = l;
    Expr *call = NEW(Expr);
    *call = (Expr){.kind = EX_CALL, .span = e->span, .call = {.name = l->method_name, .name_span = e->span}};
    if (e == stored_value) field_set[stored_field] = true;
    if (l->bound) call->call.receiver = local_expr(l->bound, e->span);
    else if (l->method_owner) call->call.receiver = new_this(e->span);
    for (int i = 0; i < n; i++) {
        Local *x = NEW(Local); // hors de portée du source : aucun conflit de nom possible
        *x = (Local){.name = "x", .span = e->span, .type = types[i], .is_param = true, .owner = l};
        vec_push(&l->params, ((Param){.name = x->name, .span = e->span, .local = x, .type = types[i]}));
        vec_push(&call->call.args, local_expr(x, e->span));
    }
    lambda = outer;
    l->body = call;
    int errors = diag_error_count();
    ret = check_lambda_body(e, types, ret);
    e->type = errors != diag_error_count() ? &ty_error // une seule erreur pour ce nom
            : !ret ? &ty_lambda : ret == &ty_error ? ret : func_of(types, n, ret);
}

// Une méthode est désignée par son nom, sans parenthèses. `base` : son objet, ou NULL
// pour une méthode globale ou de « this ».
static void make_method_ref(Expr *e, TypeDecl *owner, const char *name, Expr *base) {
    Lambda *l = NEW(Lambda);
    e->kind = EX_LAMBDA;
    e->lambda = l;
    l->method_name = name;
    l->method_owner = owner;
    remember_scope(l);
    if (base) {
        l->bound = NEW(Local);
        *l->bound = (Local){.name = "objet", .span = base->span, .type = base->type, .owner = lambda};
        l->bound_value = base;
    }
    Method **list, *only = NULL;
    int n, found = 0;
    methods_of(owner, &list, &n);
    for (int i = 0; i < n; i++)
        if (!strcmp(list[i]->name, name)) {
            only = list[i];
            found++;
        }
    e->type = &ty_lambda;
    if (found > 1) return; // le contexte choisira la surcharge
    VEC(Type *) types = {0};
    for (int i = 0; i < only->params.len; i++) {
        vec_push(&types, only->params.data[i].local->type);
        if (types.data[i] == &ty_error) e->type = &ty_error;
    }
    if (only->ret == &ty_error) e->type = &ty_error;
    if (e->type != &ty_error) fill_method_ref(e, types.data, types.len, NULL);
}

// Coût de l'adaptation des valeurs renvoyées. `is_call` : une valeur ignorée est permise.
static int return_cost(const Expr *value, const Type *ret) {
    if (ret == &ty_void) return value->type == &ty_void ? 0 : value->kind == EX_CALL || value->kind == EX_APPLY ? 1 : -1;
    return value->type == &ty_void ? -1 : conversion_cost(value, ret);
}

static int lambda_cost(const Expr *e, const Type *t) {
    const Lambda *l = e->lambda;
    int worst = 0;
    if (t->kind != TY_FUNC) return -1;
    if (l->method_name) {
        Method **list;
        int n, best = -1;
        methods_of(l->method_owner, &list, &n);
        for (int i = 0; i < n; i++) {
            const Method *m = list[i];
            if (strcmp(m->name, l->method_name) || m->params.len != t->params.len) continue;
            Expr result = {.kind = EX_CALL, .type = m->ret};
            worst = return_cost(&result, t->elem);
            for (int j = 0; j < m->params.len && worst >= 0; j++) {
                Expr arg = {.kind = EX_LOCAL, .type = t->params.data[j]};
                int cost = conversion_cost(&arg, m->params.data[j].local->type);
                if (cost < 0 || cost > worst) worst = cost;
            }
            if (worst >= 0 && (best < 0 || worst < best)) best = worst;
        }
        return best;
    }
    if (l->params.len != t->params.len) return -1;
    for (int i = 0; i < l->params.len; i++)
        if (l->params.data[i].is_typed && l->params.data[i].type != t->params.data[i]) return -1;
    if (!l->is_checked) return 0;
    if (!l->is_block) return return_cost(l->body, t->elem);
    if (!l->returns.len && !l->may_fall) return 0; // ne se termine jamais
    if ((t->elem == &ty_void) != (l->returns.len == 0)) return -1;
    for (int i = 0; i < l->returns.len; i++) {
        int cost = conversion_cost(*l->returns.data[i], t->elem);
        if (cost < 0) return -1;
        if (cost > worst) worst = cost;
    }
    return worst;
}

static void adapt_lambda(Expr *e, Type *t) {
    Lambda *l = e->lambda;
    if (l->method_name) {
        fill_method_ref(e, t->params.data, t->params.len, t->elem);
    } else if (!l->is_checked) {
        check_lambda_body(e, t->params.data, t->elem);
    } else if (t->elem != &ty_void) {
        for (int i = 0; i < l->returns.len; i++) coerce(l->returns.data[i], t->elem);
    }
    e->type = t;
}

// Pourquoi le type de cette fonction est encore inconnu.
static const char *why_pending(const Expr *e) {
    if (e->kind != EX_LAMBDA) return "impossible de deviner le type de cette fonction";
    const Lambda *l = e->lambda;
    if (l->method_name)
        return arena_printf("« %s » a plusieurs surcharges ; précisez le type attendu : let f: (type) => type = %s",
                            l->method_name, l->method_name);
    if (l->is_checked) return "impossible de deviner le type renvoyé par cette fonction ; précisez le type de la variable";
    const char *params = "";
    for (int i = 0; i < l->params.len; i++) {
        const Param *p = &l->params.data[i];
        params = arena_printf("%s%s%s: %s", params, i ? ", " : "", p->name, p->is_typed ? type_name(p->type) : "type");
    }
    return arena_printf("impossible de deviner le type des paramètres ; précisez-le : (%s) => ...", params);
}

static void explain_lambda(Expr *e, Type *t, const char *what) {
    const Lambda *l = e->lambda;
    Type *f = underlying(t);
    if (f->kind != TY_FUNC) {
        diag_error(e->span, "%s : « %s » attendu, mais ceci est une fonction%s", what, type_name(t), call_hint(e));
        return;
    }
    if (l->method_name) {
        Method **list;
        int n;
        methods_of(l->method_owner, &list, &n);
        diag_error(e->span, "%s : « %s » attendu, ce qui ne convient pas à « %s »", what, type_name(f), l->method_name);
        for (int i = 0; i < n; i++)
            if (!strcmp(list[i]->name, l->method_name))
                diag_note(list[i]->span, "méthode : %s, qui renvoie « %s »", signature(list[i]), type_name(list[i]->ret));
        return;
    }
    if (l->params.len != f->params.len) {
        diag_error(e->span, "%s : « %s » attendu, mais cette fonction a %d paramètre%s", what, type_name(f),
                   l->params.len, l->params.len > 1 ? "s" : "");
        return;
    }
    for (int i = 0; i < l->params.len; i++) {
        const Param *p = &l->params.data[i];
        if (!p->is_typed || p->type == f->params.data[i]) continue;
        diag_error(p->span, "%s : « %s » attendu ; le paramètre « %s » doit donc être de type « %s »", what,
                   type_name(f), p->name, type_name(f->params.data[i]));
        return;
    }
    int errors = diag_error_count();
    settle_returns(e, f->elem); // la faute vient d'une valeur renvoyée
    if (errors == diag_error_count()) diag_error(e->span, "%s : « %s » attendu, « %s » reçu", what, type_name(t),
                                                 type_name(e->type));
}

static void check_name(Expr *e) {
    Local *l = find_local(e->name);
    if (l) {
        use_local(l);
        e->kind = EX_LOCAL;
        e->local = l;
        bool nonnull = l->nonnull && !l->written_by_lambda;
        e->type = nonnull ? l->type->elem : l->type;
        if (nonnull && l->is_var) vec_push(&narrowed, ((Narrowed){l, e->span, l->owner != lambda, false}));
        return;
    }
    TypeDecl *owner = method ? method->owner : NULL;
    Field *f = owner ? find_field(owner, e->name) : NULL;
    if (f) { // champ de l'objet courant, sans écrire « this. »
        Expr *base = this_expr(e->span);
        e->kind = EX_FIELD;
        e->field.name = f->name;
        e->field.name_span = e->span;
        e->field.base = base;
        e->field.field = f;
        e->type = f->type;
        check_field_read(e);
        return;
    }
    if (owner && !has_method(owner, e->name)) owner = NULL;
    if (!owner && is_ambiguous(e->name, e->span, true)) {
        e->type = &ty_error;
        return;
    }
    if (owner || has_method(NULL, e->name)) {
        make_method_ref(e, owner, e->name, NULL);
        return;
    }
    e->type = &ty_error;
    if (let_name && !strcmp(let_name, e->name))
        diag_error(e->span, "« %s » n'existe pas encore dans sa propre valeur%s", e->name, recursion_hint());
    else if (is_builtin_name(e->name)) {
        int args = system_method(e->name) ? system_method(e->name)->args : 1;
        diag_error(e->span, "« %s » n'est pas une valeur ; écrivez %s => %s(%s)", e->name,
                   args == 2 ? "(x, y)" : args ? "x" : "()", e->name, args == 2 ? "x, y" : args ? "x" : "");
    } else if (find_type(e->name))
        diag_error(e->span, find_type(e->name)->is_enum ? "« %1$s » est un enum ; écrivez %1$s.Cas"
                                                        : "« %1$s » est un type, pas une valeur", e->name);
    else
        diag_error(e->span, "nom inconnu « %s »%s", e->name, suggest_case(e->name));
}

static bool holds_float(const Type *t) { // float, float?, float[]...
    while (t->elem) t = t->elem;
    return t == &ty_float;
}

// Type commun à plusieurs valeurs : celui, parmi leurs types, vers lequel toutes se
// convertissent. 1 et 2.5 ont pour type commun double. Il n'y en a deux possibles que si
// des littéraux décimaux, qui s'adaptent, accompagnent un float : c'est alors float, quels
// que soient leur nombre et leur ordre. Convertit les valeurs vers ce type. Renvoie
// ty_untyped si le contexte doit décider ([], null).
static Type *unify_values(ExprList *values, Span at, const char *what) {
    VEC(Type *) candidates = {0};
    bool known = false, has_null = false;
    for (int i = 0; i < values->len; i++) {
        Type *t = values->data[i]->type;
        if (t == &ty_error) return &ty_error;
        has_null |= may_be_null(values->data[i]);
    }
    for (int i = 0; i < values->len; i++) {
        Type *t = values->data[i]->type;
        if (t == &ty_null || t == &ty_untyped || t == &ty_lambda) continue;
        known = true;
        Type *options[] = {t, has_null && !is_nullable(t) ? nullable_of(t) : t};
        for (int k = 0; k < 2; k++) {
            bool seen = false;
            for (int j = 0; j < candidates.len; j++) seen |= candidates.data[j] == options[k];
            if (!seen) vec_push(&candidates, options[k]);
        }
    }
    if (!known) return &ty_untyped;
    Type *best = NULL;
    for (int c = 0; c < candidates.len; c++) {
        bool fits = true;
        for (int i = 0; i < values->len && fits; i++) fits = conversion_cost(values->data[i], candidates.data[c]) >= 0;
        if (fits && (!best || holds_float(candidates.data[c]))) best = candidates.data[c];
    }
    if (!best) {
        Expr *first = values->data[0];
        for (int i = 1; i < values->len; i++) {
            Expr *x = values->data[i];
            if (conversion_cost(x, first->type) >= 0 || conversion_cost(first, x->type) >= 0) continue;
            diag_error(x->span, "%s doivent avoir le même type : « %s » et « %s »", what, type_name(first->type),
                       type_name(x->type));
            return &ty_error;
        }
        diag_error(at, "%s n'ont pas de type commun", what);
        return &ty_error;
    }
    for (int i = 0; i < values->len; i++) coerce(&values->data[i], best);
    return best;
}

static void check_array(Expr *e) {
    for (int i = 0; i < e->elems.len; i++) check_value(e->elems.data[i]);
    Type *t = unify_values(&e->elems, e->span, "les éléments d'un tableau");
    e->type = t == &ty_error || t == &ty_untyped ? t : array_of(t);
}

// Deux constantes écrites dans le source sont-elles égales ?
static bool same_constant(const Expr *x, const Expr *y) {
    if (x->kind != y->kind) return false;
    if (x->kind == EX_STRING) return x->str.len == y->str.len && !memcmp(x->str.text, y->str.text, (size_t)x->str.len);
    return (x->kind == EX_INT || x->kind == EX_CHAR) && x->ival == y->ival;
}

static void check_map(Expr *e) {
    ExprList *keys = &e->map.keys, *values = &e->map.values;
    for (int i = 0; i < keys->len; i++) {
        check_value(keys->data[i]);
        check_value(values->data[i]);
    }
    e->type = &ty_error;
    Type *key = unify_values(keys, e->span, "les clés d'un dictionnaire");
    Type *value = unify_values(values, e->span, "les valeurs d'un dictionnaire");
    if (key == &ty_untyped) diag_error(keys->data[0]->span, "null et [] ne peuvent pas servir de clé");
    if (key == &ty_untyped || !check_key_type(key, keys->data[0]->span)) return;
    for (int i = 0; i < keys->len; i++)
        for (int j = 0; j < i; j++) {
            const Expr *a = keys->data[j], *b = keys->data[i];
            if (same_constant(a, b) || (a->kind == EX_BOOL && b->kind == EX_BOOL && a->bval == b->bval)
                || (a->kind == EX_CASE && b->kind == EX_CASE && a->case_.which == b->case_.which)) {
                diag_error(b->span, "cette clé est déjà présente plus haut");
                break;
            }
        }
    e->type = value == &ty_error || value == &ty_untyped ? value : map_of(key, value);
}

static void check_index(Expr *e) {
    check_value(e->index.base);
    check_value(e->index.index);
    Type *t = underlying(e->index.base->type);
    e->type = &ty_error;
    if (t == &ty_error) return;
    if (t->kind != TY_ARRAY && t->kind != TY_MAP && t != &ty_string) {
        diag_error(e->index.base->span, "« [ ] » s'applique aux tableaux, aux dictionnaires et aux chaînes, pas à « %s »",
                   type_name(t));
        return;
    }
    if (!check_not_null(e->index.base)) return;
    if (t->kind == TY_MAP) { // null si la clé est absente
        coerce_or_error(&e->index.index, t->key, "clé");
        e->type = is_nullable(t->elem) ? t->elem : nullable_of(t->elem);
        return;
    }
    coerce_or_error(&e->index.index, &ty_int, "indice");
    e->type = t == &ty_string ? &ty_char : t->elem;
}

typedef struct {
    const char *name;
    Builtin builtin;
    int min_args, max_args;
    const char *usage; // rappelé si les arguments ne conviennent pas ; NULL si évident
} ArrayMethod;

static const ArrayMethod *array_method(const char *name) {
    static const ArrayMethod methods[] = {
        {"push", BUILTIN_PUSH, 1, 1, NULL},
        {"pop", BUILTIN_POP, 0, 0, NULL},
        {"copy", BUILTIN_COPY, 0, 0, NULL},
        {"insert", BUILTIN_INSERT, 2, 2, "insert(position, valeur)"},
        {"removeAt", BUILTIN_REMOVE_AT, 1, 1, "removeAt(position)"},
        {"reverse", BUILTIN_REVERSE, 0, 0, NULL},
        {"slice", BUILTIN_SLICE, 1, 2, "slice(début, fin exclue)"},
        {"indexOf", BUILTIN_ARRAY_INDEX_OF, 1, 1, "indexOf(valeur)"},
        {"contains", BUILTIN_ARRAY_CONTAINS, 1, 1, "contains(valeur)"},
        {"join", BUILTIN_JOIN, 1, 1, "join(séparateur)"},
        {"sort", BUILTIN_SORT, 0, 0, "pour choisir le critère, utilisez sortBy(x => ...)"},
        {"sortBy", BUILTIN_SORT_BY, 1, 1, "sortBy(x => critère)"},
        {"find", BUILTIN_FIND, 1, 1, "find(x => condition)"},
        {"filter", BUILTIN_FILTER, 1, 1, "filter(x => condition)"},
        {"map", BUILTIN_MAP_EACH, 1, 1, "map(x => valeur)"},
        {"any", BUILTIN_ANY, 1, 1, "any(x => condition)"},
        {"all", BUILTIN_ALL, 1, 1, "all(x => condition)"},
    };
    for (size_t i = 0; i < sizeof methods / sizeof *methods; i++)
        if (!strcmp(methods[i].name, name)) return &methods[i];
    return NULL;
}

static bool takes_lambda(Type *receiver, const char *name) {
    const ArrayMethod *m = underlying(receiver)->kind == TY_ARRAY ? array_method(name) : NULL;
    return m && m->builtin >= BUILTIN_SORT_BY;
}

static bool is_sortable(const Type *t) { return is_numeric(t) || t == &ty_char || t == &ty_string; }

static bool is_searchable(const Type *t) { // « == » suffit à comparer deux valeurs
    return is_printable(t) || t->kind == TY_CLASS || (is_nullable(t) && t->elem->kind == TY_CLASS);
}

// Prépare la fonction donnée à filter, map... sous la forme x => expression, que le
// générateur écrit directement dans une boucle, sans appel. Une fonction rangée ailleurs,
// ou écrite entre accolades, devient x => f(x), où `bound` est f, évaluée une seule fois.
// `ret` : type attendu, ou NULL. Renvoie le type de l'expression, ty_error en cas d'erreur.
static Type *check_element_function(Expr **arg, Type *elem, Type *ret, const ArrayMethod *m) {
    Expr *f = *arg;
    Lambda *l = f->kind == EX_LAMBDA ? f->lambda : NULL;
    if (l && !l->method_name) {
        Param *p = &l->params.data[0];
        if (l->params.len != 1) {
            diag_error(f->span, "la fonction donnée à « %s » reçoit un seul élément : %s", m->name, m->usage);
            return &ty_error;
        }
        Type *given = p->is_typed ? resolve_type(&p->type_ref, false) : elem;
        if (given == &ty_error) return given;
        if (given != elem) {
            diag_error(p->span, "les éléments de ce tableau sont de type « %s », pas « %s »", type_name(elem),
                       type_name(given));
            return &ty_error;
        }
        if (!l->is_block) {
            int start = scope.len, first_read = narrowed.len;
            p->local = add_local(p->name, p->span, elem, start);
            p->local->is_param = true;
            check_value(l->body);
            scope.len = start;
            check_narrowed_in_loop(first_read, start); // l'expression est évaluée dans une boucle
            return f->type = l->body->type;
        }
        remember_scope(l);
        Type *result = check_lambda_body(f, &elem, ret);
        if (!result) diag_error(f->span, "impossible de deviner le type renvoyé par cette fonction");
        if (!result || result == &ty_error) return &ty_error;
        f->type = func_of(&elem, 1, result);
    }
    if (f->type == &ty_error) return f->type;
    Lambda *each = NEW(Lambda);
    Expr *e = NEW(Expr), *call = NEW(Expr);
    Local *x = NEW(Local);
    *x = (Local){.name = "x", .span = f->span, .type = elem, .is_param = true, .owner = lambda};
    vec_push(&each->params, ((Param){.name = x->name, .span = f->span, .local = x}));
    if (l && l->method_name) {
        *call = (Expr){.kind = EX_CALL, .span = f->span, .call = {.name = l->method_name, .name_span = f->span}};
        each->bound = l->bound;
        each->bound_value = l->bound_value;
        if (l->bound) call->call.receiver = local_expr(l->bound, f->span);
        else if (l->method_owner) call->call.receiver = new_this(f->span);
        vec_push(&call->call.args, local_expr(x, f->span));
    } else {
        Type *t = underlying(f->type);
        if (t->kind != TY_FUNC) {
            diag_error(f->span, "« %s » attend une fonction à appeler pour chaque élément : %s", m->name, m->usage);
            return &ty_error;
        }
        if (t->params.len != 1 || t->params.data[0] != elem) {
            diag_error(f->span, "« %s » attend une fonction qui reçoit un « %s », pas « %s »", m->name, type_name(elem),
                       type_name(f->type));
            return &ty_error;
        }
        if (!check_not_null(f)) return &ty_error;
        each->bound = NEW(Local);
        *each->bound = (Local){.name = "f", .span = f->span, .type = t, .owner = lambda};
        each->bound_value = f;
        *call = (Expr){.kind = EX_APPLY, .span = f->span, .apply = {.callee = local_expr(each->bound, f->span)}};
        vec_push(&call->apply.args, local_expr(x, f->span));
    }
    check_value(call);
    each->body = call;
    *e = (Expr){.kind = EX_LAMBDA, .span = f->span, .type = call->type, .lambda = each};
    *arg = e;
    return e->type;
}

static void check_array_call(Expr *e, Type *t) {
    ExprList *args = &e->call.args;
    const char *name = e->call.name;
    const ArrayMethod *m = array_method(name);
    Type *elem = t->elem;
    if (!m) {
        diag_error(e->call.name_span, !strcmp(name, "remove")
                   ? "« %s » n'a pas de méthode « %s » ; utilisez removeAt(position)"
                   : "« %s » n'a pas de méthode « %s »", type_name(t), name);
        return;
    }
    Builtin b = e->call.builtin = m->builtin;
    if (args->len < m->min_args || args->len > m->max_args) {
        diag_error(e->call.name_span, "« %s » attend %s argument%s, %d reçu%s%s%s", name,
                   m->min_args != m->max_args ? "1 ou 2" : m->max_args == 2 ? "2" : m->max_args ? "1" : "0",
                   m->max_args > 1 ? "s" : "", args->len, args->len > 1 ? "s" : "", m->usage ? " : " : "",
                   m->usage ? m->usage : "");
        return;
    }
    const char *what = arena_printf("argument de « %s »", name);
    Type *body = NULL;
    if (b >= BUILTIN_SORT_BY) {
        body = check_element_function(&args->data[0], elem, b == BUILTIN_SORT_BY || b == BUILTIN_MAP_EACH ? NULL : &ty_bool, m);
        if (body == &ty_error) return;
    }
    switch (b) {
    case BUILTIN_PUSH:
        e->type = &ty_void;
        coerce_or_error(&args->data[0], elem, what);
        return;
    case BUILTIN_POP: e->type = elem; return;
    case BUILTIN_COPY: e->type = t; return;
    case BUILTIN_REVERSE: e->type = &ty_void; return;
    case BUILTIN_INSERT:
        e->type = &ty_void;
        coerce_or_error(&args->data[0], &ty_int, "position de « insert »");
        coerce_or_error(&args->data[1], elem, "valeur de « insert »");
        return;
    case BUILTIN_REMOVE_AT: case BUILTIN_SLICE:
        e->type = b == BUILTIN_SLICE ? t : elem;
        for (int i = 0; i < args->len; i++) coerce_or_error(&args->data[i], &ty_int, what);
        return;
    case BUILTIN_ARRAY_INDEX_OF: case BUILTIN_ARRAY_CONTAINS:
        e->type = b == BUILTIN_ARRAY_CONTAINS ? &ty_bool : nullable_of(&ty_int);
        if (!is_searchable(elem))
            diag_error(e->call.name_span, "« %s » ne sait pas comparer des « %s » ; utilisez find ou any avec une "
                       "condition : x => ...", name, type_name(elem));
        else
            coerce_or_error(&args->data[0], elem, what);
        return;
    case BUILTIN_JOIN:
        e->type = &ty_string;
        if (elem != &ty_string)
            diag_error(e->call.name_span, "« join » assemble des string, pas des « %s »%s", type_name(elem),
                       is_printable(elem) ? " ; convertissez-les d'abord : map(x => string(x))" : "");
        if (args->data[0]->type == &ty_char) make_string(args->data[0]);
        coerce_or_error(&args->data[0], &ty_string, "séparateur de « join »");
        return;
    case BUILTIN_SORT:
        e->type = &ty_void;
        if (!is_sortable(elem))
            diag_error(e->call.name_span, "« sort » ne sait pas classer des « %s » ; donnez un critère : sortBy(x => ...)",
                       type_name(elem));
        return;
    case BUILTIN_SORT_BY:
        e->type = &ty_void;
        if (!is_sortable(body))
            diag_error(args->data[0]->lambda->body->span, "un critère de tri est un nombre, un char ou une string, pas « %s »",
                       type_name(body));
        return;
    case BUILTIN_MAP_EACH:
        if (body == &ty_null || body == &ty_untyped || body == &ty_lambda)
            diag_error(args->data[0]->lambda->body->span, "impossible de deviner le type des éléments produits par « map »");
        else e->type = array_of(body);
        return;
    default:
        e->type = b == BUILTIN_FILTER ? t : b == BUILTIN_FIND ? (is_nullable(elem) ? elem : nullable_of(elem)) : &ty_bool;
        coerce_or_error(&args->data[0]->lambda->body, &ty_bool, arena_printf("condition de « %s »", name));
        return;
    }
}

static Builtin map_method(const char *name) {
    static const struct { const char *name; Builtin builtin; } methods[] = {
        {"contains", BUILTIN_MAP_CONTAINS}, {"get", BUILTIN_MAP_GET},       {"remove", BUILTIN_MAP_REMOVE},
        {"keys", BUILTIN_MAP_KEYS},         {"values", BUILTIN_MAP_VALUES}, {"copy", BUILTIN_MAP_COPY},
    };
    for (size_t i = 0; i < sizeof methods / sizeof *methods; i++)
        if (!strcmp(methods[i].name, name)) return methods[i].builtin;
    return BUILTIN_NONE;
}

static void check_map_call(Expr *e, Type *t) {
    ExprList *args = &e->call.args;
    const char *name = e->call.name;
    Builtin b = map_method(name);
    if (!b) {
        diag_error(e->call.name_span, !strcmp(name, "push")
                   ? "« %s » n'a pas de méthode « %s » ; pour ajouter une valeur : dictionnaire[clé] = valeur"
                   : "« %s » n'a pas de méthode « %s »", type_name(t), name);
        return;
    }
    int expected = b == BUILTIN_MAP_GET ? 2 : b == BUILTIN_MAP_CONTAINS || b == BUILTIN_MAP_REMOVE;
    e->call.builtin = b;
    e->type = b == BUILTIN_MAP_GET ? t->elem : b == BUILTIN_MAP_KEYS ? array_of(t->key)
            : b == BUILTIN_MAP_VALUES ? array_of(t->elem) : b == BUILTIN_MAP_COPY ? t : &ty_bool;
    if (args->len != expected) {
        diag_error(e->call.name_span, "« %s » attend %d argument%s, %d reçu%s%s", name, expected, expected > 1 ? "s" : "",
                   args->len, args->len > 1 ? "s" : "", b == BUILTIN_MAP_GET ? " : get(clé, valeur si absente)" : "");
        return;
    }
    if (expected) coerce_or_error(&args->data[0], t->key, arena_printf("clé de « %s »", name));
    if (expected == 2) coerce_or_error(&args->data[1], t->elem, "valeur par défaut de « get »");
}

typedef struct {
    const char *name;
    Builtin builtin;
    int min_args, max_args;
    bool text; // arguments : string ou char ; sinon int
} StringMethod;

static const StringMethod string_methods[] = {
    {"substring", BUILTIN_SUBSTRING, 1, 2, false},    {"indexOf", BUILTIN_INDEX_OF, 1, 1, true},
    {"contains", BUILTIN_CONTAINS, 1, 1, true},       {"startsWith", BUILTIN_STARTS_WITH, 1, 1, true},
    {"endsWith", BUILTIN_ENDS_WITH, 1, 1, true},      {"split", BUILTIN_SPLIT, 1, 1, true},
    {"trim", BUILTIN_TRIM, 0, 0, false},              {"toInt", BUILTIN_TO_INT, 0, 0, false},
    {"toDouble", BUILTIN_TO_DOUBLE, 0, 0, false},
};

static const StringMethod *string_method(const char *name) {
    for (size_t i = 0; i < sizeof string_methods / sizeof *string_methods; i++)
        if (!strcmp(string_methods[i].name, name)) return &string_methods[i];
    return NULL;
}

static void check_string_call(Expr *e) {
    ExprList *args = &e->call.args;
    const StringMethod *m = string_method(e->call.name);
    if (!m) {
        diag_error(e->call.name_span, "« string » n'a pas de méthode « %s »", e->call.name);
        return;
    }
    e->call.builtin = m->builtin;
    switch (m->builtin) {
    case BUILTIN_SUBSTRING: case BUILTIN_TRIM: e->type = &ty_string; break;
    case BUILTIN_INDEX_OF: case BUILTIN_TO_INT: e->type = nullable_of(&ty_int); break;
    case BUILTIN_TO_DOUBLE: e->type = nullable_of(&ty_double); break;
    case BUILTIN_SPLIT: e->type = array_of(&ty_string); break;
    default: e->type = &ty_bool; break;
    }
    if (args->len < m->min_args || args->len > m->max_args) {
        diag_error(e->call.name_span, "« %s » attend %s, %d reçu%s", m->name,
                   m->max_args == 0 ? "0 argument" : m->max_args == 1 ? "1 argument" : "1 ou 2 arguments",
                   args->len, args->len > 1 ? "s" : "");
        return;
    }
    for (int i = 0; i < args->len; i++) {
        if (m->text && args->data[i]->type == &ty_char) make_string(args->data[i]);
        coerce_or_error(&args->data[i], m->text ? &ty_string : &ty_int, arena_printf("argument de « %s »", m->name));
    }
}

static bool check_not_null(Expr *base) {
    if (!is_nullable(base->type)) return true;
    diag_error(base->span, "cette valeur de type « %s » %s", type_name(base->type), null_advice(base));
    return false;
}

static void check_this(Expr *e) {
    e->type = &ty_error;
    if (method && method->owner) {
        e->type = &method->owner->type;
        use_this(e->span);
    } else diag_error(e->span, "« this » n'existe que dans les méthodes d'une classe");
}

// Si e est le nom d'un enum (et pas une variable du même nom), renvoie cet enum.
static TypeDecl *enum_named(const Expr *e) {
    if (e->kind != EX_NAME || find_local(e->name)) return NULL;
    if (method && method->owner && find_field(method->owner, e->name)) return NULL;
    TypeDecl *d = find_type(e->name);
    return d && d->is_enum ? d : NULL;
}

static const char *case_text(const EnumCase *c) { // Cercle(rayon: double)
    const char *s = c->name;
    for (int i = 0; i < c->fields.len; i++)
        s = arena_printf("%s%s%s: %s", s, i ? ", " : "(", c->fields.data[i]->name, type_name(c->fields.data[i]->type));
    return c->fields.len ? arena_printf("%s)", s) : s;
}

// Enum.Cas ou Enum.Cas(valeurs) ; `args` est NULL sans parenthèses.
static void check_case(Expr *e, TypeDecl *d, const char *name, Span name_span, const ExprList *args) {
    EnumCase *c = find_case(d, name);
    ExprList values = {0};
    if (args) values = *args;
    if (is_ambiguous(d->name, e->span, false)) {
        e->type = &ty_error;
        return;
    }
    e->type = &d->type;
    if (!c) {
        diag_error(name_span, "l'enum « %s » n'a pas de cas « %s »", d->name, name);
        e->type = &ty_error;
        return;
    }
    e->kind = EX_CASE;
    e->case_.which = c;
    e->case_.args = values;
    if (args && !c->fields.len)
        diag_error(name_span, "« %s » ne transporte pas de données ; écrivez %s.%s", name, d->name, name);
    else if (values.len != c->fields.len)
        diag_error(name_span, "« %s » attend %d valeur%s, %d reçue%s : %s.%s", name, c->fields.len,
                   c->fields.len > 1 ? "s" : "", values.len, values.len > 1 ? "s" : "", d->name, case_text(c));
    else
        for (int i = 0; i < values.len; i++)
            coerce_or_error(&e->case_.args.data[i], c->fields.data[i]->type,
                            arena_printf("donnée « %s » de « %s »", c->fields.data[i]->name, name));
}

static void check_field(Expr *e) {
    Expr *base = e->field.base;
    const char *name = e->field.name;
    TypeDecl *enum_decl = enum_named(base);
    if (enum_decl) {
        check_case(e, enum_decl, name, e->field.name_span, NULL);
        return;
    }
    if (base->kind == EX_THIS) check_this(base); // this.champ est permis sur un objet incomplet
    else check_value(base);
    e->type = &ty_error;
    if (base->type == &ty_error) return;
    Type *bt = underlying(base->type);
    if (bt == &ty_string || bt->kind == TY_ARRAY || bt->kind == TY_MAP) {
        if (!strcmp(name, "length")) {
            if (!check_not_null(base)) return;
            e->kind = EX_LENGTH;
            e->operand = base;
            e->type = &ty_int;
        } else {
            if (bt == &ty_string ? string_method(name) != NULL
                : bt->kind == TY_MAP ? map_method(name) != BUILTIN_NONE : array_method(name) != NULL)
                diag_error(e->field.name_span, "« %s » est une méthode ; pour l'appeler, écrivez %s()", name, name);
            else
                diag_error(e->field.name_span, "« %s » n'a pas de champ « %s »", type_name(bt), name);
        }
        return;
    }
    if (!bt->decl) {
        diag_error(e->field.name_span, "« %s » n'a pas de champs", type_name(bt));
        return;
    }
    Field *f = find_field(bt->decl, name);
    if (!f) {
        if (has_method(bt->decl, name)) {
            if (check_not_null(base)) make_method_ref(e, bt->decl, name, base->kind == EX_THIS ? NULL : base);
        } else
            diag_error(e->field.name_span, bt->decl->is_enum
                       ? "« %s » n'a pas de champ « %s » ; les données d'un cas se lisent avec « match »"
                       : "« %s » n'a pas de champ « %s »", bt->decl->name, name);
        return;
    }
    e->type = f->type;
    if (!check_not_null(base)) return;
    e->field.field = f;
    check_field_read(e);
}

// Appel d'une fonction rangée dans une valeur. L'expression qui la donne est déjà analysée.
static void check_apply(Expr *e) {
    Expr *f = e->apply.callee;
    ExprList *args = &e->apply.args;
    for (int i = 0; i < args->len; i++) check_value(args->data[i]);
    e->type = &ty_error;
    Type *t = underlying(f->type);
    if (t == &ty_error) return;
    if (t->kind != TY_FUNC) {
        if (t == &ty_lambda) diag_error(f->span, "%s", why_pending(f));
        else diag_error(f->span, "une valeur de type « %s » n'est pas une fonction et ne peut pas être appelée", type_name(t));
        return;
    }
    if (!check_not_null(f)) return;
    e->type = t->elem;
    if (args->len != t->params.len) {
        diag_error(e->span, "cette fonction de type « %s » attend %d argument%s, %d reçu%s", type_name(t), t->params.len,
                   t->params.len > 1 ? "s" : "", args->len, args->len > 1 ? "s" : "");
        return;
    }
    for (int i = 0; i < args->len; i++)
        coerce_or_error(&args->data[i], t->params.data[i],
                        args->len > 1 ? arena_printf("argument %d de la fonction", i + 1) : "argument de la fonction");
}

// f(x) ou objet.action(x), où f est une variable et action un champ : ce sont des fonctions
// rangées dans des valeurs, pas des méthodes. Renvoie l'expression qui les donne, ou NULL.
static Expr *function_value(Expr *e) {
    const char *name = e->call.name;
    Expr *receiver = e->call.receiver, *f = NEW(Expr);
    f->span = e->call.name_span;
    if (receiver) {
        TypeDecl *d = underlying(receiver->type)->decl;
        Field *field = d && !has_method(d, name) ? find_field(d, name) : NULL;
        if (!field || underlying(field->type)->kind != TY_FUNC) return NULL;
        f->kind = EX_FIELD;
        f->span = span_join(receiver->span, e->call.name_span);
        f->type = check_not_null(receiver) ? field->type : &ty_error;
        f->field.base = receiver;
        f->field.name = name;
        f->field.name_span = e->call.name_span;
        f->field.field = field;
        return f;
    }
    Local *l = find_local(name);
    Field *field = !l && method && method->owner ? find_field(method->owner, name) : NULL;
    if (!l && !field) return NULL;
    if (underlying(l ? l->type : field->type)->kind != TY_FUNC) return NULL;
    f->kind = EX_NAME;
    f->name = name;
    check_name(f);
    return f;
}

static Type *system_result(Builtin builtin) {
    switch (builtin) {
    case BUILTIN_READ_FILE: case BUILTIN_GET_ENV: case BUILTIN_CREATE_TEMP_FOLDER: return nullable_of(&ty_string);
    case BUILTIN_READ_LINES: return nullable_of(array_of(&ty_string));
    case BUILTIN_RUN_PROGRAM: return nullable_of(&ty_int);
    default: return &ty_bool;
    }
}

static void check_system_call(Expr *e, const SystemMethod *m) {
    ExprList *args = &e->call.args;
    e->call.builtin = m->builtin;
    e->type = system_result(m->builtin);
    if (args->len != m->args) {
        const char *expected = m->args ? arena_printf("attend %d argument%s", m->args, m->args > 1 ? "s" : "")
                                       : "n'attend aucun argument";
        diag_error(e->call.name_span, "« %s » %s, %d reçu%s : %s(%s%s%s)", m->name, expected, args->len,
                   args->len > 1 ? "s" : "", m->name, m->args ? m->params[0] : "", m->args > 1 ? ", " : "",
                   m->args > 1 ? m->params[1] : "");
        return;
    }
    for (int i = 0; i < args->len; i++)
        coerce_or_error(&args->data[i], i && m->builtin == BUILTIN_RUN_PROGRAM ? array_of(&ty_string) : &ty_string,
                        arena_printf("%s de « %s »", m->params[i], m->name));
}

static void check_call(Expr *e) {
    ExprList *args = &e->call.args;
    const char *name = e->call.name;
    e->type = &ty_error;
    TypeDecl *enum_decl = e->call.receiver ? enum_named(e->call.receiver) : NULL;
    if (e->call.receiver && !enum_decl) check_value(e->call.receiver);
    Expr *f = enum_decl ? NULL : function_value(e);
    if (f) {
        ExprList given = *args;
        e->kind = EX_APPLY;
        e->apply.callee = f;
        e->apply.args = given;
        check_apply(e);
        return;
    }
    bool each = e->call.receiver && !enum_decl && takes_lambda(e->call.receiver->type, name);
    for (int i = 0; i < args->len; i++)
        if (!each || args->data[i]->kind != EX_LAMBDA) check_value(args->data[i]); // sinon, voir check_element_function
    if (enum_decl) {
        ExprList given = *args;
        check_case(e, enum_decl, name, e->call.name_span, &given);
        return;
    }

    if (e->call.receiver) {
        Type *t = underlying(e->call.receiver->type);
        if (t == &ty_error) return;
        if (t->kind == TY_ARRAY || t->kind == TY_MAP || t == &ty_string) {
            if (!check_not_null(e->call.receiver)) return;
            if (t == &ty_string) check_string_call(e);
            else if (t->kind == TY_MAP) check_map_call(e, t);
            else check_array_call(e, t);
            return;
        }
        if (t->kind != TY_CLASS || !has_method(t->decl, name)) {
            diag_error(e->call.name_span, "« %s » n'a pas de méthode « %s »",
                       t->decl ? t->decl->name : type_name(t), name);
            return;
        }
        if (check_not_null(e->call.receiver)) resolve_overload(e, t->decl->methods.data, t->decl->methods.len);
        return;
    }
    if (method && method->owner && has_method(method->owner, name)) {
        check_this_complete(e->call.name_span);
        e->call.receiver = this_expr(e->call.name_span);
        resolve_overload(e, method->owner->methods.data, method->owner->methods.len);
        return;
    }
    e->call.builtin = print_method(name);
    if (!strcmp(name, "readLine")) { // le message affiché avant la saisie est facultatif
        e->call.builtin = BUILTIN_READLINE;
        e->type = nullable_of(&ty_string);
        if (args->len > 1) diag_error(e->call.name_span, "« readLine » attend au plus un message, %d reçus", args->len);
        else if (args->len) make_printable(args->data[0]);
        return;
    }
    if (system_method(name)) {
        check_system_call(e, system_method(name));
        return;
    }
    if (e->call.builtin) {
        e->type = &ty_void;
        bool needs_value = e->call.builtin == BUILTIN_PRINTF || e->call.builtin == BUILTIN_EPRINTF;
        if (args->len > 1 || (args->len == 0 && needs_value)) {
            diag_error(e->call.name_span, "« %s » attend une seule valeur ; pour en afficher "
                       "plusieurs, utilisez l'interpolation \"${...}\"", name);
        } else if (args->len == 1) {
            make_printable(args->data[0]);
        }
        return;
    }
    if (is_ambiguous(name, e->call.name_span, true)) return;
    if (!has_method(NULL, name)) {
        TypeDecl *d = find_type(name);
        const Local *local = find_local(name);
        if (d && d->constructors.len)
            resolve_overload(e, d->constructors.data, d->constructors.len);
        else if (d)
            diag_error(e->call.name_span, d->is_enum ? "« %1$s » est un enum ; écrivez %1$s.Cas"
                                                     : "« %1$s » est un type ; une valeur se crée avec %1$s { champ: valeur }",
                       name);
        else if (local && local->type == &ty_error)
            return; // l'erreur est déjà signalée
        else if (local)
            diag_error(e->call.name_span, "« %s » est une variable, pas une méthode", name);
        else if (let_name && !strcmp(let_name, name))
            diag_error(e->call.name_span, "« %s » n'existe pas encore dans sa propre valeur%s", name, recursion_hint());
        else
            diag_error(e->call.name_span, "méthode inconnue « %s »%s", name, suggest_case(name));
        return;
    }
    resolve_overload(e, here->methods.data, here->methods.len);
}

static void check_object(Expr *e) {
    TypeDecl *d = find_type(e->object.name);
    e->type = &ty_error;
    for (int i = 0; i < e->object.fields.len; i++) check_value(e->object.fields.data[i].value);
    if (!d) diag_error(e->object.name_span, "type inconnu « %s »%s", e->object.name, suggest_import(e->object.name));
    if (!d || is_ambiguous(e->object.name, e->object.name_span, false)) return;
    if (d->is_enum) {
        diag_error(e->object.name_span, "« %s » est un enum ; écrivez %s.Cas", d->name, d->name);
        return;
    }
    e->object.decl = d;
    e->type = &d->type;
    if (d->constructors.len) {
        diag_error(e->object.name_span, "« %s » a un constructeur ; créez l'objet avec %s(...)", d->name, d->name);
        for (int i = 0; i < d->constructors.len; i++)
            diag_note(d->constructors.data[i]->span, "constructeur : %s", signature(d->constructors.data[i]));
        return;
    }
    for (int i = 0; i < e->object.fields.len; i++) {
        FieldInit *fi = &e->object.fields.data[i];
        fi->field = find_field(d, fi->name);
        if (!fi->field) {
            diag_error(fi->span, "« %s » n'a pas de champ « %s »", d->name, fi->name);
            continue;
        }
        for (int j = 0; j < i; j++)
            if (e->object.fields.data[j].field == fi->field)
                diag_error(fi->span, "champ « %s » donné deux fois", fi->name);
        coerce_or_error(&fi->value, fi->field->type, arena_printf("champ « %s »", fi->name));
    }
    Buf missing = {0};
    for (int i = 0; i < d->fields.len; i++) {
        Field *f = d->fields.data[i];
        bool given = f->init || is_nullable(f->type); // un champ T? vaut null par défaut
        for (int j = 0; j < e->object.fields.len; j++) given |= e->object.fields.data[j].field == f;
        if (!given) buf_printf(&missing, "%s%s", missing.len ? ", " : "", f->name);
    }
    if (missing.len)
        diag_error(e->object.name_span, "valeur manquante pour : %s", missing.data);
    buf_free(&missing);
}

static const char *op_text(Op op) {
    static const char *const names[] = {
        [OP_NONE] = "=", [OP_ADD] = "+", [OP_SUB] = "-", [OP_MUL] = "*", [OP_DIV] = "/", [OP_MOD] = "%",
        [OP_EQ] = "==", [OP_NE] = "!=", [OP_LT] = "<", [OP_LE] = "<=", [OP_GT] = ">", [OP_GE] = ">=",
        [OP_AND] = "&&", [OP_OR] = "||", [OP_NEG] = "-", [OP_NOT] = "!",
    };
    return names[op];
}

// Amène deux opérandes numériques au même type.
static void unify_numeric(Expr **l, Expr **r) {
    Type *lt = (*l)->type, *rt = (*r)->type;
    if (lt == rt) return;
    bool l_literal = (*l)->kind == EX_INT || is_flexible(*l);
    bool r_literal = (*r)->kind == EX_INT || is_flexible(*r);
    if (l_literal && !r_literal && coerce(l, rt)) return;
    if (r_literal && !l_literal && coerce(r, lt)) return;
    if (lt->kind < rt->kind) coerce(l, rt); // int < float < double
    else coerce(r, lt);
}

static bool check_division(const Expr *divisor) {
    if (divisor->kind != EX_INT || divisor->ival != 0) return true;
    diag_error(divisor->span, "division par zéro");
    return false;
}

static void check_binary(Expr *e) {
    Op op = e->bin.op;
    Expr *l = e->bin.lhs, *r = e->bin.rhs;
    check_value(l);
    if (op == OP_AND || op == OP_OR) {
        // L'opérande droit n'est évalué que si le gauche est vrai (&&) ou faux (||).
        Flow before = flow_save();
        flow_assume(l, op == OP_AND);
        check_value(r);
        flow_restore(before);
        coerce_or_error(&e->bin.lhs, &ty_bool, arena_printf("opérande de « %s »", op_text(op)));
        coerce_or_error(&e->bin.rhs, &ty_bool, arena_printf("opérande de « %s »", op_text(op)));
        e->type = &ty_bool;
        return;
    }
    check_value(r);
    Type *lt = l->type, *rt = r->type;
    bool comparison = op >= OP_EQ && op <= OP_GE;
    e->type = comparison ? &ty_bool : &ty_error;
    if (lt == &ty_error || rt == &ty_error) return;

    if (is_numeric(lt) && is_numeric(rt)) {
        unify_numeric(&e->bin.lhs, &e->bin.rhs);
        Type *t = e->bin.lhs->type;
        if (op == OP_MOD && t != &ty_int) {
            diag_error(e->span, "« %% » ne s'applique qu'aux int");
            return;
        }
        if ((op == OP_DIV || op == OP_MOD) && t == &ty_int) check_division(e->bin.rhs);
        if (!comparison) e->type = t;
        return;
    }
    if (comparison && lt == &ty_char && rt == &ty_char) return; // ordre des codes Unicode
    bool text = (lt == &ty_string || lt == &ty_char) && (rt == &ty_string || rt == &ty_char);
    if (op == OP_ADD && text && (lt == &ty_string || rt == &ty_string)) {
        // a + b + c devient une seule concaténation.
        ExprList parts = {0};
        if (l->kind == EX_INTERP) parts = l->parts;
        else vec_push(&parts, l);
        vec_push(&parts, r);
        e->kind = EX_INTERP;
        e->parts = parts;
        e->type = &ty_string;
        return;
    }
    if (op == OP_EQ || op == OP_NE) {
        if (lt == rt && (lt == &ty_bool || lt == &ty_string)) return;
        if (lt == rt && lt->kind == TY_ENUM) {
            if (lt->decl->has_data)
                diag_error(e->span, "« %s » ne compare pas les enums qui transportent des données ; utilisez « match »",
                           op_text(op));
            return;
        }
        if (underlying(lt) == underlying(rt) && underlying(lt)->kind == TY_CLASS) return; // même objet ?
        if ((lt == &ty_null) != (rt == &ty_null)) {
            Expr *x = rt == &ty_null ? l : r;
            Type *declared = x->kind == EX_LOCAL ? x->local->type : x->type;
            widen(x);
            if (!is_nullable(declared))
                diag_error(x->span, "cette valeur de type « %s » n'est jamais null", type_name(declared));
            return;
        }
    }
    if (underlying(lt) == underlying(rt) && lt->kind != TY_CLASS && (is_nullable(lt) || is_nullable(rt))) {
        diag_error(is_nullable(lt) ? l->span : r->span,
                   "« %s » : cette valeur de type « %s » peut être null ; testez-la d'abord avec « != null »",
                   op_text(op), type_name(is_nullable(lt) ? lt : rt));
        return;
    }
    bool mixed = op == OP_ADD && (lt == &ty_string || rt == &ty_string)
              && is_printable(lt) && is_printable(rt);
    const char *hint = mixed ? " ; utilisez l'interpolation \"${...}\"" : *call_hint(l) ? call_hint(l) : call_hint(r);
    diag_error(e->span, "« %s » ne s'applique pas à « %s » et « %s »%s", op_text(op), type_name(lt), type_name(rt), hint);
}

static void check_condition(Expr **cond) {
    check_value(*cond);
    coerce_or_error(cond, &ty_bool, "condition");
}

static void check_if_value(Expr *e) {
    ExprList *values = &e->cond.values;
    check_condition(&e->cond.test);
    Flow before = flow_save();
    for (int i = 0; i < values->len; i++) {
        flow_assume(e->cond.test, i == 0);
        check_value(values->data[i]);
        flow_restore(before);
    }
    e->type = unify_values(values, e->span, "les deux valeurs d'un « if »");
}

static void check_expr(Expr *e) {
    switch (e->kind) {
    case EX_INT: e->type = &ty_int; break;
    case EX_FLOAT: e->type = &ty_double; break;
    case EX_BOOL: e->type = &ty_bool; break;
    case EX_CHAR: e->type = &ty_char; break;
    case EX_STRING: e->type = &ty_string; break;
    case EX_NULL: e->type = &ty_null; break;
    case EX_NAME: check_name(e); break;
    case EX_THIS:
        check_this(e);
        check_this_complete(e->span);
        break;
    case EX_INTERP:
        for (int i = 0; i < e->parts.len; i++) {
            Expr *p = e->parts.data[i];
            check_value(p);
            check_printable(p);
        }
        e->type = &ty_string;
        break;
    case EX_FIELD: check_field(e); break;
    case EX_CALL: check_call(e); break;
    case EX_OBJECT: check_object(e); break;
    case EX_ARRAY: check_array(e); break;
    case EX_MAP: check_map(e); break;
    case EX_LAMBDA: check_lambda(e); break;
    case EX_APPLY:
        check_value(e->apply.callee);
        check_apply(e);
        break;
    case EX_MATCH:
        check_match(e->match.match, &e->match.values);
        e->type = unify_values(&e->match.values, e->span, "les cas d'un « match »");
        break;
    case EX_IF: check_if_value(e); break;
    case EX_INDEX: check_index(e); break;
    case EX_BINARY: check_binary(e); break;
    case EX_UNARY: {
        check_value(e->bin.lhs);
        Type *t = e->bin.lhs->type;
        e->type = t;
        if (t == &ty_error) break;
        if (e->bin.op == OP_NEG ? !is_numeric(t) : t != &ty_bool) {
            diag_error(e->span, "« %s » ne s'applique pas à « %s »", op_text(e->bin.op), type_name(t));
            e->type = &ty_error;
        }
        break;
    }
    case EX_UNWRAP: {
        check_value(e->operand);
        widen(e->operand);
        Type *t = e->operand->type;
        e->type = t;
        if (t == &ty_error) break;
        if (is_nullable(t)) {
            e->type = t->elem;
        } else if (e->operand->kind == EX_LOCAL && is_nullable(e->operand->local->type)) {
            // Déjà prouvée non null par un test : le « ! » est inutile mais correct.
        } else {
            diag_error(e->span, "« ! » est inutile : « %s » n'est jamais null", type_name(t));
            e->type = &ty_error;
        }
        break;
    }
    case EX_CONVERT: {
        Expr *v = e->conv.value;
        check_value(v);
        e->type = resolve_type(&e->conv.target, false);
        if (e->type == &ty_error || v->type == &ty_error) break;
        Type *to = e->type, *from = v->type;
        bool ok = to == &ty_string ? is_printable(from) : to == &ty_char ? from == &ty_int || from == &ty_char
                : is_numeric(to) && (is_numeric(from) || (to == &ty_int && from == &ty_char));
        if (!ok) {
            const char *hint = from != &ty_string || !is_numeric(to) ? ""
                             : to == &ty_int ? " ; utilisez texte.toInt()" : " ; utilisez texte.toDouble()";
            diag_error(e->span, "conversion impossible de « %s » vers « %s »%s", type_name(from), type_name(to), hint);
        } else if (e->type == &ty_string) {
            make_string(v);
            *e = *v;
        }
        break;
    }
    case EX_LOCAL: case EX_LENGTH: case EX_CASE: break; // produits par sema, jamais par le parser
    }
}

// Comme check_expr, mais refuse les expressions qui ne produisent pas de valeur.
static void check_value(Expr *e) {
    check_expr(e);
    if (e->type == &ty_void) {
        diag_error(e->span, "cet appel ne renvoie aucune valeur");
        e->type = &ty_error;
    }
}

// --- Instructions ----------------------------------------------------------------------------------

static void check_weak(Span span, bool is_var, Type *t) {
    if (t == &ty_error) return;
    if (!is_var) diag_error(span, "une référence faible doit être « var » : elle devient null toute seule");
    if (!is_nullable(t) || t->elem->kind != TY_CLASS) diag_error(span, "une référence faible doit avoir un type de classe « T? »");
}

// Celle dont il faut parler si le type de e est inconnu : pour un « if » ou un « match », une de ses valeurs.
static const Expr *untyped_value(const Expr *e) {
    const ExprList *choices = branches(e);
    if (!choices || !choices->len) return e;
    for (int i = 0; i < choices->len; i++) {
        const Expr *v = untyped_value(choices->data[i]);
        if (v->type != &ty_null) return v;
    }
    return choices->data[0];
}

static void check_let(Stmt *s, int scope_start) {
    Type *type = s->let.has_type ? resolve_type(&s->let.type_ref, false) : NULL;
    bool nonnull = false;
    const char *outer_let = let_name;
    let_name = s->let.name;
    if (s->let.init) {
        check_value(s->let.init);
        nonnull = !may_be_null(s->let.init);
        const Expr *value = s->let.init->type == &ty_untyped ? untyped_value(s->let.init) : s->let.init;
        Type *it = value->type;
        if (type) {
            coerce_or_error(&s->let.init, type, arena_printf("variable « %s »", s->let.name));
        } else if (it == &ty_null) {
            diag_error(s->let.name_span, "impossible de deviner le type de « %s » à partir de null ; "
                       "précisez-le : %s: Type? = null", s->let.name, s->let.name);
            type = &ty_error;
        } else if (it == &ty_lambda) {
            diag_error(value->span, "%s", why_pending(value));
            type = &ty_error;
        } else if (it == &ty_untyped) {
            diag_error(s->let.name_span, "impossible de deviner le type des éléments de « %s » ; "
                       "précisez-le : %s: type[] = ..., ou type[clé] pour un dictionnaire", s->let.name, s->let.name);
            type = &ty_error;
        } else {
            type = s->let.is_weak && it->kind == TY_CLASS ? nullable_of(it) : it;
            coerce(&s->let.init, type);
        }
    } else {
        diag_error(s->let.name_span, "« %s » doit recevoir une valeur initiale", s->let.name);
        if (!type) type = &ty_error;
    }
    let_name = outer_let;
    if (s->let.is_weak) check_weak(s->let.name_span, s->let.is_var, type);
    Local *l = add_local(s->let.name, s->let.name_span, type, scope_start);
    l->is_var = s->let.is_var;
    l->is_weak = s->let.is_weak;
    l->nonnull = nonnull && is_nullable(type) && !l->is_weak;
    s->let.local = l;
}

// Vérifie que l'on a le droit d'écrire dans `target`.
static bool check_writable(Expr *target) {
    if (target->kind == EX_INDEX && target->index.base->type == &ty_string) {
        diag_error(target->span, "les chaînes ne sont pas modifiables ; construisez-en une nouvelle");
        return false;
    }
    if (target->kind == EX_INDEX) return true; // comme un objet, le tableau est partagé
    if (target->kind == EX_LOCAL) {
        Local *l = target->local;
        if (l->is_var) return true;
        if (l->is_param && method && method->owner && find_field(method->owner, l->name))
            diag_error(target->span, "« %s » désigne ici le paramètre ; pour modifier le champ, écrivez this.%s",
                       l->name, l->name);
        else
            diag_error(target->span, l->is_binding ? "« %s » vient d'un motif et n'est pas modifiable" : l->is_param
                       ? "le paramètre « %s » n'est pas modifiable ; copiez-le dans une « var »"
                       : "« %s » est déclarée avec « let » et n'est pas modifiable", l->name);
        diag_note(l->span, "déclarée ici");
        return false;
    }
    if (target->kind == EX_FIELD && target->field.field) {
        Field *f = target->field.field;
        if (!f->is_var) {
            diag_error(target->field.name_span, "le champ « %s » est déclaré avec « let » et n'est pas modifiable",
                       f->name);
            diag_note(f->span, "déclaré ici");
            return false;
        }
        if (f->owner->is_class) return true; // l'objet est partagé, sa variable peut être « let »
        return check_writable(target->field.base);
    }
    if (target->type == &ty_error || target->kind == EX_FIELD) return false; // déjà signalé
    if (target->kind == EX_LENGTH) diag_error(target->span, "la longueur n'est pas modifiable directement");
    else if (target->kind == EX_UNWRAP)
        diag_error(target->span, "« ! » donne ici une copie ; rangez-la dans une « var », modifiez-la, puis réaffectez-la");
    else if (target->kind == EX_CALL || target->kind == EX_APPLY)
        diag_error(target->span, "affectation dans une copie temporaire ; stockez d'abord le résultat dans une « var »");
    else diag_error(target->span, "on ne peut pas affecter une valeur à cette expression");
    return false;
}

// Dans un constructeur, un champ « let » sans valeur par défaut reçoit sa valeur
// une seule fois.
static bool check_let_field_init(const Expr *target) {
    const Field *f = target->field.field;
    if (f->init) diag_error(target->field.name_span, "le champ « %s » a déjà une valeur par défaut et est déclaré "
                            "avec « let »", f->name);
    else if (loop) diag_error(target->field.name_span, "le champ « %s », déclaré avec « let », ne peut pas être "
                              "affecté dans une boucle", f->name);
    else if (field_maybe_set[f->index])
        diag_error(target->field.name_span, "le champ « %s », déclaré avec « let », a peut-être déjà reçu une valeur",
                   f->name);
    else return true;
    return false;
}

static void check_assign(Stmt *s) {
    Expr *t = s->assign.target;
    if (s->assign.op == OP_NONE) init_target = t;
    check_value(t);
    init_target = NULL;
    // « = » accepte tout le type déclaré, même si un test a prouvé que la variable
    // n'est pas null ici. « += » modifie au contraire la valeur non null.
    if (s->assign.op == OP_NONE) widen(t);
    Op op = s->assign.op;
    // Champ de l'objet en construction : this.champ = valeur, ou champ = valeur.
    Field *own = in_constructor() && op == OP_NONE && t->kind == EX_FIELD && t->field.field
              && t->field.base->kind == EX_THIS ? t->field.field : NULL;
    stored_value = own ? s->assign.value : NULL;
    stored_field = own ? own->index : 0;
    check_value(s->assign.value);
    if (t->kind == EX_INDEX && t->type != &ty_error && t->index.base->type->kind == TY_MAP) {
        if (op != OP_NONE) {
            diag_error(s->span, "« %s= » : cette clé peut être absente ; écrivez d[clé] = d.get(clé, valeur) %s ...",
                       op_text(op), op_text(op));
            return;
        }
        t->type = t->index.base->type->elem; // lire donne T?, mais on range un T
    }
    bool writable = own && !own->is_var ? check_let_field_init(t) : check_writable(t);
    if (own) field_set[own->index] = field_maybe_set[own->index] = true;
    if (!writable || t->type == &ty_error) return;
    Type *vt = s->assign.value->type;
    bool nonnull = !may_be_null(s->assign.value);
    if (op != OP_NONE) {
        bool ok = is_numeric(t->type) ? op != OP_MOD || t->type == &ty_int
                                      : t->type == &ty_string && op == OP_ADD;
        if (!ok) {
            diag_error(s->span, "« %s= » ne s'applique pas à « %s »", op_text(op), type_name(t->type));
            return;
        }
        if ((op == OP_DIV || op == OP_MOD) && t->type == &ty_int) check_division(s->assign.value);
    }
    if (op == OP_ADD && t->type == &ty_string && vt == &ty_char) return; // texte += 'c'
    coerce_or_error(&s->assign.value, t->type, "affectation");
    if (t->kind == EX_LOCAL) {
        t->local->assign_count++;
        if (t->local->owner != lambda) t->local->written_by_lambda = true;
        if (op == OP_NONE)
            t->local->nonnull = is_nullable(t->type) && nonnull && !t->local->is_weak;
    }
}

static bool is_literal_true(const Expr *e) { return !e || (e->kind == EX_BOOL && e->bval); }

static bool check_loop(Stmt *s) {
    int start = scope.len, first_read = narrowed.len;
    if (s->loop.init) {
        if (s->loop.init->kind == ST_LET) check_let(s->loop.init, start);
        else check_stmt(s->loop.init);
    }
    flow_forget_assigned_in(s->loop.step);
    flow_forget_assigned_in_block(&s->loop.body);
    Flow entry = flow_save();
    if (s->loop.cond) {
        check_condition(&s->loop.cond);
        flow_assume(s->loop.cond, true);
    }
    Flow body = flow_save();
    Loop self = {.outer = loop};
    loop = &self;
    check_block(&s->loop.body);
    loop = self.outer;
    if (s->loop.step) {
        flow_restore(body);
        flow_forget_assigned_since(body);
        if (s->loop.step->kind == ST_LET)
            diag_error(s->loop.step->span, "le pas d'un « for » ne peut pas déclarer de variable");
        else check_stmt(s->loop.step);
    }
    flow_restore(entry);
    check_narrowed_in_loop(first_read, start);
    if (s->loop.cond && !self.has_break) flow_assume(s->loop.cond, false);
    scope.len = start;
    return is_literal_true(s->loop.cond) && !self.has_break;
}

static void check_foreach(Stmt *s) {
    int start = scope.len;
    check_value(s->each.array);
    Type *t = s->each.array->type;
    bool is_map = t->kind == TY_MAP;
    Type *elem = is_map ? t->key : t->kind == TY_ARRAY ? t->elem : t == &ty_string ? &ty_char : &ty_error;
    if (elem == &ty_error && t != &ty_error)
        diag_error(s->each.array->span, "« for ... in » parcourt un tableau, un dictionnaire ou une chaîne, "
                   "pas une valeur de type « %s »", type_name(t));
    else if (s->each.value_name && !is_map && t != &ty_error)
        diag_error(s->each.value_span, "seul un dictionnaire se parcourt avec deux variables, pas « %s »", type_name(t));
    flow_forget_assigned_in_block(&s->each.body);
    Flow entry = flow_save();
    int first_read = narrowed.len;
    s->each.local = add_local(s->each.name, s->each.name_span, elem, start);
    if (s->each.value_name)
        s->each.value_local = add_local(s->each.value_name, s->each.value_span, is_map ? t->elem : &ty_error, start);
    Loop self = {.outer = loop};
    loop = &self;
    check_block(&s->each.body);
    loop = self.outer;
    scope.len = start;
    flow_restore(entry);
    check_narrowed_in_loop(first_read, start);
}

// Vérifie un motif et note ce qu'il couvre. `covered` a une case par cas d'enum, ou
// deux pour false et true.
static void check_pattern(Pattern *pat, Type *type, bool *covered, bool *null_covered) {
    Type *t = underlying(type);
    if (type == &ty_error) return;
    bool again = false;
    if (pat->kind == PAT_NULL) {
        if (!is_nullable(type)) diag_error(pat->span, "une valeur de type « %s » n'est jamais null", type_name(type));
        again = *null_covered;
        *null_covered = true;
    } else if (pat->kind == PAT_CASE) {
        if (t->kind != TY_ENUM) {
            diag_error(pat->span, "un motif sur « %s » doit être une valeur constante, pas un nom", type_name(t));
            return;
        }
        EnumCase *c = !pat->enum_name || !strcmp(pat->enum_name, t->decl->name) ? find_case(t->decl, pat->name) : NULL;
        if (!c) {
            diag_error(pat->span, "l'enum « %s » n'a pas de cas « %s%s%s »", t->decl->name,
                       pat->enum_name ? pat->enum_name : "", pat->enum_name ? "." : "", pat->name);
            return;
        }
        pat->which = c;
        if (pat->has_bindings && !c->fields.len)
            diag_error(pat->span, "« %s » ne transporte pas de données", c->name);
        else if (pat->has_bindings && pat->bindings.len != c->fields.len)
            diag_error(pat->span, "« %s » transporte %d valeur%s, %d nom%s donné%s ; « _ » ignore une valeur",
                       case_text(c), c->fields.len, c->fields.len > 1 ? "s" : "", pat->bindings.len,
                       pat->bindings.len > 1 ? "s" : "", pat->bindings.len > 1 ? "s" : "");
        again = covered[c->index];
        covered[c->index] = true;
    } else {
        Expr *x = pat->literal;
        if (x->kind != EX_INT && x->kind != EX_CHAR && x->kind != EX_STRING && x->kind != EX_BOOL) {
            diag_error(pat->span, "un motif doit être un cas d'enum, une valeur constante, null ou « else »");
            return;
        }
        check_expr(x);
        if (x->type != t) {
            diag_error(pat->span, "ce motif est de type « %s », mais la valeur examinée est de type « %s »",
                       type_name(x->type), type_name(t));
            return;
        }
        if (x->kind == EX_BOOL) {
            again = covered[x->bval];
            covered[x->bval] = true;
        }
    }
    if (again) diag_error(pat->span, "ce cas est déjà traité plus haut");
}

static bool same_literal(const Pattern *a, const Pattern *b) {
    return a->kind == PAT_LITERAL && b->kind == PAT_LITERAL && same_constant(a->literal, b->literal);
}

static void check_repeated_literal(const Match *m, int arm, int index) {
    const Pattern *pat = &m->arms.data[arm].patterns.data[index];
    for (int i = 0; i <= arm; i++)
        for (int j = 0; j < (i == arm ? index : m->arms.data[i].patterns.len); j++)
            if (same_literal(&m->arms.data[i].patterns.data[j], pat)) {
                diag_error(pat->span, "ce cas est déjà traité plus haut");
                return;
            }
}

// Tous les cas doivent être traités : c'est ce qui permet au générateur de traduire le
// dernier cas par un simple « sinon ».
static void check_exhaustive(const Match *m, Type *type, const bool *covered, bool null_covered, bool has_else) {
    Type *t = underlying(type);
    const char *missing = NULL;
    bool open = false; // type aux valeurs trop nombreuses pour être énumérées
    if (is_nullable(type) && !null_covered) missing = "null";
    if (t->kind == TY_ENUM) {
        for (int i = 0; i < t->decl->cases.len; i++)
            if (!covered[i])
                missing = missing ? arena_printf("%s, %s", missing, t->decl->cases.data[i]->name)
                                  : t->decl->cases.data[i]->name;
    } else if (t == &ty_bool) {
        for (int i = 0; i < 2; i++)
            if (!covered[i])
                missing = missing ? arena_printf("%s, %s", missing, i ? "true" : "false") : i ? "true" : "false";
    } else {
        open = true;
    }
    if (has_else) {
        if (!missing && !open && m->arms.data[m->arms.len - 1].is_else)
            diag_warning(m->arms.data[m->arms.len - 1].span, "« else » est inutile : tous les cas sont déjà traités");
    } else if (open) {
        diag_error(m->span, "un « match » sur « %s » doit se terminer par « else »", type_name(type));
    } else if (missing) {
        diag_error(m->span, "ce « match » ne traite pas : %s", missing);
    }
}

// Renvoie true si l'exécution ne continue jamais après le match.
static bool check_match(Match *m, ExprList *values) {
    check_value(m->value);
    Type *type = m->value->type, *t = underlying(type);
    if (type != &ty_error && t->kind != TY_ENUM && t != &ty_int && t != &ty_char && t != &ty_string && t != &ty_bool) {
        diag_error(m->value->span, "« match » examine un enum, int, char, string ou bool, pas « %s »", type_name(type));
        type = t = &ty_error;
    }
    bool *covered = arena_alloc(t->kind == TY_ENUM ? (size_t)t->decl->cases.len + 1 : 2);
    bool null_covered = false, has_else = false, ends = true, reached = false;
    Local *subject = m->value->kind == EX_LOCAL && is_nullable(type) && !m->value->local->is_weak
                   ? m->value->local : NULL;
    Flow before = flow_save(), after = {0};
    for (int i = 0; i < m->arms.len; i++) {
        Arm *arm = &m->arms.data[i];
        int start = scope.len;
        bool had_null = null_covered;
        if (has_else) diag_error(arm->span, "« else » doit être le dernier cas du « match »");
        has_else |= arm->is_else;
        for (int j = 0; j < arm->patterns.len; j++) {
            Pattern *pat = &arm->patterns.data[j];
            check_pattern(pat, type, covered, &null_covered);
            check_repeated_literal(m, i, j);
            if (pat->has_bindings && arm->patterns.len > 1)
                diag_error(pat->span, "un cas qui nomme ses données doit être seul avant « => »");
            for (int k = 0; k < pat->bindings.len; k++) {
                Binding *b = &pat->bindings.data[k];
                if (!strcmp(b->name, "_")) continue;
                bool valid = pat->which && k < pat->which->fields.len;
                b->local = add_local(b->name, b->span, valid ? pat->which->fields.data[k]->type : &ty_error, start);
                b->local->is_binding = true;
            }
        }
        flow_restore(before);
        // Une variable T? n'est pas null dans un cas qui ne traite pas null.
        if (subject && (arm->is_else ? null_covered : null_covered == had_null)) subject->nonnull = true;
        if (values) {
            if (i < values->len) check_value(values->data[i]);
            ends = false;
        } else if (arm->body->kind == ST_LET) {
            diag_error(arm->body->span, "une variable déclarée ici ne servirait à rien ; entourez le cas d'accolades");
        } else if (!check_stmt(arm->body)) {
            ends = false;
            if (reached) flow_merge(after);
            after = flow_save();
            reached = true;
        }
        scope.len = start;
    }
    if (reached) flow_restore(after);
    else flow_restore(before);
    if (type != &ty_error) check_exhaustive(m, type, covered, null_covered, has_else);
    return ends && m->arms.len > 0;
}

static bool check_if(Stmt *s) {
    check_condition(&s->if_.cond);
    Flow before = flow_save();
    flow_assume(s->if_.cond, true);
    bool then_ends = check_block(&s->if_.then);
    Flow after_then = flow_save();
    flow_restore(before);
    flow_assume(s->if_.cond, false);
    bool else_ends = s->if_.otherwise && check_stmt(s->if_.otherwise);
    if (else_ends) flow_restore(after_then);
    else if (!then_ends) flow_merge(after_then);
    return then_ends && else_ends;
}

// Tous les champs doivent avoir une valeur quand le constructeur se termine.
static void check_constructor_exit(Span span) {
    const char *missing = missing_fields();
    if (missing) diag_error(span, "le constructeur peut se terminer sans donner de valeur à : %s", missing);
}

static void check_return(Stmt *s) {
    if (lambda) { // le type renvoyé est décidé à la fin, voir settle_returns
        if (!s->expr) lambda->may_fall = true;
        else {
            check_value(s->expr);
            vec_push(&lambda->returns, &s->expr);
        }
        return;
    }
    if (method->is_constructor) {
        if (s->expr) diag_error(s->expr->span, "un constructeur ne renvoie pas de valeur");
        check_constructor_exit(s->span);
        return;
    }
    if (!s->expr) {
        if (method->ret != &ty_void && method->ret != &ty_error)
            diag_error(s->span, "« %s » doit renvoyer une valeur de type « %s »", method->name,
                       type_name(method->ret));
        return;
    }
    check_value(s->expr);
    if (method->ret == &ty_void)
        diag_error(s->expr->span, "« %s » ne déclare aucun type de retour ; écrivez method(TYPE) %s(...)",
                   method->name, method->name);
    else
        coerce_or_error(&s->expr, method->ret, "valeur renvoyée");
}

// Renvoie true si l'exécution ne continue jamais après l'instruction.
static bool check_stmt(Stmt *s) {
    bool ends = false;
    switch (s->kind) {
    case ST_LET: break; // traité par check_block, qui connaît le début du bloc
    case ST_ASSIGN: check_assign(s); break;
    case ST_EXPR:
        check_expr(s->expr);
        if (s->expr->kind != EX_CALL && s->expr->kind != EX_APPLY && s->expr->type != &ty_error)
            diag_error(s->expr->span, "cette expression n'a aucun effet%s", call_hint(s->expr));
        break;
    case ST_BLOCK: ends = check_block(&s->block); break;
    case ST_IF: ends = check_if(s); break;
    case ST_MATCH: ends = check_match(s->match, NULL); break;
    case ST_WHILE: case ST_FOR: ends = check_loop(s); break;
    case ST_FOREACH: check_foreach(s); break;
    case ST_RETURN: check_return(s); ends = true; break;
    case ST_BREAK: case ST_CONTINUE:
        if (!loop)
            diag_error(s->span, "« %s » hors d'une boucle", s->kind == ST_BREAK ? "break" : "continue");
        else if (s->kind == ST_BREAK) loop->has_break = true;
        ends = true;
        break;
    }
    s->ends = ends;
    return ends;
}

// `names_from` : début de la portée où deux variables ne peuvent pas porter le même nom.
static bool check_stmts(Block *b, int names_from) {
    int start = scope.len;
    bool ends = false, warned = false;
    for (int i = 0; i < b->stmts.len; i++) {
        Stmt *s = b->stmts.data[i];
        if (ends && !warned) {
            diag_warning(s->span, "ce code ne sera jamais exécuté");
            warned = true;
        }
        if (s->kind == ST_LET) check_let(s, names_from);
        else ends |= check_stmt(s);
    }
    scope.len = start;
    return ends;
}

static bool check_block(Block *b) { return check_stmts(b, scope.len); }

// --- Déclarations -------------------------------------------------------------------------------------

static void declare_method(Method *m) {
    here = m->owner ? m->owner->module : m->module;
    m->ret = m->is_constructor ? &m->owner->type : resolve_type(&m->ret_ref, true);
    if (is_builtin_name(m->name))
        diag_error(m->span, "« %s » est une méthode intégrée et ne peut pas être redéfinie", m->name);
    for (int i = 0; i < m->params.len; i++) {
        Param *p = &m->params.data[i];
        Local *l = NEW(Local);
        l->name = p->name;
        l->span = p->span;
        l->type = resolve_type(&p->type_ref, false);
        l->is_param = true;
        p->local = l;
        for (int j = 0; j < i; j++)
            if (!strcmp(m->params.data[j].name, p->name))
                diag_error(p->span, "deux paramètres portent le nom « %s »", p->name);
    }
}

static void check_duplicate_methods(Method **list, int n) {
    for (int i = 0; i < n; i++)
        for (int j = 0; j < i; j++) {
            Method *a = list[j], *b = list[i];
            if (strcmp(a->name, b->name) || a->module != b->module || !same_params(a, b)) continue;
            diag_error(b->span, "« %s » est déjà définie avec ces paramètres%s", signature(b),
                       a->ret != b->ret ? " ; le type de retour ne suffit pas à distinguer deux surcharges" : "");
            diag_note(a->span, "première définition ici");
        }
}

static VEC(TypeDecl *) sorted;

// Trie les types pour que chaque struct suive celles qu'elle contient par valeur.
static void visit_type(TypeDecl *d) {
    if (d->visit == 2) return;
    d->visit = 1;
    for (int i = 0; i < d->cases.len; i++) // un enum peut contenir des struct par valeur
        for (int j = 0; j < d->cases.data[i]->fields.len; j++) {
            Type *t = d->cases.data[i]->fields.data[j]->type;
            if (underlying(t)->kind == TY_STRUCT) visit_type(underlying(t)->decl);
            if (type_has_refs(t)) d->has_refs = true;
        }
    for (int i = 0; i < d->fields.len; i++) {
        Field *f = d->fields.data[i];
        TypeDecl *inner = underlying(f->type)->decl;
        if (underlying(f->type)->kind == TY_STRUCT && !d->is_class) {
            if (inner->visit == 1) {
                diag_error(f->span, "la struct « %s » se contient elle-même : sa taille serait infinie",
                           inner->name);
                f->type = &ty_error;
                continue;
            }
            visit_type(inner);
        }
        if (type_has_refs(f->type)) d->has_refs = true;
    }
    d->visit = 2;
    vec_push(&sorted, d);
}

static void declare_types(void) {
    for (int i = 0; i < prog->types.len; i++) {
        TypeDecl *d = prog->types.data[i];
        here = d->module;
        for (int j = 0; j < i; j++)
            if (prog->types.data[j]->module == here && !strcmp(prog->types.data[j]->name, d->name)) {
                diag_error(d->span, "le type « %s » est déjà défini", d->name);
                diag_note(prog->types.data[j]->span, "première définition ici");
            }
        if (d->is_enum && !d->cases.len) diag_error(d->span, "un enum doit avoir au moins un cas");
        for (int j = 0; j < d->cases.len; j++) {
            EnumCase *c = d->cases.data[j];
            if (find_case(d, c->name) != c) diag_error(c->span, "« %s » a déjà un cas « %s »", d->name, c->name);
            for (int k = 0; k < c->fields.len; k++) {
                c->fields.data[k]->type = resolve_type(&c->fields.data[k]->type_ref, false);
                for (int l = 0; l < k; l++)
                    if (!strcmp(c->fields.data[l]->name, c->fields.data[k]->name))
                        diag_error(c->fields.data[k]->span, "« %s » a déjà une donnée « %s »", c->name,
                                   c->fields.data[k]->name);
            }
        }
        for (int j = 0; j < d->fields.len; j++) {
            Field *f = d->fields.data[j];
            f->type = resolve_type(&f->type_ref, false);
            if (f->is_weak) check_weak(f->span, f->is_var, f->type);
            for (int k = 0; k < j; k++)
                if (!strcmp(d->fields.data[k]->name, f->name))
                    diag_error(f->span, "« %s » a déjà un champ « %s »", d->name, f->name);
        }
    }
    // Les struct d'abord : les classes peuvent en contenir par valeur.
    for (int pass = 0; pass < 2; pass++)
        for (int i = 0; i < prog->types.len; i++)
            if (prog->types.data[i]->is_class == (pass == 1)) visit_type(prog->types.data[i]);
    prog->types.data = sorted.data;
    prog->types.len = sorted.len;
    prog->types.cap = sorted.cap;
}

static void check_method(Method *m) {
    here = m->owner ? m->owner->module : m->module;
    method = m;
    lambda = NULL;
    scope.len = 0;
    loop = NULL;
    for (int i = 0; i < m->params.len; i++) vec_push(&scope, m->params.data[i].local);
    if (m->is_constructor) {
        int n = m->owner->fields.len;
        field_set = arena_alloc((size_t)n + 1);
        field_maybe_set = arena_alloc((size_t)n + 1);
        for (int i = 0; i < n; i++) {
            // Un champ « var » de type T? vaut null au départ ; un « let » doit être explicite.
            Field *f = m->owner->fields.data[i];
            field_set[i] = f->init || (f->is_var && is_nullable(f->type));
        }
    }
    bool ends = check_stmts(&m->body, 0); // les paramètres comptent aussi
    if (m->is_constructor) {
        if (!ends) check_constructor_exit(m->body.close);
    } else if (!ends && m->ret != &ty_void && m->ret != &ty_error)
        diag_error(m->body.close, "« %s » peut se terminer sans renvoyer de valeur de type « %s »", m->name,
                   type_name(m->ret));
    check_narrowed_captures();
    method = NULL;
}

// Chaque fichier peut avoir son « main » : seul compte celui du fichier donné à gallop.
static void check_main(void) {
    Method *before = NULL;
    for (int i = 0; i < prog->methods.len; i++) {
        Method *m = prog->methods.data[i];
        if (strcmp(m->name, "main")) continue;
        Type *args = m->params.len ? m->params.data[0].local->type : NULL;
        if (m->params.len > 1 || (args && args != &ty_error && args != array_of(&ty_string)))
            diag_error(m->span, "« main » ne prend aucun paramètre, ou un seul : main(args: string[])");
        if (before && before->module == m->module && !same_params(before, m)) {
            diag_error(m->span, "un fichier n'a qu'un seul « main »");
            diag_note(before->span, "première définition ici");
        }
        if (m->ret != &ty_void && m->ret != &ty_int && m->ret != &ty_error)
            diag_error(m->span, "« main » renvoie « void », ou « int » pour un code de sortie");
        if (m->module == prog->modules.data[0]) prog->main = m;
        before = m;
    }
}

static void declare(Program *program) {
    prog = program;
    list_visible();
    declare_types();
    for (int i = 0; i < prog->methods.len; i++) {
        Method *m = prog->methods.data[i];
        declare_method(m);
        if (own_type(m->name)) diag_error(m->span, "« %s » est déjà le nom d'un type", m->name);
    }
    check_duplicate_methods(prog->methods.data, prog->methods.len);
    for (int i = 0; i < prog->types.len; i++) {
        TypeDecl *d = prog->types.data[i];
        for (int j = 0; j < d->methods.len; j++) {
            declare_method(d->methods.data[j]);
            if (own_type(d->methods.data[j]->name))
                diag_error(d->methods.data[j]->span, "« %s » est déjà le nom d'un type", d->methods.data[j]->name);
            if (find_field(d, d->methods.data[j]->name))
                diag_error(d->methods.data[j]->span, "« %s » a déjà un champ « %s »", d->name,
                           d->methods.data[j]->name);
        }
        check_duplicate_methods(d->methods.data, d->methods.len);
        for (int j = 0; j < d->constructors.len; j++) declare_method(d->constructors.data[j]);
        check_duplicate_methods(d->constructors.data, d->constructors.len);
    }
    check_main();
}

void analyze(Program *program) {
    declare(program);
    for (int i = 0; i < prog->types.len; i++) {
        TypeDecl *d = prog->types.data[i];
        here = d->module;
        for (int j = 0; j < d->fields.len; j++) {
            Field *f = d->fields.data[j];
            if (!f->init) continue;
            scope.len = 0; // une valeur par défaut ne voit ni « this » ni variable
            check_value(f->init);
            coerce_or_error(&f->init, f->type, arena_printf("champ « %s »", f->name));
            check_narrowed_captures();
        }
        for (int j = 0; j < d->constructors.len; j++) check_method(d->constructors.data[j]);
        for (int j = 0; j < d->methods.len; j++) check_method(d->methods.data[j]);
    }
    for (int i = 0; i < prog->methods.len; i++) check_method(prog->methods.data[i]);
}
