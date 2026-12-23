// Runtime Gallop : comptage de références, chaînes, affichage, erreurs d'exécution.
//
// Ce fichier est intégré au compilateur, puis recopié en tête de chaque programme
// généré. Tout est « static » pour que le compilateur C puisse tout optimiser.
// Compiler avec -fwrapv : le débordement des int reboucle (complément à deux).

#include <errno.h>
#include <math.h>
#include <signal.h>
#include <spawn.h>
#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <sys/types.h>
#include <sys/wait.h>
#include <unistd.h>

// --- Erreurs d'exécution -------------------------------------------------------

__attribute__((noreturn, cold, noinline))
static void gp_panic(const char *where, const char *message) {
    fflush(stdout);
    fprintf(stderr, "erreur d'exécution%s%s : %s\n", where ? " à " : "", where ? where : "", message);
    exit(101);
}

// --- Objets et comptage de références --------------------------------------------
// Chaque objet du tas commence par un gp_obj.
//   rc   : références fortes. Le bit de poids fort marque un objet immortel
//          (littéral de chaîne) ; un compteur qui déborde devient donc immortel
//          au lieu de provoquer une libération prématurée.
//   weak : références faibles, plus une tant qu'il reste des références fortes.
//          La mémoire est rendue quand weak atteint 0.

#define GP_IMMORTAL 0x80000000u

typedef struct gp_type {
    const char *name;
    void (*drop)(void *); // relâche les champs ; NULL s'il n'y a rien à relâcher
    int64_t live;         // objets vivants, tenu à jour avec GP_LEAK_CHECK
} gp_type;

typedef struct gp_obj {
    uint32_t rc, weak;
    gp_type *type;
} gp_obj;

static void *gp_alloc(size_t size, gp_type *type) {
    gp_obj *o = malloc(size);
    if (!o) gp_panic(NULL, "mémoire insuffisante");
    o->rc = 1;
    o->weak = 1;
    o->type = type;
#ifdef GP_LEAK_CHECK
    type->live++;
#endif
    return o;
}

static inline void gp_retain(void *p) {
    gp_obj *o = p;
    if (o && !(o->rc & GP_IMMORTAL)) o->rc++;
}

static inline void gp_weak_retain(void *p) {
    gp_obj *o = p;
    if (o && o->weak != UINT32_MAX) o->weak++;
}

static inline void gp_weak_release(void *p) {
    gp_obj *o = p;
    if (o && o->weak != UINT32_MAX && --o->weak == 0) free(o);
}

// Lit une référence faible : une référence forte, ou NULL si l'objet est mort.
static inline void *gp_weak_load(void *p) {
    gp_obj *o = p;
    if (!o || o->rc == 0) return NULL;
    gp_retain(o);
    return o;
}

// Libérer la tête d'une longue liste chaînée libère toute la liste. Pour ne pas
// épuiser la pile, au-delà d'une certaine profondeur les objets sont mis en attente.
enum { GP_MAX_DROP_DEPTH = 256 };
static int gp_drop_depth;
static gp_obj **gp_pending;
static size_t gp_pending_len, gp_pending_cap;

static void gp_drop_now(gp_obj *o) {
    gp_drop_depth++;
    o->type->drop(o);
    gp_drop_depth--;
    gp_weak_release(o);
}

__attribute__((noinline)) static void gp_destroy(gp_obj *o) {
#ifdef GP_LEAK_CHECK
    o->type->live--;
#endif
    if (!o->type->drop) {
        gp_weak_release(o);
        return;
    }
    if (gp_drop_depth >= GP_MAX_DROP_DEPTH) {
        if (gp_pending_len == gp_pending_cap) {
            gp_pending_cap = gp_pending_cap ? gp_pending_cap * 2 : 64;
            gp_pending = realloc(gp_pending, gp_pending_cap * sizeof *gp_pending);
            if (!gp_pending) gp_panic(NULL, "mémoire insuffisante");
        }
        gp_pending[gp_pending_len++] = o;
        return;
    }
    gp_drop_now(o);
    if (gp_drop_depth == 0 && gp_pending_len) {
        while (gp_pending_len) gp_drop_now(gp_pending[--gp_pending_len]);
        free(gp_pending);
        gp_pending = NULL;
        gp_pending_cap = 0;
    }
}

static inline void gp_release(void *p) {
    gp_obj *o = p;
    if (o && !(o->rc & GP_IMMORTAL) && --o->rc == 0) gp_destroy(o);
}

// --- Fonctions ---------------------------------------------------------------------------
// Une fonction rangée dans une valeur : son code, suivi des variables qu'elle garde. Le
// code reçoit d'abord la fonction elle-même, où il retrouve ces variables ; le programme
// généré le convertit vers son vrai type avant chaque appel.

typedef struct {
    gp_obj head;
    void (*code)(void);
} gp_func;

// --- Valeurs facultatives ------------------------------------------------------------
// T? pour un type sans adresse. Pour les objets, chaînes et tableaux, null est NULL.
// Une valeur absente est entièrement à zéro : la relâcher est donc sans effet.

typedef struct { bool has; bool value; } gp_opt_bool;
typedef struct { bool has; uint32_t value; } gp_opt_char;
typedef struct { bool has; int64_t value; } gp_opt_int;
typedef struct { bool has; float value; } gp_opt_float;
typedef struct { bool has; double value; } gp_opt_double;

// --- UTF-8 ------------------------------------------------------------------------------

static int gp_utf8_encode(uint32_t c, char *out) {
    if (c < 0x80) { out[0] = (char)c; return 1; }
    if (c < 0x800) { out[0] = (char)(0xC0 | c >> 6); out[1] = (char)(0x80 | (c & 63)); return 2; }
    if (c < 0x10000) {
        out[0] = (char)(0xE0 | c >> 12); out[1] = (char)(0x80 | (c >> 6 & 63));
        out[2] = (char)(0x80 | (c & 63));
        return 3;
    }
    out[0] = (char)(0xF0 | c >> 18); out[1] = (char)(0x80 | (c >> 12 & 63));
    out[2] = (char)(0x80 | (c >> 6 & 63)); out[3] = (char)(0x80 | (c & 63));
    return 4;
}

// Lit un caractère d'un texte valide et avance *off.
static inline uint32_t gp_utf8_next(const char *data, int64_t *off) {
    const unsigned char *u = (const unsigned char *)data + *off;
    if (u[0] < 0x80) { *off += 1; return u[0]; }
    if (u[0] < 0xE0) { *off += 2; return (u[0] & 0x1Fu) << 6 | (u[1] & 0x3Fu); }
    if (u[0] < 0xF0) {
        *off += 3;
        return (u[0] & 0x0Fu) << 12 | (u[1] & 0x3Fu) << 6 | (u[2] & 0x3Fu);
    }
    *off += 4;
    return (u[0] & 0x07u) << 18 | (u[1] & 0x3Fu) << 12 | (u[2] & 0x3Fu) << 6 | (u[3] & 0x3Fu);
}

static inline bool gp_utf8_inside(char c) { return ((unsigned char)c & 0xC0) == 0x80; }

// Longueur du caractère au début de data, 0 s'il n'est pas valide.
static int gp_utf8_check(const char *data, int64_t avail) {
    const unsigned char *u = (const unsigned char *)data;
    int n = u[0] < 0x80 ? 1 : u[0] >= 0xC2 && u[0] < 0xE0 ? 2 : (u[0] & 0xF0) == 0xE0 ? 3
          : u[0] >= 0xF0 && u[0] < 0xF5 ? 4 : 0;
    if (n == 0 || n > avail) return 0;
    for (int i = 1; i < n; i++) if ((u[i] & 0xC0) != 0x80) return 0;
    if (n == 3 && ((u[0] == 0xE0 && u[1] < 0xA0) || (u[0] == 0xED && u[1] >= 0xA0))) return 0;
    if (n == 4 && ((u[0] == 0xF0 && u[1] < 0x90) || (u[0] == 0xF4 && u[1] >= 0x90))) return 0;
    return n;
}

static inline uint32_t gp_to_char(int64_t v, const char *where) {
    if (v < 0 || v > 0x10FFFF || (v >= 0xD800 && v < 0xE000)) gp_panic(where, "ce code n'est pas un caractère Unicode");
    return (uint32_t)v;
}

// --- Chaînes ------------------------------------------------------------------------
// Immuables et toujours valides en UTF-8 : tout texte venu de l'extérieur est vérifié.
// Longueurs et indices sont en caractères pour le programme, en octets ici.

typedef struct gp_string {
    gp_obj head;
    int64_t len;   // en octets
    int64_t chars; // en caractères ; -1 tant qu'ils n'ont pas été comptés
    // Dernière position lue. Parcourir un texte accentué par indices croissants ne
    // recommence ainsi pas du début à chaque lecture.
    uint32_t cur_char, cur_byte;
    char data[];
} gp_string;

static gp_type gp_type_string = {"string", NULL, 0};

static gp_string *gp_string_new(int64_t len) {
    gp_string *s = gp_alloc(sizeof(gp_string) + (size_t)len, &gp_type_string);
    s->len = len;
    s->chars = -1;
    s->cur_char = s->cur_byte = 0;
    return s;
}

static inline int64_t gp_string_length(gp_string *s) {
    if (s->chars < 0) {
        int64_t n = 0;
        for (int64_t i = 0; i < s->len; i++) n += !gp_utf8_inside(s->data[i]);
        s->chars = n;
    }
    return s->chars;
}

// Position en octets du caractère i, avec 0 <= i <= longueur.
static int64_t gp_string_offset(gp_string *s, int64_t i) {
    if (gp_string_length(s) == s->len) return i; // rien que de l'ASCII
    if (i == s->chars) return s->len;
    int64_t c = s->cur_char, b = s->cur_byte;
    if (i < c / 2) c = b = 0;
    for (; c < i; c++) do b++; while (gp_utf8_inside(s->data[b]));
    for (; c > i; c--) do b--; while (gp_utf8_inside(s->data[b]));
    if (b <= UINT32_MAX) {
        s->cur_char = (uint32_t)c;
        s->cur_byte = (uint32_t)b;
    }
    return b;
}

__attribute__((noreturn, cold, noinline))
static void gp_panic_index(int64_t i, int64_t len, const char *where) {
    char message[96];
    snprintf(message, sizeof message, "indice %lld hors limites (longueur %lld)", (long long)i, (long long)len);
    gp_panic(where, message);
}

static inline uint32_t gp_string_at(gp_string *s, int64_t i, const char *where) {
    if (__builtin_expect((uint64_t)i >= (uint64_t)gp_string_length(s), 0)) gp_panic_index(i, s->chars, where);
    if (s->chars == s->len) return (unsigned char)s->data[i];
    int64_t off = gp_string_offset(s, i);
    return gp_utf8_next(s->data, &off);
}

static gp_string *gp_string_slice(const gp_string *s, int64_t from, int64_t to) { // en octets
    gp_string *r = gp_string_new(to - from);
    memcpy(r->data, s->data + from, (size_t)(to - from));
    return r;
}

static gp_string *gp_string_substring(gp_string *s, int64_t start, int64_t end, const char *where) {
    if (start < 0 || end < start || end > gp_string_length(s)) {
        char message[128];
        snprintf(message, sizeof message, "substring(%lld, %lld) hors limites (longueur %lld)", (long long)start,
                 (long long)end, (long long)s->chars);
        gp_panic(where, message);
    }
    int64_t from = gp_string_offset(s, start);
    return gp_string_slice(s, from, gp_string_offset(s, end));
}

// Position en octets de x dans s à partir de `from`, ou -1.
static int64_t gp_string_find(const gp_string *s, const gp_string *x, int64_t from) {
    if (x->len == 0) return from;
    while (from <= s->len - x->len) {
        const char *p = memchr(s->data + from, x->data[0], (size_t)(s->len - x->len - from + 1));
        if (!p) return -1;
        from = p - s->data;
        if (!memcmp(p, x->data, (size_t)x->len)) return from;
        from++;
    }
    return -1;
}

static gp_opt_int gp_string_index_of(const gp_string *s, const gp_string *x) {
    int64_t off = gp_string_find(s, x, 0), n = 0;
    if (off < 0) return (gp_opt_int){0};
    for (int64_t i = 0; i < off; i++) n += !gp_utf8_inside(s->data[i]);
    return (gp_opt_int){true, n};
}

static bool gp_string_contains(const gp_string *s, const gp_string *x) { return gp_string_find(s, x, 0) >= 0; }

static bool gp_string_starts_with(const gp_string *s, const gp_string *x) {
    return x->len <= s->len && !memcmp(s->data, x->data, (size_t)x->len);
}

static bool gp_string_ends_with(const gp_string *s, const gp_string *x) {
    return x->len <= s->len && !memcmp(s->data + s->len - x->len, x->data, (size_t)x->len);
}

static inline bool gp_is_space(char c) { return c == ' ' || c == '\t' || c == '\n' || c == '\r'; }

static gp_string *gp_string_trim(gp_string *s) {
    int64_t from = 0, to = s->len;
    while (from < to && gp_is_space(s->data[from])) from++;
    while (to > from && gp_is_space(s->data[to - 1])) to--;
    if (to - from < s->len) return gp_string_slice(s, from, to);
    gp_retain(s);
    return s;
}

// Tout le texte doit former un entier : ni espace, ni autre caractère, ni débordement.
static gp_opt_int gp_string_to_int(const gp_string *s) {
    int64_t i = s->len > 0 && (s->data[0] == '-' || s->data[0] == '+');
    bool negative = i && s->data[0] == '-';
    uint64_t v = 0, max = (uint64_t)INT64_MAX + negative;
    if (i == s->len) return (gp_opt_int){0};
    for (; i < s->len; i++) {
        unsigned d = (unsigned char)s->data[i] - '0';
        if (d > 9 || v > (max - d) / 10) return (gp_opt_int){0};
        v = v * 10 + d;
    }
    return (gp_opt_int){true, (int64_t)(negative ? 0 - v : v)};
}

static gp_opt_double gp_string_to_double(const gp_string *s) {
    int64_t i = s->len > 0 && (s->data[0] == '-' || s->data[0] == '+'), digits = 0;
    #define GP_DIGIT (i < s->len && s->data[i] >= '0' && s->data[i] <= '9')
    for (; GP_DIGIT; i++) digits++;
    if (i < s->len && s->data[i] == '.') for (i++; GP_DIGIT; i++) digits++;
    if (!digits) return (gp_opt_double){0};
    if (i < s->len && (s->data[i] == 'e' || s->data[i] == 'E')) {
        i++;
        if (i < s->len && (s->data[i] == '-' || s->data[i] == '+')) i++;
        if (!GP_DIGIT) return (gp_opt_double){0};
        while (GP_DIGIT) i++;
    }
    #undef GP_DIGIT
    if (i != s->len) return (gp_opt_double){0};
    char small[64], *text = s->len < (int64_t)sizeof small ? small : malloc((size_t)s->len + 1);
    if (!text) gp_panic(NULL, "mémoire insuffisante");
    memcpy(text, s->data, (size_t)s->len);
    text[s->len] = '\0';
    double v = strtod(text, NULL);
    if (text != small) free(text);
    return isinf(v) ? (gp_opt_double){0} : (gp_opt_double){true, v};
}

static bool gp_string_eq(const gp_string *a, const gp_string *b) {
    return a == b || (a->len == b->len && memcmp(a->data, b->data, (size_t)a->len) == 0);
}

// Ajoute du texte à la chaîne rangée dans *place. Si personne d'autre ne la partage,
// elle est agrandie sur place, ce qui évite de tout recopier à chaque ajout ; `text`
// ne doit alors pas pointer dans la chaîne elle-même.
static void gp_string_append_text(gp_string **place, const char *text, int64_t len, int64_t chars, bool in_place) {
    gp_string *s = *place;
    int64_t old = s->len, total = s->chars >= 0 && chars >= 0 ? s->chars + chars : -1;
    if (in_place && s->head.rc == 1) {
        s = realloc(s, sizeof(gp_string) + (size_t)(old + len));
        if (!s) gp_panic(NULL, "mémoire insuffisante");
        memcpy(s->data + old, text, (size_t)len);
        s->len = old + len;
        s->chars = total;
        *place = s;
        return;
    }
    gp_string *n = gp_string_new(old + len);
    memcpy(n->data, s->data, (size_t)old);
    memcpy(n->data + old, text, (size_t)len);
    n->chars = total;
    *place = n;
    gp_release(s);
}

static void gp_string_append(gp_string **place, const gp_string *v) {
    gp_string_append_text(place, v->data, v->len, v->chars, *place != v);
}

static void gp_string_append_char(gp_string **place, uint32_t c) {
    char text[4];
    gp_string_append_text(place, text, gp_utf8_encode(c, text), 1, true);
}

// Écrit v avec le moins de chiffres possible sans perdre d'information, et
// toujours avec une décimale : 10.0, 0.1, 1.5e+20. `digits` vaut 9 (float) ou 17.
static int gp_format_real(char *out, size_t size, double v, int digits) {
    if (isnan(v)) return snprintf(out, size, "nan");
    if (isinf(v)) return snprintf(out, size, v < 0 ? "-inf" : "inf");
    int p = 0;
    do {
        snprintf(out, size, "%.*e", p, v);
        double back = digits == 9 ? (double)strtof(out, NULL) : strtod(out, NULL);
        if (back == v) break;
    } while (++p < digits - 1);
    if (p == digits - 1) snprintf(out, size, "%.*e", p, v);
    int exp = atoi(strchr(out, 'e') + 1);
    if (exp < -5 || exp >= 16) return (int)strlen(out);
    int decimals = p - exp > 1 ? p - exp : 1;
    return snprintf(out, size, "%.*f", decimals, v);
}

// Morceau d'une interpolation "a${x}b" : du texte, ou un nombre déjà mis en forme.
typedef struct gp_part {
    const char *text; // NULL : le texte est dans buf
    int64_t len;
    char buf[40];
} gp_part;

static inline gp_part gp_part_text(const char *s, int64_t len) { return (gp_part){.text = s, .len = len}; }
static inline gp_part gp_part_string(const gp_string *s) { return (gp_part){.text = s->data, .len = s->len}; }
static inline gp_part gp_part_bool(bool b) {
    return b ? (gp_part){.text = "true", .len = 4} : (gp_part){.text = "false", .len = 5};
}
static gp_part gp_part_char(uint32_t c) {
    gp_part p = {0};
    p.len = gp_utf8_encode(c, p.buf);
    return p;
}
static gp_part gp_part_int(int64_t v) {
    gp_part p = {0};
    p.len = snprintf(p.buf, sizeof p.buf, "%lld", (long long)v);
    return p;
}
static gp_part gp_part_float(float v) {
    gp_part p = {0};
    p.len = gp_format_real(p.buf, sizeof p.buf, v, 9);
    return p;
}
static gp_part gp_part_double(double v) {
    gp_part p = {0};
    p.len = gp_format_real(p.buf, sizeof p.buf, v, 17);
    return p;
}

static gp_string *gp_interp(int n, const gp_part *parts) {
    int64_t len = 0;
    for (int i = 0; i < n; i++) len += parts[i].len;
    gp_string *s = gp_string_new(len);
    char *out = s->data;
    for (int i = 0; i < n; i++) {
        memcpy(out, parts[i].text ? parts[i].text : parts[i].buf, (size_t)parts[i].len);
        out += parts[i].len;
    }
    return s;
}

// --- Tableaux ---------------------------------------------------------------------------
// Un même gp_array sert pour tous les types d'éléments. Le code généré connaît le
// vrai type : il accède aux éléments par ((T *)a->data)[i], sans indirection.

typedef struct gp_array {
    gp_obj head;
    int64_t len, cap;
    void *data;
} gp_array;

static gp_array *gp_array_new(gp_type *type, int64_t len, size_t elem) {
    gp_array *a = gp_alloc(sizeof *a, type);
    a->len = a->cap = len;
    a->data = len ? malloc((size_t)len * elem) : NULL;
    if (len && !a->data) gp_panic(NULL, "mémoire insuffisante");
    return a;
}

// Double la capacité : ajouter n éléments un par un coûte O(n) au total.
__attribute__((noinline)) static void gp_array_grow(gp_array *a, size_t elem) {
    int64_t cap = a->cap ? a->cap * 2 : 4;
    size_t size;
    void *data = __builtin_mul_overflow((size_t)cap, elem, &size) ? NULL : realloc(a->data, size);
    if (!data) gp_panic(NULL, "mémoire insuffisante");
    a->data = data;
    a->cap = cap;
}

// Copie les éléments tels quels ; l'appelant retient leurs références.
static gp_array *gp_array_clone(const gp_array *a, size_t elem) {
    gp_array *c = gp_array_new(a->head.type, a->len, elem);
    if (a->len) memcpy(c->data, a->data, (size_t)a->len * elem);
    return c;
}

static inline void gp_check_index(int64_t i, const gp_array *a, const char *where) {
    if (__builtin_expect((uint64_t)i >= (uint64_t)a->len, 0)) gp_panic_index(i, a->len, where);
}

static inline void gp_check_pop(const gp_array *a, const char *where) {
    if (__builtin_expect(a->len == 0, 0)) gp_panic(where, "« pop » sur un tableau vide");
}

static void gp_panic_range(const char *what, int64_t from, int64_t to, int64_t len, const char *where) {
    char message[128];
    snprintf(message, sizeof message, "%s(%lld, %lld) hors limites (longueur %lld)", what, (long long)from,
             (long long)to, (long long)len);
    gp_panic(where, message);
}

// Copie une partie du tableau ; l'appelant retient les références.
static gp_array *gp_array_slice(const gp_array *a, int64_t from, int64_t to, size_t elem, const char *where) {
    if (from < 0 || to < from || to > a->len) gp_panic_range("slice", from, to, a->len, where);
    gp_array *s = gp_array_new(a->head.type, to - from, elem);
    if (to > from) memcpy(s->data, (char *)a->data + (size_t)from * elem, (size_t)(to - from) * elem);
    return s;
}

// Ouvre une place à la position i, que l'appelant remplit.
static void gp_array_open(gp_array *a, int64_t i, size_t elem, const char *where) {
    if (i < 0 || i > a->len) gp_panic_index(i, a->len, where);
    if (a->len == a->cap) gp_array_grow(a, elem);
    char *at = (char *)a->data + (size_t)i * elem;
    memmove(at + elem, at, (size_t)(a->len - i) * elem);
    a->len++;
}

// Referme la place i, dont l'appelant a pris la valeur.
static void gp_array_close(gp_array *a, int64_t i, size_t elem) {
    char *at = (char *)a->data + (size_t)i * elem;
    memmove(at, at + elem, (size_t)(a->len - i - 1) * elem);
    a->len--;
}

static void gp_array_reverse(gp_array *a, size_t elem) {
    if (a->len < 2) return;
    char tmp[elem], *l = a->data, *r = l + (size_t)(a->len - 1) * elem;
    for (; l < r; l += elem, r -= elem) {
        memcpy(tmp, l, elem);
        memcpy(l, r, elem);
        memcpy(r, tmp, elem);
    }
}

static gp_string *gp_array_join(const gp_array *a, const gp_string *sep) {
    gp_string *const *parts = a->data;
    int64_t len = a->len ? (a->len - 1) * sep->len : 0;
    for (int64_t i = 0; i < a->len; i++) len += parts[i]->len;
    gp_string *s = gp_string_new(len);
    char *out = s->data;
    for (int64_t i = 0; i < a->len; i++) {
        if (i) {
            memcpy(out, sep->data, (size_t)sep->len);
            out += sep->len;
        }
        memcpy(out, parts[i]->data, (size_t)parts[i]->len);
        out += parts[i]->len;
    }
    return s;
}

// --- Tri -----
// On trie des paires (critère, position d'origine), puis on range les éléments : le
// critère n'est calculé qu'une fois par élément. Tri fusion, donc stable : à critère
// égal, l'ordre d'origine est conservé.

typedef struct {
    union { int64_t i; double d; gp_string *s; } key;
    int64_t at;
} gp_rank;

static gp_rank *gp_ranks_new(int64_t n) {
    gp_rank *r = malloc((size_t)(n ? n : 1) * sizeof *r);
    if (!r) gp_panic(NULL, "mémoire insuffisante");
    return r;
}

static inline bool gp_less_int(gp_rank a, gp_rank b) { return a.key.i < b.key.i; }

// nan est rangé en dernier : sans cela, l'ordre ne serait pas cohérent.
static inline bool gp_less_real(gp_rank a, gp_rank b) {
    return a.key.d < b.key.d || (b.key.d != b.key.d && a.key.d == a.key.d);
}

// L'ordre des octets en UTF-8 est aussi celui des codes Unicode.
static inline bool gp_less_text(gp_rank a, gp_rank b) {
    const gp_string *x = a.key.s, *y = b.key.s;
    int c = memcmp(x->data, y->data, (size_t)(x->len < y->len ? x->len : y->len));
    return c ? c < 0 : x->len < y->len;
}

#define GP_DEFINE_SORT(name, less)                                                  \
static void name(gp_rank *a, int64_t n) {                                           \
    enum { RUN = 12 };                                                              \
    for (int64_t lo = 0; lo < n; lo += RUN) {                                       \
        int64_t hi = lo + RUN < n ? lo + RUN : n;                                   \
        for (int64_t i = lo + 1; i < hi; i++) {                                     \
            gp_rank x = a[i];                                                       \
            int64_t j = i;                                                          \
            for (; j > lo && less(x, a[j - 1]); j--) a[j] = a[j - 1];               \
            a[j] = x;                                                               \
        }                                                                           \
    }                                                                               \
    if (n <= RUN) return;                                                           \
    gp_rank *buffer = gp_ranks_new(n), *from = a, *to = buffer;                     \
    for (int64_t w = RUN; w < n; w *= 2) {                                          \
        for (int64_t lo = 0; lo < n; lo += 2 * w) {                                 \
            int64_t mid = lo + w < n ? lo + w : n, hi = mid + w < n ? mid + w : n;  \
            int64_t i = lo, j = mid, k = lo;                                        \
            if (mid < hi && less(from[mid], from[mid - 1]))                         \
                while (i < mid && j < hi) to[k++] = less(from[j], from[i]) ? from[j++] : from[i++]; \
            memcpy(to + k, from + i, (size_t)(mid - i) * sizeof *a);                \
            memcpy(to + k + (mid - i), from + j, (size_t)(hi - j) * sizeof *a);     \
        }                                                                           \
        gp_rank *swap = from;                                                       \
        from = to;                                                                  \
        to = swap;                                                                  \
    }                                                                               \
    if (from != a) memcpy(a, from, (size_t)n * sizeof *a);                          \
    free(buffer);                                                                   \
}
GP_DEFINE_SORT(gp_sort_int, gp_less_int)
GP_DEFINE_SORT(gp_sort_real, gp_less_real)
GP_DEFINE_SORT(gp_sort_text, gp_less_text)

// Range les n éléments selon les paires triées.
static void gp_array_arrange(gp_array *a, const gp_rank *r, int64_t n, size_t elem, const char *where) {
    if (a->len != n) gp_panic(where, "le critère de tri a modifié le tableau");
    if (n < 2) return;
    char *sorted = malloc((size_t)a->cap * elem);
    if (!sorted) gp_panic(NULL, "mémoire insuffisante");
    for (int64_t i = 0; i < n; i++) memcpy(sorted + (size_t)i * elem, (char *)a->data + (size_t)r[i].at * elem, elem);
    free(a->data);
    a->data = sorted;
}

// --- Dictionnaires -------------------------------------------------------------------
// Les entrées sont rangées dans l'ordre d'ajout, dans trois tableaux parallèles.
// `index` est une table de hachage (sondage linéaire) qui donne le numéro d'une entrée.
// Supprimer une entrée la marque seulement ; la place est récupérée au prochain
// agrandissement, sauf si un « for » parcourt le dictionnaire : les entrées
// changeraient de numéro sous ses pieds.
// Comme pour gp_array, le code généré connaît le type des valeurs.

typedef union { int64_t i; gp_string *s; } gp_key;

typedef struct gp_map {
    gp_obj head;
    int64_t len;       // entrées présentes
    int64_t used;      // entrées présentes ou supprimées
    int64_t cap;       // 0 ou une puissance de 2
    int64_t walkers;   // « for » en cours
    uint32_t *index;   // 2 * cap cases : 0 si libre, sinon numéro d'entrée + 1
    uint32_t *hashes;  // 0 : entrée supprimée
    gp_key *keys;
    void *values;
} gp_map;

static inline uint32_t gp_hash_int(int64_t v) {
    uint32_t h = (uint32_t)((uint64_t)v * 0x9E3779B97F4A7C15u >> 32);
    return h ? h : 1;
}

static inline uint32_t gp_hash_text(const gp_string *s) {
    uint64_t h = (uint64_t)s->len, w;
    int64_t i = 0;
    for (; i + 8 <= s->len; i += 8) {
        memcpy(&w, s->data + i, 8);
        h = (h ^ w) * 0x9E3779B97F4A7C15u;
        h ^= h >> 32;
    }
    w = 0;
    memcpy(&w, s->data + i, (size_t)(s->len - i));
    h = (h ^ w) * 0x9E3779B97F4A7C15u;
    h ^= h >> 32;
    return (uint32_t)h ? (uint32_t)h : 1;
}

static gp_map *gp_map_new(gp_type *type) {
    gp_map *m = gp_alloc(sizeof *m, type);
    memset((char *)m + sizeof(gp_obj), 0, sizeof *m - sizeof(gp_obj));
    return m;
}

static inline void gp_map_link(gp_map *m, int64_t entry) {
    uint32_t mask = (uint32_t)(2 * m->cap - 1), p = m->hashes[entry] & mask;
    while (m->index[p]) p = (p + 1) & mask;
    m->index[p] = (uint32_t)entry + 1;
}

// Donne au dictionnaire la capacité `cap` et reconstruit son index.
static void gp_map_resize(gp_map *m, int64_t cap, size_t elem) {
    size_t size;
    if (cap > INT32_MAX || __builtin_mul_overflow((size_t)cap, elem, &size)) gp_panic(NULL, "dictionnaire trop grand");
    if (cap != m->cap) {
        m->hashes = realloc(m->hashes, (size_t)cap * sizeof *m->hashes);
        m->keys = realloc(m->keys, (size_t)cap * sizeof *m->keys);
        m->values = realloc(m->values, size);
        free(m->index);
        m->index = calloc(2 * (size_t)cap, sizeof *m->index);
        if (!m->hashes || !m->keys || !m->values || !m->index) gp_panic(NULL, "mémoire insuffisante");
        m->cap = cap;
    } else {
        memset(m->index, 0, 2 * (size_t)cap * sizeof *m->index);
    }
    for (int64_t i = 0; i < m->used; i++)
        if (m->hashes[i]) gp_map_link(m, i);
}

// Fait de la place pour une nouvelle entrée.
__attribute__((noinline)) static void gp_map_grow(gp_map *m, size_t elem) {
    if (m->len < m->used && !m->walkers) { // resserre les entrées
        char *values = m->values;
        int64_t n = 0;
        for (int64_t i = 0; i < m->used; i++) {
            if (!m->hashes[i]) continue;
            if (n != i) {
                m->hashes[n] = m->hashes[i];
                m->keys[n] = m->keys[i];
                memcpy(values + (size_t)n * elem, values + (size_t)i * elem, elem);
            }
            n++;
        }
        m->used = n;
    }
    gp_map_resize(m, !m->cap ? 8 : m->used > m->cap / 2 ? m->cap * 2 : m->cap, elem);
}

// Numéro de l'entrée, -1 si la clé est absente. `text` est toujours une constante :
// le compilateur C produit donc une version par sorte de clé.
static inline int64_t gp_map_search(const gp_map *m, gp_key k, uint32_t h, bool text) {
    if (!m->len) return -1;
    uint32_t mask = (uint32_t)(2 * m->cap - 1);
    for (uint32_t p = h & mask; m->index[p]; p = (p + 1) & mask) {
        int64_t e = (int64_t)m->index[p] - 1;
        if (m->hashes[e] == h && (text ? gp_string_eq(m->keys[e].s, k.s) : m->keys[e].i == k.i)) return e;
    }
    return -1;
}

static int64_t gp_map_find_text(const gp_map *m, gp_string *k) {
    return m->len ? gp_map_search(m, (gp_key){.s = k}, gp_hash_text(k), true) : -1;
}
static inline int64_t gp_map_find_int(const gp_map *m, int64_t k) {
    return gp_map_search(m, (gp_key){.i = k}, gp_hash_int(k), false);
}

static int64_t gp_map_add(gp_map *m, gp_key k, uint32_t h, size_t elem) {
    if (m->used == m->cap) gp_map_grow(m, elem);
    int64_t e = m->used++;
    m->len++;
    m->hashes[e] = h;
    m->keys[e] = k;
    memset((char *)m->values + (size_t)e * elem, 0, elem);
    gp_map_link(m, e);
    return e;
}

// Entrée de cette clé, créée avec une valeur à zéro si elle est absente.
static int64_t gp_map_slot_text(gp_map *m, gp_string *k, size_t elem) {
    uint32_t h = gp_hash_text(k);
    int64_t e = gp_map_search(m, (gp_key){.s = k}, h, true);
    if (e >= 0) return e;
    gp_retain(k);
    return gp_map_add(m, (gp_key){.s = k}, h, elem);
}
static inline int64_t gp_map_slot_int(gp_map *m, int64_t k, size_t elem) {
    uint32_t h = gp_hash_int(k);
    int64_t e = gp_map_search(m, (gp_key){.i = k}, h, false);
    return e >= 0 ? e : gp_map_add(m, (gp_key){.i = k}, h, elem);
}

// Copie les entrées telles quelles ; l'appelant retient leurs références.
static gp_map *gp_map_clone(const gp_map *m, size_t elem) {
    gp_map *c = gp_map_new(m->head.type);
    if (!m->len) return c;
    int64_t cap = 8;
    while (cap < m->len) cap *= 2;
    gp_map_resize(c, cap, elem);
    for (int64_t i = 0; i < m->used; i++) {
        if (!m->hashes[i]) continue;
        int64_t e = c->used++;
        c->hashes[e] = m->hashes[i];
        c->keys[e] = m->keys[i];
        memcpy((char *)c->values + (size_t)e * elem, (const char *)m->values + (size_t)i * elem, elem);
        gp_map_link(c, e);
    }
    c->len = c->used;
    return c;
}

static void gp_map_free(gp_map *m) { // après avoir relâché les clés et les valeurs
#ifdef GP_LEAK_CHECK
    if (m->walkers) gp_panic(NULL, "erreur interne : parcours de dictionnaire jamais terminé");
#endif
    free(m->index);
    free(m->hashes);
    free(m->keys);
    free(m->values);
}

static gp_array *gp_string_split(const gp_string *s, const gp_string *sep, gp_type *type, const char *where) {
    if (sep->len == 0) gp_panic(where, "« split » avec un séparateur vide");
    gp_array *a = gp_array_new(type, 0, sizeof(gp_string *));
    for (int64_t from = 0;;) {
        int64_t at = gp_string_find(s, sep, from);
        if (a->len == a->cap) gp_array_grow(a, sizeof(gp_string *));
        ((gp_string **)a->data)[a->len++] = gp_string_slice(s, from, at < 0 ? s->len : at);
        if (at < 0) return a;
        from = at + sep->len;
    }
}

// --- Affichage et saisie --------------------------------------------------------------------------

static void gp_print(const gp_string *s) { fwrite(s->data, 1, (size_t)s->len, stdout); }

static void gp_println(const gp_string *s) { // NULL : seulement la fin de ligne
    if (s) gp_print(s);
    putchar('\n');
}

// Sortie d'erreur. Ce qui a déjà été affiché passe avant, pour que l'écran garde l'ordre du programme.
static void gp_eprint(const gp_string *s) {
    fflush(stdout);
    fwrite(s->data, 1, (size_t)s->len, stderr);
}

static void gp_eprintln(const gp_string *s) {
    if (s) gp_eprint(s);
    else fflush(stdout);
    fputc('\n', stderr);
}

// Texte venu de l'extérieur : un octet qui n'est pas de l'UTF-8 valide est remplacé par U+FFFD.
static gp_string *gp_string_from_bytes(const char *data, int64_t n) {
    int64_t len = 0, chars = 0;
    for (int64_t i = 0; i < n; chars++) {
        uint64_t block;
        while (n - i >= 8 && (memcpy(&block, data + i, 8), !(block & 0x8080808080808080u))) { // huit lettres simples
            i += 8;
            len += 8;
            chars += 8;
        }
        if (i == n) break;
        int k = gp_utf8_check(data + i, n - i);
        len += k ? k : 3;
        i += k ? k : 1;
    }
    gp_string *s = gp_string_new(len);
    s->chars = chars;
    if (len == n) { // tout est valide : chaque remplacement aurait allongé le texte
        if (n) memcpy(s->data, data, (size_t)n);
        return s;
    }
    char *out = s->data;
    for (int64_t i = 0; i < n;) {
        int k = gp_utf8_check(data + i, n - i);
        memcpy(out, k ? data + i : "\xEF\xBF\xBD", k ? (size_t)k : 3);
        out += k ? k : 3;
        i += k ? k : 1;
    }
    return s;
}

// Une ligne de n octets, sans sa fin de ligne, qui peut être celle de Windows.
static gp_string *gp_string_from_line(const char *data, int64_t n) {
    if (n && data[n - 1] == '\n') n--;
    if (n && data[n - 1] == '\r') n--;
    return gp_string_from_bytes(data, n);
}

// Lit une ligne ; NULL quand il n'y a plus rien à lire.
static gp_string *gp_read_line(void) {
    static char *line;
    static size_t cap;
    fflush(stdout); // le message d'invite doit être visible avant d'attendre
    ssize_t n = getline(&line, &cap, stdin);
    return n < 0 ? NULL : gp_string_from_line(line, n);
}

// --- Fichiers et système --------------------------------------------------------------------------
// Un échec donne NULL ou false : c'est au programme de décider quoi faire.

// Texte tel que le système l'attend, à libérer. NULL s'il contient un caractère de code 0,
// où le système s'arrêterait : il ouvrirait un autre fichier que celui demandé.
static char *gp_c_text(const gp_string *s) {
    if (memchr(s->data, 0, (size_t)s->len)) return NULL;
    char *text = malloc((size_t)s->len + 1);
    if (!text) gp_panic(NULL, "mémoire insuffisante");
    memcpy(text, s->data, (size_t)s->len);
    text[s->len] = 0;
    return text;
}

static FILE *gp_open(const gp_string *path, const char *mode) {
    char *name = gp_c_text(path);
    FILE *f = name ? fopen(name, mode) : NULL;
    free(name);
    return f;
}

// Contenu brut d'un fichier, à libérer ; NULL en cas d'échec. *text commence après la
// marque invisible que certains logiciels Windows placent au début.
static char *gp_read_bytes(const gp_string *path, const char **text, int64_t *len) {
    FILE *f = gp_open(path, "rb");
    if (!f) return NULL;
    struct stat st; // la taille n'est qu'une indication : elle est inconnue pour un tube
    size_t cap = fstat(fileno(f), &st) == 0 && st.st_size > 0 ? (size_t)st.st_size + 1 : 4096, n = 0, got;
    char *data = malloc(cap);
    while (data && (got = fread(data + n, 1, cap - n, f)) > 0) {
        n += got;
        if (n < cap) continue;
        char *bigger = realloc(data, cap *= 2);
        if (!bigger) free(data);
        data = bigger;
    }
    if (!data) gp_panic(NULL, "mémoire insuffisante");
    bool failed = ferror(f) != 0; // un dossier s'ouvre, mais ne se lit pas
    fclose(f);
    if (failed) {
        free(data);
        return NULL;
    }
    bool mark = n >= 3 && !memcmp(data, "\xEF\xBB\xBF", 3);
    *text = data + (mark ? 3 : 0);
    *len = (int64_t)n - (mark ? 3 : 0);
    return data;
}

static gp_string *gp_read_file(const gp_string *path) {
    const char *text;
    int64_t len;
    char *data = gp_read_bytes(path, &text, &len);
    if (!data) return NULL;
    gp_string *s = gp_string_from_bytes(text, len);
    free(data);
    return s;
}

static gp_array *gp_read_lines(const gp_string *path, gp_type *type) {
    const char *text;
    int64_t len;
    char *data = gp_read_bytes(path, &text, &len);
    if (!data) return NULL;
    gp_array *a = gp_array_new(type, 0, sizeof(gp_string *));
    for (int64_t i = 0; i < len;) { // la dernière ligne n'a pas toujours de fin de ligne
        const char *end = memchr(text + i, '\n', (size_t)(len - i));
        int64_t n = end ? end - (text + i) + 1 : len - i;
        if (a->len == a->cap) gp_array_grow(a, sizeof(gp_string *));
        ((gp_string **)a->data)[a->len++] = gp_string_from_line(text + i, n);
        i += n;
    }
    free(data);
    return a;
}

static bool gp_write_file(const gp_string *path, const gp_string *text, const char *mode) {
    FILE *f = gp_open(path, mode);
    if (!f) return false;
    bool written = fwrite(text->data, 1, (size_t)text->len, f) == (size_t)text->len;
    return fclose(f) == 0 && written; // un disque plein ne se voit parfois qu'à la fermeture
}

static bool gp_file_exists(const gp_string *path) {
    struct stat st;
    char *name = gp_c_text(path);
    bool exists = name && stat(name, &st) == 0 && !S_ISDIR(st.st_mode);
    free(name);
    return exists;
}

// `action` : unlink pour un fichier, rmdir pour un dossier, qui doit être vide.
static bool gp_delete(const gp_string *path, int (*action)(const char *)) {
    char *name = gp_c_text(path);
    bool deleted = name && action(name) == 0;
    free(name);
    return deleted;
}

static gp_string *gp_get_env(const gp_string *name) {
    char *text = gp_c_text(name);
    const char *value = text ? getenv(text) : NULL;
    free(text);
    return value ? gp_string_from_bytes(value, (int64_t)strlen(value)) : NULL;
}

// Un dossier neuf, vide, que seul l'utilisateur du programme peut lire.
static gp_string *gp_create_temp_folder(void) {
    static const char end[] = "/gallop-XXXXXX";
    const char *root = getenv("TMPDIR");
    if (!root || !*root) root = "/tmp";
    size_t len = strlen(root) + sizeof end - 1;
    char *path = malloc(len + 1);
    if (!path) gp_panic(NULL, "mémoire insuffisante");
    memcpy(path, root, len - (sizeof end - 1));
    memcpy(path + len - (sizeof end - 1), end, sizeof end);
    gp_string *s = gp_string_from_bytes(path, (int64_t)len);
    // Un chemin qui n'est pas de l'UTF-8 vient d'être abîmé, donc allongé : le programme ne retrouverait pas le dossier.
    if (s->len == (int64_t)len && mkdtemp(path)) {
        memcpy(s->data, path, len); // mkdtemp a remplacé les X
    } else {
        gp_release(s);
        s = NULL;
    }
    free(path);
    return s;
}

// Lance un programme et attend sa fin. Renvoie son code, ou 128 + le numéro du signal qui l'a arrêté, comme le font
// les terminaux ; rien s'il n'a pas pu être lancé.
static gp_opt_int gp_run_program(const gp_string *program, const gp_array *args) {
    extern char **environ;
    fflush(stdout); // ce qui a déjà été affiché passe avant ce qu'affichera l'autre programme
    size_t n = (size_t)args->len + 1;
    char **argv = calloc(n + 1, sizeof *argv);
    if (!argv) gp_panic(NULL, "mémoire insuffisante");
    bool valid = true;
    for (size_t i = 0; i < n; i++) {
        argv[i] = gp_c_text(i ? ((gp_string **)args->data)[i - 1] : program);
        valid &= argv[i] != NULL;
    }
    // Ctrl-C s'adresse à l'autre programme : celui-ci continue, pour pouvoir finir son travail. SIGCHLD ignoré ferait
    // perdre le code de fin.
    static const int signals[] = {SIGINT, SIGQUIT, SIGCHLD};
    struct sigaction old[3];
    sigset_t restored;
    sigemptyset(&restored);
    for (int i = 0; i < 3; i++) {
        struct sigaction now = {.sa_handler = signals[i] == SIGCHLD ? SIG_DFL : SIG_IGN};
        sigaction(signals[i], &now, &old[i]);
        if (old[i].sa_handler != SIG_IGN) sigaddset(&restored, signals[i]);
    }
    posix_spawnattr_t attr;
    posix_spawnattr_init(&attr);
    posix_spawnattr_setsigdefault(&attr, &restored);
    posix_spawnattr_setflags(&attr, POSIX_SPAWN_SETSIGDEF);
    pid_t pid;
    int status = 0;
    bool done = valid && posix_spawnp(&pid, argv[0], NULL, &attr, argv, environ) == 0;
    if (done) {
        pid_t ended;
        while ((ended = waitpid(pid, &status, 0)) < 0 && errno == EINTR) {}
        done = ended == pid;
    }
    posix_spawnattr_destroy(&attr);
    for (int i = 0; i < 3; i++) sigaction(signals[i], &old[i], NULL);
    for (size_t i = 0; i < n; i++) free(argv[i]);
    free(argv);
    if (!done) return (gp_opt_int){0};
    return (gp_opt_int){true, WIFSIGNALED(status) ? 128 + WTERMSIG(status) : WEXITSTATUS(status)};
}

static gp_array *gp_program_args(int argc, char **argv, gp_type *type) {
    int64_t n = argc > 1 ? argc - 1 : 0;
    gp_array *a = gp_array_new(type, n, sizeof(gp_string *));
    for (int64_t i = 0; i < n; i++)
        ((gp_string **)a->data)[i] = gp_string_from_bytes(argv[i + 1], (int64_t)strlen(argv[i + 1]));
    return a;
}

// --- Arithmétique vérifiée ------------------------------------------------------------------

static inline int64_t gp_div(int64_t a, int64_t b, const char *where) {
    if (__builtin_expect(b == 0, 0)) gp_panic(where, "division par zéro");
    return b == -1 ? -a : a / b; // INT64_MIN / -1 planterait le processeur
}

static inline int64_t gp_mod(int64_t a, int64_t b, const char *where) {
    if (__builtin_expect(b == 0, 0)) gp_panic(where, "modulo par zéro");
    return b == -1 ? 0 : a % b;
}

// Réel vers entier : tronque vers zéro ; hors limites, sature ; nan donne 0.
static inline int64_t gp_to_int(double v) {
    if (v >= 9223372036854775808.0) return INT64_MAX;
    if (v < -9223372036854775808.0) return INT64_MIN;
    return isnan(v) ? 0 : (int64_t)v;
}

// --- Recherche de fuites ----------------------------------------------------------------------

#ifdef GP_LEAK_CHECK
static void gp_report_leaks(gp_type *const *types, int n) {
    fflush(stdout);
    for (int i = 0; i < n; i++)
        if (types[i]->live)
            fprintf(stderr, "fuite mémoire : %lld objet(s) « %s » jamais libéré(s)\n",
                    (long long)types[i]->live, types[i]->name);
}
#endif
