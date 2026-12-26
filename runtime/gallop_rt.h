// Runtime Gallop : comptage de références, chaînes, affichage, erreurs d'exécution.
//
// Ce fichier est intégré au compilateur, puis recopié en tête de chaque programme
// généré. Tout est « static » pour que le compilateur C puisse tout optimiser.
// Compiler avec -fwrapv : le débordement des int reboucle (complément à deux).

#include <dirent.h>
#include <errno.h>
#include <fcntl.h>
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
#include <time.h>
#include <unistd.h>

// --- Erreurs d'exécution -------------------------------------------------------

#ifdef GP_TEST
// Avec « gallop test », chaque test a son propre processus : une erreur d'exécution n'arrête que lui.
typedef struct gp_test {
    const char *title;
    const char *file; // NULL s'ils sont tous dans le fichier principal
    void (*run)(void);
} gp_test;

static const gp_test *gp_current_test; // NULL dans le processus qui les lance
static bool gp_in_line;                // le test a affiché un début de ligne, avec printf

static void gp_show_test(const gp_test *test, bool passed) {
    bool colored = isatty(STDOUT_FILENO) && !getenv("NO_COLOR");
    printf("%s%s%s%s%s %s\n", gp_in_line ? "\n" : "", test->file ? "  " : "",
           !colored ? "" : passed ? "\033[32m" : "\033[31m", passed ? "✓" : "✗", colored ? "\033[0m" : "", test->title);
    gp_in_line = false;
}

// Une ligne d'explication, sous le nom du test.
static void gp_explain(const gp_test *test, const char *label, const char *text) {
    printf("%s    %s%s%s\n", test->file ? "  " : "", label ? label : "", label ? " : " : "", text);
}
#endif

// Un programme qui lance des tâches a un exemplaire de cet état pour chacune : voir runtime/gallop_task.h.
#ifdef GP_TASKS
#include <pthread.h>
#define GP_LOCAL static _Thread_local
#else
#define GP_LOCAL static
#endif

// Le programme va s'arrêter. Si une autre tâche l'arrête déjà, celle-ci n'a plus rien à dire.
static void gp_stopping(void) {
#ifdef GP_TASKS
    static int started;
    GP_LOCAL bool is_mine;
    if (!is_mine && __atomic_exchange_n(&started, 1, __ATOMIC_SEQ_CST)) for (;;) pause();
    is_mine = true;
#endif
}

__attribute__((noreturn))
static void gp_stop(int code) {
#ifdef GP_TASKS
    fflush(stdout); // exit() attendrait une tâche en train de lire au clavier
    _exit(code);
#endif
    exit(code);
}

__attribute__((noreturn, cold, noinline))
static void gp_panic(const char *where, const char *message) {
    gp_stopping();
#ifdef GP_TEST
    if (gp_current_test) {
        gp_show_test(gp_current_test, false);
        gp_explain(gp_current_test, where, message);
        gp_stop(101);
    }
#endif
    fflush(stdout);
    fprintf(stderr, "erreur d'exécution%s%s : %s\n", where ? " à " : "", where ? where : "", message);
    gp_stop(101);
}

// exit(code) : tout s'arrête là, sans lancer les destructeurs. Ce qui est déjà affiché n'est pas perdu.
__attribute__((noreturn, cold, noinline))
static void gp_exit(int64_t code, const char *where) {
#ifdef GP_TEST
    if (gp_current_test) { // sinon, exit(0) ferait croire que ce test a réussi
        char message[64];
        snprintf(message, sizeof message, "exit(%lld) arrête le programme", (long long)code);
        gp_panic(where, message);
    }
#endif
    gp_stopping();
    gp_stop((int)(code & 0xFF));
}

#ifdef GP_TASKS
// Ce que toutes les tâches partagent sans que le programme le voie : une bibliothèque chargée, les signaux...
static pthread_mutex_t gp_common = PTHREAD_MUTEX_INITIALIZER;
static void gp_enter_common(void) { pthread_mutex_lock(&gp_common); }
static void gp_leave_common(void) { pthread_mutex_unlock(&gp_common); }

// Ce qu'une tâche garde d'un appel à l'autre, comme la place d'une ligne lue, disparaît avec elle.
GP_LOCAL struct { void (*run[8])(void); int count; } gp_cleaning;
static void gp_clean_later(void (*run)(void)) {
    for (int i = 0; i < gp_cleaning.count; i++) if (gp_cleaning.run[i] == run) return;
    gp_cleaning.run[gp_cleaning.count++] = run;
}
static void gp_clean(void) { while (gp_cleaning.count) gp_cleaning.run[--gp_cleaning.count](); }

// Écrites dans runtime/gallop_task.h.
static bool gp_pause(int *alarm);
static void gp_resume(void);
static void gp_tasks_finish(void);
static bool gp_is_task(void);
#else
static inline bool gp_is_task(void) { return false; }
static inline void gp_enter_common(void) {}
static inline void gp_leave_common(void) {}
#define gp_clean_later(run) ((void)(run))
#endif

#ifdef GP_LEAK_CHECK
#define GP_COUNT(type, n) __atomic_add_fetch(&(type)->live, n, __ATOMIC_RELAXED)
#else
#define GP_COUNT(type, n) ((void)0)
#endif

// --- Objets et comptage de références --------------------------------------------
// Chaque objet du tas commence par un gp_obj.
//   rc   : références fortes. Le bit de poids fort marque un objet immortel
//          (littéral de chaîne) ; un compteur qui déborde devient donc immortel
//          au lieu de provoquer une libération prématurée.
//          Dès qu'un objet commence son destructeur, il part de GP_DYING : les
//          références prises et rendues se comptent, sans jamais le relancer.
//   weak : références faibles, plus une tant qu'il reste des références fortes. Elles
//          se comptent par GP_WEAK : les 6 bits du bas donnent la place qu'occupe
//          l'objet, voir gp_take. Il la rend quand il n'en reste aucune.

#define GP_IMMORTAL 0x80000000u
#define GP_DYING 0x70000000u
#define GP_WEAK 64u

struct gp_text;
struct gp_copier;

typedef struct gp_type {
    const char *name;
    void (*drop)(void *); // relâche les champs ; NULL s'il n'y a rien à relâcher
    int64_t live;         // objets vivants, tenu à jour avec GP_LEAK_CHECK
    int32_t number;       // pour une classe qui implémente une interface, hérite d'une autre, ou dont d'autres héritent
    void (*destructor)(void *);
    const char *where;    // où est écrit le destructeur
    void (*show)(struct gp_text *, void *); // pour une erreur : ajoute son contenu à un texte
    // Pour une classe qui hérite d'une autre, ou dont d'autres héritent : `drop` et `destructor` parcourent alors les classes
    // de l'objet, de la plus précise à la plus générale, dont chacune s'occupe de sa part.
    struct gp_type *parent;
    void (*drop_part)(void *);
    void (*finish_part)(void *);
    void *(*twin)(void *);  // objet with { ... } : une copie, dont les références sont retenues ; voir writeTwin
#ifdef GP_TASKS
    // Pour recopier un objet : voir gp_copy_object.
    size_t size;
    bool is_deep;           // pour un tableau : ses éléments ont eux-mêmes des références à recopier
    size_t item;          // d'un tableau : la taille d'un élément
    void (*remap)(struct gp_copier *, void *);
#endif
} gp_type;

typedef struct gp_obj {
    uint32_t rc, weak;
    gp_type *type;
} gp_obj;

// Un programme passe beaucoup de temps à créer et à détruire de petits objets. Chacun prend une place dans un grand
// morceau de mémoire, par taille de 16 en 16 octets ; une fois rendue, elle attend dans gp_rooms le prochain de cette taille.
// Tout le reste vient de malloc, et tout en vient dans deux cas : quand un programme lance des tâches, car un objet y
// disparaît parfois loin de celle qui l'a créé, et avec un détecteur de fautes, qui ne verrait pas qu'une place a été rendue.
#ifdef __has_feature
#if __has_feature(address_sanitizer) || __has_feature(thread_sanitizer) || __has_feature(memory_sanitizer)
#define GP_IS_WATCHED
#endif
#endif
#if defined(GP_TASKS) || defined(GP_IS_WATCHED) || defined(__SANITIZE_ADDRESS__) || defined(__SANITIZE_THREAD__)
enum { GP_ROOMS = 1 };
#else
enum { GP_ROOMS = 17 }; // au-delà de 256 octets, malloc
#endif

typedef struct __attribute__((may_alias)) gp_room { struct gp_room *next; } gp_room;
static gp_room *gp_rooms[GP_ROOMS];
static char *gp_block, *gp_block_end; // le morceau en cours : ce qui n'a encore servi à personne

__attribute__((noinline)) static void *gp_open_room(size_t place) {
    static size_t size = 1 << 14; // le premier morceau ; chacun est deux fois plus grand que le précédent, jusqu'à 1 Mo
    if ((size_t)(gp_block_end - gp_block) < place * 16) { // ce qui reste servira à un objet plus petit
        size_t rest = (size_t)(gp_block_end - gp_block) / 16;
        if (rest) {
            gp_room *r = (gp_room *)gp_block;
            r->next = gp_rooms[rest];
            gp_rooms[rest] = r;
        }
        gp_block = malloc(size);
        if (!gp_block) gp_panic(NULL, "mémoire insuffisante");
        gp_block_end = gp_block + size;
        if (size < 1 << 20) size *= 2;
    }
    void *room = gp_block;
    gp_block += place * 16;
    return room;
}

// La place d'un objet de cette taille ; 0 : elle vient de malloc.
static inline size_t gp_room_of(size_t size) {
    size_t place = (size + 15) / 16;
    return place < GP_ROOMS ? place : 0;
}

static inline void *gp_take(size_t size) {
    size_t place = gp_room_of(size);
    void *p;
    if (place) {
        gp_room *r = gp_rooms[place];
        if (__builtin_expect(!r, 0)) return gp_open_room(place);
        gp_rooms[place] = r->next;
        return r;
    }
    p = malloc(size);
    if (!p) gp_panic(NULL, "mémoire insuffisante");
    return p;
}

static inline void gp_give_place(void *p, size_t place) {
    if (!place) { free(p); return; }
    gp_room *r = p;
    r->next = gp_rooms[place];
    gp_rooms[place] = r;
}

// `size` : celle qui a été demandée.
static inline void gp_give(void *p, size_t size) { if (p) gp_give_place(p, gp_room_of(size)); }

// Une place plus grande, avec le même contenu.
static void *gp_widen(void *old, size_t size, size_t wanted) {
    if (!gp_room_of(size)) {
        void *p = realloc(old, wanted);
        if (!p) gp_panic(NULL, "mémoire insuffisante");
        return p;
    }
    void *p = gp_take(wanted);
    memcpy(p, old, size);
    gp_give(old, size);
    return p;
}

static inline void *gp_alloc(size_t size, gp_type *type) {
    gp_obj *o = gp_take(size);
    o->rc = 1;
    o->weak = GP_WEAK | (uint32_t)gp_room_of(size);
    o->type = type;
    GP_COUNT(type, 1);
    return o;
}

static inline void gp_retain(void *p) {
    gp_obj *o = p;
    if (o && !(o->rc & GP_IMMORTAL)) o->rc++;
}

static inline void gp_weak_retain(void *p) {
    gp_obj *o = p;
    if (o && o->weak < UINT32_MAX - GP_WEAK) o->weak += GP_WEAK; // au-delà, l'objet garde sa place pour toujours
}

static inline void gp_weak_release(void *p) {
    gp_obj *o = p;
    if (o && o->weak < UINT32_MAX - GP_WEAK && (o->weak -= GP_WEAK) < GP_WEAK) gp_give_place(o, o->weak);
}

// Lit une référence faible : une référence forte, ou NULL si l'objet est mort ou en
// train de mourir.
static inline void *gp_weak_load(void *p) {
    gp_obj *o = p;
    if (!o || o->rc == 0 || (o->rc & 0xF0000000u) == GP_DYING) return NULL;
    gp_retain(o);
    return o;
}

// --- Erreurs lancées par le programme ------------------------------------------------
// « throw » range l'erreur ici, et la méthode relâche ce qu'elle garde avant de revenir. Après
// chaque appel d'où une erreur peut sortir, le programme regarde s'il y en a une : il va
// alors au « catch » le plus proche, ou revient à son tour.

typedef struct gp_error {
    gp_obj head;
    const char *where; // la ligne du « throw » ; la valeur lancée suit
} gp_error;

GP_LOCAL gp_error *gp_thrown; // NULL s'il n'y a pas d'erreur en cours
GP_LOCAL const char *gp_site;   // la ligne du programme qui appelle ce que le langage fournit : voir runtime/network.gp
#define gp_is_thrown __builtin_expect(gp_thrown != NULL, 0)

#ifdef GP_TASKS
// Ce qui sort d'une tâche que l'on arrête. Aucun « catch » ne l'attrape : voir gp_try_stop.
static gp_type gp_type_stopped = {"arrêt d'une tâche"};
static gp_error gp_stopped = {{GP_IMMORTAL, GP_WEAK, &gp_type_stopped}, ""};
#endif

static void gp_report_uncaught(const char *place, const char *owner);

// Libérer la tête d'une longue liste chaînée libère toute la liste. Pour ne pas
// épuiser la pile, au-delà d'une certaine profondeur les objets sont mis en attente.
enum { GP_MAX_DROP_DEPTH = 256 };
GP_LOCAL int gp_drop_depth;
GP_LOCAL gp_obj **gp_pending;
GP_LOCAL size_t gp_pending_len, gp_pending_cap;
GP_LOCAL size_t gp_pending_base; // ceux d'avant attendent la fin du destructeur en cours

static void gp_wait(gp_obj *o, size_t place) {
    if (gp_pending_len == gp_pending_cap) {
        gp_pending_cap = gp_pending_cap ? gp_pending_cap * 2 : 64;
        gp_pending = realloc(gp_pending, gp_pending_cap * sizeof *gp_pending);
        if (!gp_pending) gp_panic(NULL, "mémoire insuffisante");
    }
    memmove(gp_pending + place + 1, gp_pending + place, (gp_pending_len - place) * sizeof *gp_pending);
    gp_pending[place] = o;
    gp_pending_len++;
}

// Un destructeur est du code comme un autre : ce qu'il relâche doit disparaître aussitôt,
// même si l'on est déjà loin dans une liste chaînée. La profondeur repart donc de 0, sauf
// si trop de destructeurs se lancent l'un l'autre ; ce qu'il met alors en attente est
// détruit après lui.
enum { GP_MAX_DESTRUCTORS = 32 };
GP_LOCAL int gp_destructors;
GP_LOCAL int64_t gp_destroyed;    // destructeurs lancés depuis le début

// À la fin du programme, vider les champs « static » peut lancer des destructeurs qui les
// remplissent encore : on recommence, mais pas sans fin.
enum { GP_MAX_ROUNDS = 1000 };

// Renvoie false si l'objet doit attendre avant de disparaître.
static bool gp_run_destructor(gp_obj *o) {
    if (o->rc == 0) {
        int depth = gp_drop_depth;
        size_t base = gp_pending_base, start = gp_pending_len;
        o->rc = GP_DYING;
        gp_destroyed++;
        gp_pending_base = start;
        if (++gp_destructors <= GP_MAX_DESTRUCTORS) gp_drop_depth = 0;
        gp_error *thrown = gp_thrown; // cet objet disparaît peut-être à cause d'une erreur, que son destructeur ignore
        gp_thrown = NULL;
        o->type->destructor(o);
        if (gp_thrown) { // rien ne pourrait l'attraper
            gp_report_uncaught("le destructeur de", o->type->name);
            gp_stop(101);
        }
        gp_thrown = thrown;
        gp_destructors--;
        gp_drop_depth = depth;
        gp_pending_base = base;
        // Ce qui le retient encore est peut-être seulement en attente : il passera après.
        if (o->rc != GP_DYING && gp_pending_len > start) {
            gp_wait(o, start);
            return false;
        }
    }
    if (o->rc != GP_DYING) {
        char message[200];
        snprintf(message, sizeof message, "un objet « %.100s » est encore utilisé après son destructeur", o->type->name);
        gp_panic(o->type->where, message);
    }
    return true;
}

static void gp_drop_now(gp_obj *o) {
    gp_drop_depth++;
    bool is_done = !o->type->destructor || gp_run_destructor(o);
    if (is_done && o->type->drop) o->type->drop(o);
    gp_drop_depth--;
    if (is_done) gp_weak_release(o);
}

__attribute__((noinline)) static void gp_destroy(gp_obj *o) {
    GP_COUNT(o->type, -1);
    if (!o->type->drop && !o->type->destructor) {
        gp_weak_release(o);
        return;
    }
    if (gp_drop_depth >= GP_MAX_DROP_DEPTH) {
        gp_wait(o, gp_pending_len);
        return;
    }
    gp_drop_now(o);
    if (gp_drop_depth == 0 && gp_pending_len > gp_pending_base) {
        while (gp_pending_len > gp_pending_base) gp_drop_now(gp_pending[--gp_pending_len]);
        if (gp_pending_len) return;
        free(gp_pending);
        gp_pending = NULL;
        gp_pending_cap = 0;
    }
}

static inline void gp_release(void *p) {
    gp_obj *o = p;
    if (o && !(o->rc & GP_IMMORTAL) && --o->rc == 0) gp_destroy(o);
}

// Un constructeur lance une erreur : l'objet n'a jamais été terminé, et son destructeur ne se lance pas. Ses
// champs sont relâchés, sauf si l'objet s'est déjà rangé ailleurs : il est alors complet.
static void gp_abandon(void *object) {
    gp_obj *o = object;
    if (--o->rc) return;
    GP_COUNT(o->type, -1);
    if (o->type->drop) o->type->drop(o);
    gp_weak_release(o);
}

// --- Héritage -----------------------------------------------------------------------------

static void gp_drop_parts(void *object) {
    for (gp_type *t = ((gp_obj *)object)->type; t; t = t->parent)
        if (t->drop_part) t->drop_part(object);
}

static void gp_finish_parts(void *object) {
    for (gp_type *t = ((gp_obj *)object)->type; t && !gp_thrown; t = t->parent)
        if (t->finish_part) t->finish_part(object);
}

// Pendant la construction d'un Chien, l'objet est un Animal dès que le constructeur d'Animal a rempli sa part, et ne
// devient un Chien qu'une fois complet : aucune méthode de Chien ne voit donc un champ qui n'a pas encore sa valeur.
static inline void gp_become(void *object, gp_type *type) {
    gp_obj *o = object;
    GP_COUNT(o->type, -1);
    GP_COUNT(type, 1);
    o->type = type;
}

// Une erreur a interrompu la construction d'un objet de type `full`. `done` : la classe la plus précise dont le constructeur
// est terminé, ou NULL. Si quelqu'un garde l'objet, il reste ce qu'il était devenu ; sinon, il disparaît comme un objet de
// type `done`, dont le destructeur se lance.
static void gp_undo(void *object, gp_type *full, gp_type *done) {
    gp_obj *o = object;
    gp_type *kept = o->rc > 1 ? o->type : done;
    for (gp_type *t = full; t && t != kept; t = t->parent)
        if (t->drop_part) t->drop_part(o);
    if (kept) {
        gp_become(o, kept);
        gp_release(o);
        return;
    }
    GP_COUNT(o->type, -1);
    gp_weak_release(o);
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
    // Dernière position lue : le caractère, puis l'octet, sur 32 bits chacun. Parcourir un texte
    // accentué par indices croissants ne recommence ainsi pas du début à chaque lecture. Plusieurs
    // tâches peuvent lire le même littéral : elle se lit et s'écrit toujours d'un seul coup.
    uint64_t cursor;
    char data[];   // suivi d'un octet nul, que `len` ne compte pas : le C peut ainsi lire le texte tel quel
} gp_string;

static gp_type gp_type_string = {"string", NULL, 0};

static gp_string *gp_string_new(int64_t len) {
    gp_string *s = gp_alloc(sizeof(gp_string) + (size_t)len + 1, &gp_type_string);
    s->len = len;
    s->data[len] = '\0';
    s->chars = -1;
    s->cursor = 0;
    return s;
}

// Le début de ce texte, qui vient d'être créé et dont seuls ces octets ont été écrits.
static gp_string *gp_string_cut(gp_string *s, int64_t len) {
    if (len == s->len) return s;
    gp_string *cut = gp_string_new(len);
    memcpy(cut->data, s->data, (size_t)len);
    gp_release(s);
    return cut;
}

static inline int64_t gp_string_length(gp_string *s) {
    if (s->chars < 0) {
        int64_t n = 0;
        int64_t i = 0;
        for (uint64_t block; i + 8 <= s->len; i += 8) { // huit octets à la fois : ceux qui ne commencent pas un caractère
            memcpy(&block, s->data + i, 8);
            n += 8 - __builtin_popcountll(block >> 7 & ~block >> 6 & 0x0101010101010101u);
        }
        for (; i < s->len; i++) n += !gp_utf8_inside(s->data[i]);
        s->chars = n;
    }
    return s->chars;
}

// Position en octets du caractère i, avec 0 <= i <= longueur.
static int64_t gp_string_offset(gp_string *s, int64_t i) {
    if (gp_string_length(s) == s->len) return i; // rien que de l'ASCII
    if (i == s->chars) return s->len;
    uint64_t last = __atomic_load_n(&s->cursor, __ATOMIC_RELAXED);
    int64_t c = (int64_t)(last >> 32), b = (int64_t)(last & UINT32_MAX);
    if (i < c / 2) c = b = 0;
    for (; c < i; c++) do b++; while (gp_utf8_inside(s->data[b]));
    for (; c > i; c--) do b--; while (gp_utf8_inside(s->data[b]));
    if (b <= UINT32_MAX) __atomic_store_n(&s->cursor, (uint64_t)c << 32 | (uint64_t)b, __ATOMIC_RELAXED);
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

// Majuscules et minuscules, d'après Unicode 15 : un caractère en donne toujours un seul, donc « ß » reste « ß ».
typedef struct { uint32_t first, last, step; int32_t shift; } gp_case_run; // un caractère sur `step`, de first à last

static const gp_case_run gp_upper_runs[] = {
    {97, 122, 1, -32}, {181, 181, 1, 743}, {224, 246, 1, -32}, {248, 254, 1, -32}, {255, 255, 1, 121},
    {257, 303, 2, -1}, {305, 305, 1, -232}, {307, 311, 2, -1}, {314, 328, 2, -1}, {331, 375, 2, -1}, {378, 382, 2, -1},
    {383, 383, 1, -300}, {384, 384, 1, 195}, {387, 389, 2, -1}, {392, 392, 1, -1}, {396, 396, 1, -1}, {402, 402, 1, -1},
    {405, 405, 1, 97}, {409, 409, 1, -1}, {410, 410, 1, 163}, {414, 414, 1, 130}, {417, 421, 2, -1}, {424, 424, 1, -1},
    {429, 429, 1, -1}, {432, 432, 1, -1}, {436, 438, 2, -1}, {441, 441, 1, -1}, {445, 445, 1, -1}, {447, 447, 1, 56},
    {453, 453, 1, -1}, {454, 454, 1, -2}, {456, 456, 1, -1}, {457, 457, 1, -2}, {459, 459, 1, -1}, {460, 460, 1, -2},
    {462, 476, 2, -1}, {477, 477, 1, -79}, {479, 495, 2, -1}, {498, 498, 1, -1}, {499, 499, 1, -2}, {501, 501, 1, -1},
    {505, 543, 2, -1}, {547, 563, 2, -1}, {572, 572, 1, -1}, {575, 576, 1, 10815}, {578, 578, 1, -1}, {583, 591, 2, -1},
    {592, 592, 1, 10783}, {593, 593, 1, 10780}, {594, 594, 1, 10782}, {595, 595, 1, -210}, {596, 596, 1, -206},
    {598, 599, 1, -205}, {601, 601, 1, -202}, {603, 603, 1, -203}, {604, 604, 1, 42319}, {608, 608, 1, -205},
    {609, 609, 1, 42315}, {611, 611, 1, -207}, {613, 613, 1, 42280}, {614, 614, 1, 42308}, {616, 616, 1, -209},
    {617, 617, 1, -211}, {618, 618, 1, 42308}, {619, 619, 1, 10743}, {620, 620, 1, 42305}, {623, 623, 1, -211},
    {625, 625, 1, 10749}, {626, 626, 1, -213}, {629, 629, 1, -214}, {637, 637, 1, 10727}, {640, 640, 1, -218},
    {642, 642, 1, 42307}, {643, 643, 1, -218}, {647, 647, 1, 42282}, {648, 648, 1, -218}, {649, 649, 1, -69},
    {650, 651, 1, -217}, {652, 652, 1, -71}, {658, 658, 1, -219}, {669, 669, 1, 42261}, {670, 670, 1, 42258},
    {837, 837, 1, 84}, {881, 883, 2, -1}, {887, 887, 1, -1}, {891, 893, 1, 130}, {940, 940, 1, -38}, {941, 943, 1, -37},
    {945, 961, 1, -32}, {962, 962, 1, -31}, {963, 971, 1, -32}, {972, 972, 1, -64}, {973, 974, 1, -63},
    {976, 976, 1, -62}, {977, 977, 1, -57}, {981, 981, 1, -47}, {982, 982, 1, -54}, {983, 983, 1, -8},
    {985, 1007, 2, -1}, {1008, 1008, 1, -86}, {1009, 1009, 1, -80}, {1010, 1010, 1, 7}, {1011, 1011, 1, -116},
    {1013, 1013, 1, -96}, {1016, 1016, 1, -1}, {1019, 1019, 1, -1}, {1072, 1103, 1, -32}, {1104, 1119, 1, -80},
    {1121, 1153, 2, -1}, {1163, 1215, 2, -1}, {1218, 1230, 2, -1}, {1231, 1231, 1, -15}, {1233, 1327, 2, -1},
    {1377, 1414, 1, -48}, {4304, 4346, 1, 3008}, {4349, 4351, 1, 3008}, {5112, 5117, 1, -8}, {7296, 7296, 1, -6254},
    {7297, 7297, 1, -6253}, {7298, 7298, 1, -6244}, {7299, 7300, 1, -6242}, {7301, 7301, 1, -6243},
    {7302, 7302, 1, -6236}, {7303, 7303, 1, -6181}, {7304, 7304, 1, 35266}, {7545, 7545, 1, 35332},
    {7549, 7549, 1, 3814}, {7566, 7566, 1, 35384}, {7681, 7829, 2, -1}, {7835, 7835, 1, -59}, {7841, 7935, 2, -1},
    {7936, 7943, 1, 8}, {7952, 7957, 1, 8}, {7968, 7975, 1, 8}, {7984, 7991, 1, 8}, {8000, 8005, 1, 8},
    {8017, 8023, 2, 8}, {8032, 8039, 1, 8}, {8048, 8049, 1, 74}, {8050, 8053, 1, 86}, {8054, 8055, 1, 100},
    {8056, 8057, 1, 128}, {8058, 8059, 1, 112}, {8060, 8061, 1, 126}, {8064, 8071, 1, 8}, {8080, 8087, 1, 8},
    {8096, 8103, 1, 8}, {8112, 8113, 1, 8}, {8115, 8115, 1, 9}, {8126, 8126, 1, -7205}, {8131, 8131, 1, 9},
    {8144, 8145, 1, 8}, {8160, 8161, 1, 8}, {8165, 8165, 1, 7}, {8179, 8179, 1, 9}, {8526, 8526, 1, -28},
    {8560, 8575, 1, -16}, {8580, 8580, 1, -1}, {9424, 9449, 1, -26}, {11312, 11359, 1, -48}, {11361, 11361, 1, -1},
    {11365, 11365, 1, -10795}, {11366, 11366, 1, -10792}, {11368, 11372, 2, -1}, {11379, 11379, 1, -1},
    {11382, 11382, 1, -1}, {11393, 11491, 2, -1}, {11500, 11502, 2, -1}, {11507, 11507, 1, -1},
    {11520, 11557, 1, -7264}, {11559, 11559, 1, -7264}, {11565, 11565, 1, -7264}, {42561, 42605, 2, -1},
    {42625, 42651, 2, -1}, {42787, 42799, 2, -1}, {42803, 42863, 2, -1}, {42874, 42876, 2, -1}, {42879, 42887, 2, -1},
    {42892, 42892, 1, -1}, {42897, 42899, 2, -1}, {42900, 42900, 1, 48}, {42903, 42921, 2, -1}, {42933, 42947, 2, -1},
    {42952, 42954, 2, -1}, {42961, 42961, 1, -1}, {42967, 42969, 2, -1}, {42998, 42998, 1, -1}, {43859, 43859, 1, -928},
    {43888, 43967, 1, -38864}, {65345, 65370, 1, -32}, {66600, 66639, 1, -40}, {66776, 66811, 1, -40},
    {66967, 66977, 1, -39}, {66979, 66993, 1, -39}, {66995, 67001, 1, -39}, {67003, 67004, 1, -39},
    {68800, 68850, 1, -64}, {71872, 71903, 1, -32}, {93792, 93823, 1, -32}, {125218, 125251, 1, -34}
};

static const gp_case_run gp_lower_runs[] = {
    {65, 90, 1, 32}, {192, 214, 1, 32}, {216, 222, 1, 32}, {256, 302, 2, 1}, {304, 304, 1, -199}, {306, 310, 2, 1},
    {313, 327, 2, 1}, {330, 374, 2, 1}, {376, 376, 1, -121}, {377, 381, 2, 1}, {385, 385, 1, 210}, {386, 388, 2, 1},
    {390, 390, 1, 206}, {391, 391, 1, 1}, {393, 394, 1, 205}, {395, 395, 1, 1}, {398, 398, 1, 79}, {399, 399, 1, 202},
    {400, 400, 1, 203}, {401, 401, 1, 1}, {403, 403, 1, 205}, {404, 404, 1, 207}, {406, 406, 1, 211},
    {407, 407, 1, 209}, {408, 408, 1, 1}, {412, 412, 1, 211}, {413, 413, 1, 213}, {415, 415, 1, 214}, {416, 420, 2, 1},
    {422, 422, 1, 218}, {423, 423, 1, 1}, {425, 425, 1, 218}, {428, 428, 1, 1}, {430, 430, 1, 218}, {431, 431, 1, 1},
    {433, 434, 1, 217}, {435, 437, 2, 1}, {439, 439, 1, 219}, {440, 440, 1, 1}, {444, 444, 1, 1}, {452, 452, 1, 2},
    {453, 453, 1, 1}, {455, 455, 1, 2}, {456, 456, 1, 1}, {458, 458, 1, 2}, {459, 475, 2, 1}, {478, 494, 2, 1},
    {497, 497, 1, 2}, {498, 500, 2, 1}, {502, 502, 1, -97}, {503, 503, 1, -56}, {504, 542, 2, 1}, {544, 544, 1, -130},
    {546, 562, 2, 1}, {570, 570, 1, 10795}, {571, 571, 1, 1}, {573, 573, 1, -163}, {574, 574, 1, 10792},
    {577, 577, 1, 1}, {579, 579, 1, -195}, {580, 580, 1, 69}, {581, 581, 1, 71}, {582, 590, 2, 1}, {880, 882, 2, 1},
    {886, 886, 1, 1}, {895, 895, 1, 116}, {902, 902, 1, 38}, {904, 906, 1, 37}, {908, 908, 1, 64}, {910, 911, 1, 63},
    {913, 929, 1, 32}, {931, 939, 1, 32}, {975, 975, 1, 8}, {984, 1006, 2, 1}, {1012, 1012, 1, -60}, {1015, 1015, 1, 1},
    {1017, 1017, 1, -7}, {1018, 1018, 1, 1}, {1021, 1023, 1, -130}, {1024, 1039, 1, 80}, {1040, 1071, 1, 32},
    {1120, 1152, 2, 1}, {1162, 1214, 2, 1}, {1216, 1216, 1, 15}, {1217, 1229, 2, 1}, {1232, 1326, 2, 1},
    {1329, 1366, 1, 48}, {4256, 4293, 1, 7264}, {4295, 4295, 1, 7264}, {4301, 4301, 1, 7264}, {5024, 5103, 1, 38864},
    {5104, 5109, 1, 8}, {7312, 7354, 1, -3008}, {7357, 7359, 1, -3008}, {7680, 7828, 2, 1}, {7838, 7838, 1, -7615},
    {7840, 7934, 2, 1}, {7944, 7951, 1, -8}, {7960, 7965, 1, -8}, {7976, 7983, 1, -8}, {7992, 7999, 1, -8},
    {8008, 8013, 1, -8}, {8025, 8031, 2, -8}, {8040, 8047, 1, -8}, {8072, 8079, 1, -8}, {8088, 8095, 1, -8},
    {8104, 8111, 1, -8}, {8120, 8121, 1, -8}, {8122, 8123, 1, -74}, {8124, 8124, 1, -9}, {8136, 8139, 1, -86},
    {8140, 8140, 1, -9}, {8152, 8153, 1, -8}, {8154, 8155, 1, -100}, {8168, 8169, 1, -8}, {8170, 8171, 1, -112},
    {8172, 8172, 1, -7}, {8184, 8185, 1, -128}, {8186, 8187, 1, -126}, {8188, 8188, 1, -9}, {8486, 8486, 1, -7517},
    {8490, 8490, 1, -8383}, {8491, 8491, 1, -8262}, {8498, 8498, 1, 28}, {8544, 8559, 1, 16}, {8579, 8579, 1, 1},
    {9398, 9423, 1, 26}, {11264, 11311, 1, 48}, {11360, 11360, 1, 1}, {11362, 11362, 1, -10743},
    {11363, 11363, 1, -3814}, {11364, 11364, 1, -10727}, {11367, 11371, 2, 1}, {11373, 11373, 1, -10780},
    {11374, 11374, 1, -10749}, {11375, 11375, 1, -10783}, {11376, 11376, 1, -10782}, {11378, 11378, 1, 1},
    {11381, 11381, 1, 1}, {11390, 11391, 1, -10815}, {11392, 11490, 2, 1}, {11499, 11501, 2, 1}, {11506, 11506, 1, 1},
    {42560, 42604, 2, 1}, {42624, 42650, 2, 1}, {42786, 42798, 2, 1}, {42802, 42862, 2, 1}, {42873, 42875, 2, 1},
    {42877, 42877, 1, -35332}, {42878, 42886, 2, 1}, {42891, 42891, 1, 1}, {42893, 42893, 1, -42280},
    {42896, 42898, 2, 1}, {42902, 42920, 2, 1}, {42922, 42922, 1, -42308}, {42923, 42923, 1, -42319},
    {42924, 42924, 1, -42315}, {42925, 42925, 1, -42305}, {42926, 42926, 1, -42308}, {42928, 42928, 1, -42258},
    {42929, 42929, 1, -42282}, {42930, 42930, 1, -42261}, {42931, 42931, 1, 928}, {42932, 42946, 2, 1},
    {42948, 42948, 1, -48}, {42949, 42949, 1, -42307}, {42950, 42950, 1, -35384}, {42951, 42953, 2, 1},
    {42960, 42960, 1, 1}, {42966, 42968, 2, 1}, {42997, 42997, 1, 1}, {65313, 65338, 1, 32}, {66560, 66599, 1, 40},
    {66736, 66771, 1, 40}, {66928, 66938, 1, 39}, {66940, 66954, 1, 39}, {66956, 66962, 1, 39}, {66964, 66965, 1, 39},
    {68736, 68786, 1, 64}, {71840, 71871, 1, 32}, {93760, 93791, 1, 32}, {125184, 125217, 1, 34}
};

static uint32_t gp_change_case(uint32_t c, bool upper) {
    if (c < 0x80) return c >= (upper ? 'a' : 'A') && c <= (upper ? 'z' : 'Z') ? c ^ 0x20 : c;
    const gp_case_run *runs = upper ? gp_upper_runs : gp_lower_runs;
    size_t low = 0, high = upper ? sizeof gp_upper_runs / sizeof *runs : sizeof gp_lower_runs / sizeof *runs;
    while (low < high) { // la première suite qui ne finit pas avant c
        size_t middle = (low + high) / 2;
        if (runs[middle].last < c) low = middle + 1; else high = middle;
    }
    size_t count = upper ? sizeof gp_upper_runs / sizeof *runs : sizeof gp_lower_runs / sizeof *runs;
    if (low == count || c < runs[low].first || (c - runs[low].first) % runs[low].step) return c;
    return c + (uint32_t)runs[low].shift;
}

static gp_string *gp_string_change_case(gp_string *s, bool upper) {
    char unit[4];
    int64_t size = 0;
    bool changes = false;
    if (gp_string_length(s) == s->len) { // rien que de l'ASCII
        char first = upper ? 'a' : 'A';
        for (int64_t i = 0; i < s->len; i++) changes |= (unsigned char)(s->data[i] - first) < 26;
        if (!changes) {
            gp_retain(s);
            return s;
        }
        gp_string *r = gp_string_new(s->len);
        for (int64_t i = 0; i < s->len; i++) r->data[i] = (char)(s->data[i] ^ ((unsigned char)(s->data[i] - first) < 26) << 5);
        r->chars = s->chars;
        return r;
    }
    for (int64_t i = 0; i < s->len;) { // une lettre et sa majuscule n'occupent pas toujours autant d'octets
        uint32_t c = gp_utf8_next(s->data, &i), other = gp_change_case(c, upper);
        changes |= other != c;
        size += gp_utf8_encode(other, unit);
    }
    if (!changes) {
        gp_retain(s);
        return s;
    }
    gp_string *r = gp_string_new(size);
    char *out = r->data;
    for (int64_t i = 0; i < s->len;) out += gp_utf8_encode(gp_change_case(gp_utf8_next(s->data, &i), upper), out);
    r->chars = s->chars;
    return r;
}

// Complète s avec le caractère `fill` pour atteindre `width` caractères. Deux fois la part ajoutée avant le texte :
// `before` vaut 0 (texte à gauche), 1 (au centre) ou 2 (à droite). Un texte déjà assez long reste entier.
static gp_string *gp_string_align(gp_string *s, int64_t width, uint32_t fill, int before) {
    int64_t chars = gp_string_length(s);
    if (width <= chars) {
        gp_retain(s);
        return s;
    }
    char unit[4];
    int64_t extra = width - chars, size = gp_utf8_encode(fill, unit), lead = before == 1 ? extra / 2 : before ? extra : 0;
    if (extra > (INT64_MAX - s->len) / 8) gp_panic(NULL, "mémoire insuffisante");
    gp_string *r = gp_string_new(s->len + extra * size);
    char *out = r->data;
    for (int64_t i = 0; i <= extra; i++) {
        if (i == lead) {
            memcpy(out, s->data, (size_t)s->len);
            out += s->len;
        }
        if (i == extra) break;
        memcpy(out, unit, (size_t)size);
        out += size;
    }
    r->chars = width;
    return r;
}

// Un entier écrit dans une autre base, de 2 à 36. En base 2 et 16, les 64 bits d'un nombre négatif se relisent aussi : c'est ainsi
// que toBinary et toHex l'écrivent.
static gp_opt_int gp_string_to_int_in(const gp_string *s, int64_t base, const char *where) {
    if (base < 2 || base > 36) {
        char message[80];
        snprintf(message, sizeof message, "« toInt » attend une base de 2 à 36, pas %lld", (long long)base);
        gp_panic(where, message);
    }
    int64_t i = s->len > 0 && (s->data[0] == '-' || s->data[0] == '+');
    bool negative = i && s->data[0] == '-';
    uint64_t v = 0, max = !i && (base == 2 || base == 16) ? UINT64_MAX : (uint64_t)INT64_MAX + negative;
    if (i == s->len) return (gp_opt_int){0};
    for (; i < s->len; i++) {
        unsigned char c = (unsigned char)s->data[i];
        uint64_t d = c >= '0' && c <= '9' ? c - '0' : c >= 'a' && c <= 'z' ? c - 'a' + 10 : c >= 'A' && c <= 'Z' ? c - 'A' + 10 : 99;
        if (d >= (uint64_t)base || v > (max - d) / (uint64_t)base) return (gp_opt_int){0};
        v = v * (uint64_t)base + d;
    }
    return (gp_opt_int){true, (int64_t)(negative ? 0 - v : v)};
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

// Compare s à un texte du programme, dont le compilateur C connaît la longueur.
static inline __attribute__((always_inline)) bool gp_string_is(const gp_string *s, const char *text, int64_t len) {
    return s->len == len && memcmp(s->data, text, (size_t)len) == 0;
}

// Ajoute du texte à la chaîne rangée dans *place. Si personne d'autre ne la partage,
// elle est agrandie sur place, ce qui évite de tout recopier à chaque ajout ; `text`
// ne doit alors pas pointer dans la chaîne elle-même.
static void gp_string_append_text(gp_string **place, const char *text, int64_t len, int64_t chars, bool in_place) {
    gp_string *s = *place;
    int64_t old = s->len, total = s->chars >= 0 && chars >= 0 ? s->chars + chars : -1;
    if (in_place && s->head.rc == 1) {
        size_t room = s->head.weak % GP_WEAK, wanted = sizeof(gp_string) + (size_t)(old + len) + 1;
        if (!room) {
            s = realloc(s, wanted);
            if (!s) gp_panic(NULL, "mémoire insuffisante");
        } else if (wanted > room * 16) {
            s = gp_widen(s, sizeof(gp_string) + (size_t)old + 1, wanted);
            s->head.weak = GP_WEAK | (uint32_t)gp_room_of(wanted);
        }
        memcpy(s->data + old, text, (size_t)len);
        s->len = old + len;
        s->data[s->len] = '\0';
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

// Écrit les chiffres de v, deux par deux, et dit combien il y en a.
static int gp_format_whole(char *out, uint64_t v) {
    static const char pairs[] = "00010203040506070809101112131415161718192021222324252627282930313233343536373839404142434445464748"
        "495051525354555657585960616263646566676869707172737475767778798081828384858687888990919293949596979899";
    int n = 1;
    for (uint64_t left = v; left >= 10; left /= 100) n += left < 100 ? 1 : 2;
    int i = n;
    for (; v >= 100; v /= 100) memcpy(out + (i -= 2), pairs + 2 * (v % 100), 2);
    if (v >= 10) memcpy(out, pairs + 2 * v, 2); else out[0] = (char)('0' + v);
    return n;
}

// Écrit v avec le moins de chiffres possible sans perdre d'information, et
// toujours avec une décimale : 10.0, 0.1, 1.5e+20. `digits` vaut 9 (float) ou 17.
static int gp_format_real(char *out, size_t size, double v, int digits) {
    if (isnan(v)) return snprintf(out, size, "nan");
    if (isinf(v)) return snprintf(out, size, v < 0 ? "-inf" : "inf");
    // Un nombre écrit avec 15 chiffres (6 pour un float) se retrouve toujours ainsi, suivi de zéros : inutile d'en essayer moins,
    // sauf tout près de 0, où il reste moins de chiffres.
    int known = digits == 9 ? 5 : 14;
    if (digits == 17 && (v == 0 || (fabs(v) >= 1e-5 && fabs(v) < 1e15))) {
        // Presque tous ont peu de décimales : un entier de 15 chiffres au plus, divisé par une puissance de dix, les redonne.
        static const double tens[] = {1, 1e1, 1e2, 1e3, 1e4, 1e5, 1e6, 1e7, 1e8, 1e9, 1e10, 1e11, 1e12, 1e13, 1e14, 1e15, 1e16, 1e17, 1e18, 1e19};
        for (int k = 1; k < 20; k++) {
            double whole = rint(fabs(v) * tens[k]);
            if (whole >= 1e15) break;
            if (whole / tens[k] != fabs(v)) continue;
            char all[24], *to = out;
            int n = gp_format_whole(all, (uint64_t)whole);
            if (signbit(v)) *to++ = '-';
            for (int i = n > k ? n : k + 1; i > 0; i--) {
                *to++ = i > n ? '0' : all[n - i];
                if (i == k + 1) *to++ = '.';
            }
            *to = '\0';
            return (int)(to - out);
        }
    }
    bool is_tiny = v != 0 && fabs(v) < (digits == 9 ? 1e-36 : 1e-290);
    int p = is_tiny ? 0 : known;
    do {
        snprintf(out, size, "%.*e", p, v);
        double back = digits == 9 ? (double)strtof(out, NULL) : strtod(out, NULL);
        if (back == v) break;
    } while (++p < digits - 1);
    if (p == digits - 1) snprintf(out, size, "%.*e", p, v);
    char *first = out + (out[0] == '-'), *end = strchr(first, 'e');
    int exp = atoi(end + 1);
    while (p > 0 && first[1 + p] == '0') p--;
    if (exp < -5 || exp >= 16) {
        memmove(first + (p ? p + 2 : 1), end, strlen(end) + 1);
        return (int)strlen(out);
    }
    int decimals = p - exp > 1 ? p - exp : 1;
    if (digits == 9) return snprintf(out, size, "%.*f", decimals, v);
    // Les mêmes chiffres, avec la virgule à sa place.
    char kept[24] = {first[0]};
    if (p) memcpy(kept + 1, first + 2, (size_t)p);
    char *to = first;
    if (exp < 0) { *to++ = '0'; *to++ = '.'; for (int i = -1; i > exp; i--) *to++ = '0'; }
    for (int i = 0; i <= p || i <= exp + 1; i++) {
        if (exp >= 0 && i == exp + 1) *to++ = '.';
        if (exp < 0 && i > p) break;
        *to++ = i <= p ? kept[i] : '0';
    }
    *to = '\0';
    return (int)(to - out);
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
    gp_part p;
    p.text = NULL;
    p.buf[0] = '-';
    p.len = v < 0 ? 1 + gp_format_whole(p.buf + 1, -(uint64_t)v) : gp_format_whole(p.buf, (uint64_t)v);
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

// Texte en construction, pour afficher une struct, un tableau... morceau par morceau.
typedef struct gp_text {
    char *data;
    int64_t len, cap;
} gp_text;

static void gp_text_add(gp_text *b, const char *s, int64_t n) {
    if (b->len + n > b->cap) {
        b->cap = 2 * b->cap + n + 32;
        b->data = realloc(b->data, (size_t)b->cap);
        if (!b->data) gp_panic(NULL, "mémoire insuffisante");
    }
    memcpy(b->data + b->len, s, (size_t)n);
    b->len += n;
}

static void gp_text_part(gp_text *b, gp_part p) { gp_text_add(b, p.text ? p.text : p.buf, p.len); }

// Ajoute la chaîne qu'une fonction vient de renvoyer.
static void gp_text_release(gp_text *b, gp_string *s) {
    if (!s) return; // elle a lancé une erreur
    gp_text_add(b, s->data, s->len);
    gp_release(s);
}

// Ajoute un texte tel qu'on l'écrirait dans un programme, entre guillemets.
static void gp_text_quoted(gp_text *b, const char *s, int64_t n, char quote) {
    gp_text_add(b, &quote, 1);
    int64_t from = 0;
    for (int64_t i = 0; i < n; i++) {
        unsigned char c = (unsigned char)s[i];
        bool is_insert = quote == '"' && c == '$' && i + 1 < n && s[i + 1] == '{';
        if (c >= ' ' && c != 0x7F && c != quote && c != '\\' && !is_insert) continue;
        gp_text_add(b, s + from, i - from);
        from = i + 1;
        char out[8] = {'\\', (char)c};
        int len = 2;
        if (c == '\n') out[1] = 'n';
        else if (c == '\t') out[1] = 't';
        else if (c == '\r') out[1] = 'r';
        else if (c == 0) out[1] = '0';
        else if (c < ' ' || c == 0x7F) len = snprintf(out, sizeof out, "\\u{%X}", c);
        gp_text_add(b, out, len);
    }
    gp_text_add(b, s + from, n - from);
    gp_text_add(b, &quote, 1);
}
static void gp_error_show(gp_text *b, gp_error *e) { e->head.type->show(b, e); }

// Une erreur que rien n'a attrapée : montre ce qu'elle contient. `place` : ce qui l'a empêchée d'aller plus loin, comme le
// destructeur de la classe `owner`.
static void gp_report_uncaught(const char *place, const char *owner) {
    gp_stopping();
    gp_error *e = gp_thrown;
    gp_thrown = NULL;
    gp_text text = {0};
    const char *name = e->head.type->name;
    gp_error_show(&text, e);
    if (gp_thrown) { // afficher l'erreur en a lancé une autre
        gp_release(gp_thrown);
        gp_thrown = NULL;
        text.len = 0;
    }
    // Un « toString » ne dit pas toujours de quelle erreur il s'agit.
    size_t len = strlen(name);
    bool isNamed = text.len >= (int64_t)len && !memcmp(text.data, name, len);
#ifdef GP_TEST
    if (gp_current_test) {
        gp_show_test(gp_current_test, false);
        printf("%s    %s : erreur non attrapée : %s%s%.*s\n", gp_current_test->file ? "  " : "", e->where, isNamed ? "" : name,
               isNamed || !text.len ? "" : " : ", (int)text.len, text.data ? text.data : "");
        gp_stop(101);
    }
#endif
    fflush(stdout);
    fprintf(stderr, "erreur non attrapée à %s", e->where);
    if (place) fprintf(stderr, ", dans %s", place);
    if (owner) fprintf(stderr, " « %s »", owner);
    fprintf(stderr, " :\n%s%s%.*s\n", isNamed ? "" : name, isNamed || !text.len ? "" : " : ", (int)text.len, text.data ? text.data : "");
    free(text.data);
    gp_release(e);
}
static void gp_text_string(gp_text *b, const gp_string *s) { gp_text_quoted(b, s->data, s->len, '"'); }
static void gp_text_char(gp_text *b, uint32_t c) {
    char text[4];
    gp_text_quoted(b, text, gp_utf8_encode(c, text), '\'');
}

// Les tableaux et les dictionnaires en cours d'affichage, du plus récent au plus ancien : l'un d'eux peut se contenir.
typedef struct gp_shown {
    const void *object;
    struct gp_shown *outer;
} gp_shown;
GP_LOCAL gp_shown *gp_showing;

static bool gp_show_enter(gp_shown *here, const void *object) { // false s'il est déjà en cours d'affichage
    for (gp_shown *s = gp_showing; s; s = s->outer) if (s->object == object) return false;
    *here = (gp_shown){object, gp_showing};
    gp_showing = here;
    return true;
}
static void gp_show_leave(const gp_shown *here) { gp_showing = here->outer; }

// Les paires de tableaux ou de dictionnaires déjà rencontrées par la comparaison en cours, quand ils peuvent se contenir.
// La première différence arrête tout : tant que l'on compare, aucune de ces paires n'est différente. En retrouver une
// n'apprend donc rien, et chacune n'est parcourue qu'une fois.
typedef struct gp_pair { const void *a, *b; } gp_pair;
GP_LOCAL struct { gp_pair *table; size_t count, cap, depth; } gp_compared;

static gp_pair *gp_pair_place(const void *a, const void *b) { // la place de cette paire, ou celle où la mettre
    size_t i = (size_t)((((uintptr_t)a * 31 + (uintptr_t)b) * 0x9E3779B97F4A7C15u) >> 32) & (gp_compared.cap - 1);
    while (gp_compared.table[i].a && (gp_compared.table[i].a != a || gp_compared.table[i].b != b)) {
        i = (i + 1) & (gp_compared.cap - 1);
    }
    return &gp_compared.table[i];
}

static bool gp_compare_enter(const void *a, const void *b) { // false si cette paire est déjà connue
    if (gp_compared.count * 2 >= gp_compared.cap) {
        gp_pair *old = gp_compared.table;
        size_t cap = gp_compared.cap;
        gp_compared.cap = cap ? cap * 4 : 32;
        gp_compared.table = calloc(gp_compared.cap, sizeof *old);
        if (!gp_compared.table) gp_panic(NULL, "mémoire insuffisante");
        for (size_t i = 0; i < cap; i++) if (old[i].a) *gp_pair_place(old[i].a, old[i].b) = old[i];
        free(old);
    }
    gp_pair *place = gp_pair_place(a, b);
    if (place->a) return false;
    *place = (gp_pair){a, b};
    gp_compared.count++;
    gp_compared.depth++;
    return true;
}

static void gp_compare_leave(void) {
    if (--gp_compared.depth) return;
    free(gp_compared.table);
    gp_compared.table = NULL;
    gp_compared.count = gp_compared.cap = 0;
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
    size_t size;
    a->len = a->cap = len;
    if (__builtin_mul_overflow((size_t)len, elem, &size)) gp_panic(NULL, "mémoire insuffisante");
    a->data = len ? gp_take(size) : NULL;
    return a;
}

static inline void gp_array_free(gp_array *a, size_t elem) { gp_give(a->data, (size_t)a->cap * elem); } // une fois vidé

static inline void gp_check_size(int64_t size, const char *where) {
    if (size >= 0) return;
    char message[64];
    snprintf(message, sizeof message, "taille de tableau négative (%lld)", (long long)size);
    gp_panic(where, message);
}

// Double la capacité : ajouter n éléments un par un coûte O(n) au total.
__attribute__((noinline)) static void gp_array_grow(gp_array *a, size_t elem) {
    int64_t cap = a->cap ? a->cap * 2 : 4;
    size_t size;
    if (__builtin_mul_overflow((size_t)cap, elem, &size)) gp_panic(NULL, "mémoire insuffisante");
    a->data = a->data ? gp_widen(a->data, (size_t)a->cap * elem, size) : gp_take(size);
    a->cap = cap;
}

// De la place pour `cap` éléments dans un tableau encore vide.
static void gp_array_reserve(gp_array *a, int64_t cap, size_t elem) {
    size_t size;
    if (cap == 0) return;
    if (__builtin_mul_overflow((size_t)cap, elem, &size)) gp_panic(NULL, "mémoire insuffisante");
    a->data = gp_take(size);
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

// Une suite first..last : `left` reçoit le nombre de tours après le premier, qui peut dépasser un int64_t. false s'il n'y
// a aucun tour.
static inline bool gp_range(int64_t first, int64_t last, int64_t step, bool is_exclusive, uint64_t *left, const char *where) {
    if (step == 0) gp_panic(where, "le pas d'une suite ne peut pas être 0");
    if (step > 0 ? first > last : first < last) return false;
    uint64_t gap = step > 0 ? (uint64_t)last - (uint64_t)first : (uint64_t)first - (uint64_t)last;
    if (is_exclusive && gap-- == 0) return false;
    *left = gap / (step > 0 ? (uint64_t)step : -(uint64_t)step);
    return true;
}

// Un tableau des valeurs de cette suite.
static gp_array *gp_array_steps(gp_type *type, int64_t first, int64_t last, int64_t step, bool is_exclusive, const char *where) {
    uint64_t left;
    if (!gp_range(first, last, step, is_exclusive, &left, where)) return gp_array_new(type, 0, sizeof(int64_t));
    if (left >= INT64_MAX) gp_panic(NULL, "mémoire insuffisante");
    gp_array *a = gp_array_new(type, (int64_t)left + 1, sizeof(int64_t));
    int64_t *data = a->data;
    for (int64_t i = 0; i < a->len; i++) data[i] = (int64_t)((uint64_t)first + (uint64_t)step * (uint64_t)i);
    return a;
}

// De même entre deux caractères, sans les codes qui n'en sont pas.
static gp_array *gp_array_letters(gp_type *type, int64_t first, int64_t last, int64_t step, bool is_exclusive, const char *where) {
    uint64_t left;
    if (!gp_range(first, last, step, is_exclusive, &left, where)) return gp_array_new(type, 0, sizeof(uint32_t));
    gp_array *a = gp_array_new(type, (int64_t)left + 1, sizeof(uint32_t));
    uint32_t *data = a->data;
    a->len = 0;
    for (uint64_t i = 0; i <= left; i++) {
        int64_t c = first + step * (int64_t)i;
        if (c < 0xD800 || c >= 0xE000) data[a->len++] = (uint32_t)c;
    }
    return a;
}

// Pour un tableau de taille fixe, dont le code généré connaît la longueur.
static inline void gp_check_bounds(int64_t i, int64_t len, const char *where) {
    if (__builtin_expect((uint64_t)i >= (uint64_t)len, 0)) gp_panic_index(i, len, where);
}

static inline void gp_check_pop(const gp_array *a, const char *where) {
    if (__builtin_expect(a->len == 0, 0)) gp_panic(where, "« pop » sur un tableau vide");
}

static inline int64_t gp_last_index(const gp_array *a, const char *where) {
    if (__builtin_expect(a->len == 0, 0)) gp_panic(where, "« last » sur un tableau vide");
    return a->len - 1;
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

// De la place pour `more` éléments de plus. Double au moins la capacité, comme gp_array_grow.
static void gp_array_widen(gp_array *a, int64_t more, size_t elem) {
    int64_t cap;
    size_t size;
    if (more <= a->cap - a->len) return;
    if (__builtin_add_overflow(a->len, more, &cap)) gp_panic(NULL, "mémoire insuffisante");
    if (cap < 2 * a->cap) cap = 2 * a->cap;
    if (__builtin_mul_overflow((size_t)cap, elem, &size)) gp_panic(NULL, "mémoire insuffisante");
    a->data = a->data ? gp_widen(a->data, (size_t)a->cap * elem, size) : gp_take(size);
    a->cap = cap;
}

// Glisse à la position `at` une copie des éléments de b, qui peut être a lui-même, et renvoie leur nombre. L'appelant retient
// leurs références.
static int64_t gp_array_insert_all(gp_array *a, int64_t at, const gp_array *b, size_t elem, const char *where) {
    if (at < 0 || at > a->len) gp_panic_index(at, a->len, where);
    int64_t n = b->len;
    if (!n) return 0;
    gp_array_widen(a, n, elem);
    char *place = (char *)a->data + (size_t)at * elem;
    size_t size = (size_t)n * elem, end = (size_t)(a->len - at) * elem;
    memmove(place + size, place, end);
    memmove(place, b->data, size); // si b est a, ses n premiers éléments sont encore là
    a->len += n;
    return n;
}

// Les trois suivantes copient les éléments tels quels ; l'appelant retient leurs références.
static gp_array *gp_array_join_all(gp_type *type, const gp_array *const *parts, int64_t count, size_t elem) {
    int64_t len = 0;
    for (int64_t i = 0; i < count; i++) len += parts[i]->len;
    gp_array *a = gp_array_new(type, len, elem);
    char *to = a->data;
    for (int64_t i = 0; i < count; i++) {
        size_t size = (size_t)parts[i]->len * elem;
        if (!size) continue;
        memcpy(to, parts[i]->data, size);
        to += size;
    }
    return a;
}

static gp_array *gp_array_flatten(gp_type *type, const gp_array *lists, size_t elem) {
    return gp_array_join_all(type, lists->data, lists->len, elem);
}

// Pour des tableaux de `size` éléments, rangés sur place.
static gp_array *gp_array_flatten_fixed(gp_type *type, const gp_array *lists, int64_t size, size_t elem) {
    gp_array *a = gp_array_new(type, lists->len * size, elem);
    if (a->len) memcpy(a->data, lists->data, (size_t)a->len * elem);
    return a;
}

// Referme la place i, dont l'appelant a pris la valeur.
static void gp_array_close(gp_array *a, int64_t i, size_t elem) {
    char *at = (char *)a->data + (size_t)i * elem;
    memmove(at, at + elem, (size_t)(a->len - i - 1) * elem);
    a->len--;
}

// --- Temps ----------------------------------------------------------------------

// Des secondes, à partir d'un moment quelconque. Ne recule jamais, même si l'on change l'heure de l'ordinateur.
static double gp_clock(void) {
    struct timespec t;
    clock_gettime(CLOCK_MONOTONIC, &t);
    return (double)t.tv_sec + (double)t.tv_nsec * 1e-9;
}

// Au moins cette durée ; rien si elle est négative ou si c'est « nan ». Au plus une trentaine d'années.
static void gp_sleep(double seconds) {
    fflush(stdout); // ce qui précède la pause doit se voir pendant la pause
    if (!(seconds > 0)) return;
    if (seconds > 1e9) seconds = 1e9;
    struct timespec t = {.tv_sec = (time_t)seconds};
    t.tv_nsec = (long)ceil((seconds - (double)t.tv_sec) * 1e9);
    if (t.tv_nsec > 999999999) t.tv_nsec = 999999999;
    while (nanosleep(&t, &t) && errno == EINTR) {} // un signal ne raccourcit pas la pause
}

// L'heure de l'ordinateur : année, mois, jour, heure, minute, seconde, et jour de la semaine, de 1 (lundi) à 7.
static void gp_now(int64_t *part) {
    struct timespec now;
    struct tm t;
    clock_gettime(CLOCK_REALTIME, &now);
    tzset();
    if (!localtime_r(&now.tv_sec, &t)) gp_panic(NULL, "l'ordinateur ne donne pas l'heure");
    part[0] = (int64_t)t.tm_year + 1900;
    part[1] = t.tm_mon + 1;
    part[2] = t.tm_mday;
    part[3] = t.tm_hour;
    part[4] = t.tm_min;
    part[5] = t.tm_sec;
    part[6] = t.tm_wday ? t.tm_wday : 7;
}

// Vérifie ces année, mois, jour, heure, minute et seconde, et leur ajoute le jour de la semaine, de 1 (lundi) à 7.
static void gp_date(int64_t *part, const char *where) {
    static const char *const name[] = {"l'année", "le mois", "le jour", "l'heure", "la minute", "la seconde"};
    static const int shift[] = {0, 3, 2, 5, 0, 3, 5, 1, 4, 6, 2, 4};
    int64_t last[] = {9999, 12, 31, 23, 59, 59};
    for (int i = 0; i < 6; i++) {
        int64_t year = part[0], month = part[1];
        if (i == 2 && month == 2) last[2] = (year % 4 == 0 && year % 100 != 0) || year % 400 == 0 ? 29 : 28;
        else if (i == 2 && (month == 4 || month == 6 || month == 9 || month == 11)) last[2] = 30;
        if (part[i] >= (i < 3) && part[i] <= last[i]) continue;
        char message[120];
        snprintf(message, sizeof message, "date impossible : %s %lld n'est pas entre %d et %lld", name[i],
                 (long long)part[i], i < 3, (long long)last[i]);
        gp_panic(where, message);
    }
    int64_t y = part[0] - (part[1] < 3);
    part[6] = (y + y / 4 - y / 100 + y / 400 + shift[part[1] - 1] + part[2] + 6) % 7 + 1;
}

// --- Hasard ---------------------------------------------------------------------
// xoshiro256++ : les mêmes tirages partout pour un même gp_seed_random. Sans lui, le système donne le point de départ.
// Ne convient pas pour un mot de passe.

GP_LOCAL uint64_t gp_random_state[4];
GP_LOCAL bool gp_random_ready;

static void gp_seed_random(int64_t seed) {
    uint64_t x = (uint64_t)seed;
    for (int i = 0; i < 4; i++) { // splitmix64 : deux nombres voisins donnent des suites sans rapport
        uint64_t z = x += 0x9E3779B97F4A7C15u;
        z = (z ^ z >> 30) * 0xBF58476D1CE4E5B9u;
        z = (z ^ z >> 27) * 0x94D049BB133111EBu;
        gp_random_state[i] = z ^ z >> 31;
    }
    gp_random_ready = true;
}

static uint64_t gp_random(void) {
    if (__builtin_expect(!gp_random_ready, 0)) {
        int64_t seed;
        if (getentropy(&seed, sizeof seed)) gp_panic(NULL, "le système ne donne pas de nombre au hasard");
        gp_seed_random(seed);
    }
    uint64_t *s = gp_random_state, sum = s[0] + s[3], result = (sum << 23 | sum >> 41) + s[0], t = s[1] << 17;
    s[2] ^= s[0];
    s[3] ^= s[1];
    s[1] ^= s[2];
    s[0] ^= s[3];
    s[2] ^= t;
    s[3] = s[3] << 45 | s[3] >> 19;
    return result;
}

// Un nombre de 0 à `last` compris, tous aussi probables : ce qui dépasse est tiré de nouveau.
static uint64_t gp_random_to(uint64_t last) {
    uint64_t mask = ~(uint64_t)0 >> __builtin_clzll(last | 1), x;
    do x = gp_random() & mask; while (x > last);
    return x;
}

// De 0 compris à 1 non compris.
static double gp_random_double(void) { return (double)(gp_random() >> 11) * 0x1p-53; }

static int64_t gp_random_in(int64_t first, int64_t last, int64_t step, bool is_exclusive, bool is_char, const char *where) {
    uint64_t left;
    if (!gp_range(first, last, step, is_exclusive, &left, where)) gp_panic(where, "« random » sur une suite vide");
    int64_t x;
    do x = (int64_t)((uint64_t)first + (uint64_t)step * gp_random_to(left));
    while (is_char && x >= 0xD800 && x < 0xE000); // pas des caractères
    return x;
}

static int64_t gp_random_index(const gp_array *a, const char *where) {
    if (a->len == 0) gp_panic(where, "« pick » sur un tableau vide");
    return (int64_t)gp_random_to((uint64_t)a->len - 1);
}

static void gp_array_shuffle(gp_array *a, size_t elem) {
    char tmp[elem], *data = a->data;
    for (int64_t i = a->len - 1; i > 0; i--) {
        char *x = data + (size_t)i * elem, *y = data + gp_random_to((uint64_t)i) * elem;
        if (x == y) continue;
        memcpy(tmp, x, elem);
        memcpy(x, y, elem);
        memcpy(y, tmp, elem);
    }
}

// Vide le tableau d'un coup, puis relâche ce qu'il contenait : un destructeur qui le regarde le trouve déjà vide.
static void gp_array_clear(gp_array *a, size_t elem) {
    gp_array *old = gp_array_new(a->head.type, 0, elem);
    old->len = a->len;
    old->cap = a->cap;
    old->data = a->data;
    a->len = a->cap = 0;
    a->data = NULL;
    gp_release(old);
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
// critère n'est calculé qu'une fois par élément. Le tri est stable : à critère égal,
// l'ordre d'origine est conservé. C'est un tri fusion, ou un tri par chiffres pour
// beaucoup de nombres : chaque passage les range selon un octet, du plus faible au
// plus fort, et seuls comptent ceux qui ne sont pas les mêmes partout.

typedef struct {
    union { int64_t i; double d; gp_string *s; } key;
    int64_t at;
} gp_rank;

static void *gp_sort_room(size_t size) {
    void *p = malloc(size ? size : 1);
    if (!p) gp_panic(NULL, "mémoire insuffisante");
    return p;
}
static gp_rank *gp_ranks_new(int64_t n) { return gp_sort_room((size_t)n * sizeof(gp_rank)); }

// Une erreur interrompt le calcul des critères : `n` sont déjà rangés.
static void gp_ranks_drop(gp_rank *r, int64_t n, bool is_text) {
    while (is_text && n-- > 0) gp_release(r[n].key.s);
    free(r);
}

static inline bool gp_less_int(gp_rank a, gp_rank b) { return a.key.i < b.key.i; }

// L'ordre des octets en UTF-8 est aussi celui des codes Unicode.
static inline bool gp_less_text(gp_rank a, gp_rank b) {
    const gp_string *x = a.key.s, *y = b.key.s;
    int c = memcmp(x->data, y->data, (size_t)(x->len < y->len ? x->len : y->len));
    return c ? c < 0 : x->len < y->len;
}

#define GP_DEFINE_SORT(name, type, less)                                            \
static void name(type *a, int64_t n) {                                              \
    enum { RUN = 12 };                                                              \
    for (int64_t lo = 0; lo < n; lo += RUN) {                                       \
        int64_t hi = lo + RUN < n ? lo + RUN : n;                                   \
        for (int64_t i = lo + 1; i < hi; i++) {                                     \
            type x = a[i];                                                          \
            int64_t j = i;                                                          \
            for (; j > lo && less(x, a[j - 1]); j--) a[j] = a[j - 1];               \
            a[j] = x;                                                               \
        }                                                                           \
    }                                                                               \
    if (n <= RUN) return;                                                           \
    type *buffer = gp_sort_room((size_t)n * sizeof *a), *from = a, *to = buffer;    \
    for (int64_t w = RUN; w < n; w *= 2) {                                          \
        for (int64_t lo = 0; lo < n; lo += 2 * w) {                                 \
            int64_t mid = lo + w < n ? lo + w : n, hi = mid + w < n ? mid + w : n;  \
            int64_t i = lo, j = mid, k = lo;                                        \
            if (mid < hi && less(from[mid], from[mid - 1]))                         \
                while (i < mid && j < hi) to[k++] = less(from[j], from[i]) ? from[j++] : from[i++]; \
            memcpy(to + k, from + i, (size_t)(mid - i) * sizeof *a);                \
            memcpy(to + k + (mid - i), from + j, (size_t)(hi - j) * sizeof *a);     \
        }                                                                           \
        type *swap = from;                                                          \
        from = to;                                                                  \
        to = swap;                                                                  \
    }                                                                               \
    if (from != a) memcpy(a, from, (size_t)n * sizeof *a);                          \
    free(buffer);                                                                   \
}

// Les mêmes éléments, triés selon le nombre sans signe `bits`.
#define GP_DEFINE_DIGIT_SORT(name, type, bits)                                      \
static void name(type *a, int64_t n) {                                              \
    uint64_t all = ~(uint64_t)0, any = 0, last = 0;                                 \
    bool is_sorted = true;                                                          \
    for (int64_t i = 0; i < n; i++) {                                               \
        uint64_t k = bits(a[i]);                                                    \
        all &= k;                                                                   \
        any |= k;                                                                   \
        is_sorted &= last <= k;                                                     \
        last = k;                                                                   \
    }                                                                               \
    if (is_sorted) return;                                                          \
    type *buffer = gp_sort_room((size_t)n * sizeof *a), *from = a, *to = buffer;    \
    for (int shift = 0; shift < 64; shift += 8) {                                   \
        if (!((all ^ any) >> shift & 255)) continue;                                \
        int64_t place[256] = {0}, start = 0;                                        \
        for (int64_t i = 0; i < n; i++) place[bits(from[i]) >> shift & 255]++;      \
        for (int d = 0; d < 256; d++) {                                             \
            int64_t count = place[d];                                               \
            place[d] = start;                                                       \
            start += count;                                                         \
        }                                                                           \
        for (int64_t i = 0; i < n; i++) to[place[bits(from[i]) >> shift & 255]++] = from[i]; \
        type *swap = from;                                                          \
        from = to;                                                                  \
        to = swap;                                                                  \
    }                                                                               \
    if (from != a) memcpy(a, from, (size_t)n * sizeof *a);                          \
    free(buffer);                                                                   \
}

enum { GP_MANY = 512 }; // à partir de là, le tri par chiffres est plus rapide

static inline uint64_t gp_int_bits(int64_t v) { return (uint64_t)v ^ (uint64_t)1 << 63; }
static inline uint64_t gp_rank_bits(gp_rank r) { return gp_int_bits(r.key.i); }

// Un nombre à virgule garde sa place parmi les autres si l'on compare ses bits, une fois ceux des négatifs retournés.
static int64_t gp_real_bits(double d) {
    int64_t bits;
    if (d != d) return INT64_MAX; // nan, en dernier
    memcpy(&bits, &d, sizeof bits);
    return bits < 0 ? INT64_MIN - bits : bits; // -0.0 devient 0, comme 0.0
}

static inline bool gp_less_plain(int64_t a, int64_t b) { return a < b; }
GP_DEFINE_SORT(gp_merge_plain, int64_t, gp_less_plain)
GP_DEFINE_DIGIT_SORT(gp_digits_plain, int64_t, gp_int_bits)
GP_DEFINE_SORT(gp_merge_int, gp_rank, gp_less_int)
GP_DEFINE_DIGIT_SORT(gp_digits_int, gp_rank, gp_rank_bits)

static void gp_sort_int(gp_rank *a, int64_t n) {
    if (n < GP_MANY) gp_merge_int(a, n); else gp_digits_int(a, n);
}
static void gp_sort_real(gp_rank *a, int64_t n) { // les critères ne servent plus ensuite
    for (int64_t i = 0; i < n; i++) a[i].key.i = gp_real_bits(a[i].key.d);
    gp_sort_int(a, n);
}

// Le début de chaque texte est lu une seule fois : la plupart des comparaisons s'arrêtent là.
typedef struct { uint64_t start; gp_rank rank; } gp_text_rank;
static inline bool gp_less_start(gp_text_rank a, gp_text_rank b) {
    return a.start != b.start ? a.start < b.start : gp_less_text(a.rank, b.rank);
}
GP_DEFINE_SORT(gp_merge_text, gp_text_rank, gp_less_start)

static void gp_sort_text(gp_rank *a, int64_t n) {
    if (n < 2) return;
    gp_text_rank *t = gp_sort_room((size_t)n * sizeof *t);
    for (int64_t i = 0; i < n; i++) {
        const gp_string *s = a[i].key.s;
        uint64_t start = 0;
        for (int64_t k = 0; k < 8; k++) start = start << 8 | (k < s->len ? (unsigned char)s->data[k] : 0);
        t[i] = (gp_text_rank){start, a[i]};
    }
    gp_merge_text(t, n);
    for (int64_t i = 0; i < n; i++) a[i] = t[i].rank;
    free(t);
}

// Des entiers seuls : rien à ranger ensuite.
static void gp_array_sort_int(gp_array *a) {
    if (a->len < GP_MANY) gp_merge_plain(a->data, a->len); else gp_digits_plain(a->data, a->len);
}

// Range les n éléments selon les paires triées.
static void gp_array_arrange(gp_array *a, const gp_rank *r, int64_t n, size_t elem, const char *where) {
    if (a->len != n) gp_panic(where, "le critère de tri a modifié le tableau");
    if (n < 2) return;
    char *sorted = malloc((size_t)n * elem);
    if (!sorted) gp_panic(NULL, "mémoire insuffisante");
    for (int64_t i = 0; i < n; i++) memcpy(sorted + (size_t)i * elem, (char *)a->data + (size_t)r[i].at * elem, elem);
    memcpy(a->data, sorted, (size_t)n * elem); // sur place : `a` peut désigner un tableau de taille fixe
    free(sorted);
}

// --- Dictionnaires -------------------------------------------------------------------
// Les entrées sont rangées dans l'ordre d'ajout, dans trois tableaux parallèles.
// `index` est une table de hachage (sondage linéaire) qui donne le numéro d'une entrée,
// à côté du résumé de sa clé : une case qui ne convient pas ne fait donc rien lire d'autre.
// Supprimer une entrée la marque seulement ; la place est récupérée au prochain
// agrandissement, sauf si un « for » parcourt le dictionnaire : les entrées
// changeraient de numéro sous ses pieds.
// Comme pour gp_array, le code généré connaît le type des valeurs, et celui des clés si ce sont des struct.

typedef union { int64_t i; gp_string *s; void *o; } gp_key;

typedef struct gp_map {
    gp_obj head;
    int64_t len;       // entrées présentes
    int64_t used;      // entrées présentes ou supprimées
    int64_t first;     // avant elle, toutes sont supprimées : une file d'attente ne les relit pas
    int64_t cap;       // 0 ou une puissance de 2
    int64_t walkers;   // « for » en cours
    uint64_t *index;   // 2 * cap cases : 0 si libre, sinon résumé de la clé (32 bits) et numéro d'entrée + 1
    uint32_t *hashes;  // 0 : entrée supprimée
    gp_key *keys;      // ou un tableau de struct
    size_t key_size;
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

// Résume une struct qui sert de clé, champ par champ.
static inline uint64_t gp_hash_mix(uint64_t h, uint64_t v) {
    h = (h ^ v) * 0x9E3779B97F4A7C15u;
    return h ^ h >> 32;
}
static inline uint32_t gp_hash_end(uint64_t h) { return (uint32_t)h ? (uint32_t)h : 1; }

static gp_map *gp_map_new(gp_type *type) {
    gp_map *m = gp_alloc(sizeof *m, type);
    memset((char *)m + sizeof(gp_obj), 0, sizeof *m - sizeof(gp_obj));
    m->key_size = sizeof(gp_key);
    return m;
}

static void gp_map_clear(gp_map *m) { // comme gp_array_clear
    gp_map *old = gp_map_new(m->head.type);
    size_t start = offsetof(gp_map, len), size = sizeof *m - start;
    memcpy((char *)old + start, (char *)m + start, size);
    memset((char *)m + start, 0, size);
    m->key_size = old->key_size;
    m->walkers = old->walkers; // un « for » en cours s'arrête là
    old->walkers = 0;
    gp_release(old);
}

static inline void gp_map_link(gp_map *m, int64_t entry) {
    uint32_t mask = (uint32_t)(2 * m->cap - 1), p = m->hashes[entry] & mask;
    while (m->index[p]) p = (p + 1) & mask;
    m->index[p] = (uint64_t)m->hashes[entry] << 32 | (uint32_t)(entry + 1);
}

// Supprime l'entrée, dont l'appelant relâche ensuite la clé et la valeur. Sa case reste prise, pour ne pas cacher les suivantes.
static void gp_map_unlink(gp_map *m, int64_t entry) {
    uint32_t mask = (uint32_t)(2 * m->cap - 1), p = m->hashes[entry] & mask;
    while ((uint32_t)m->index[p] != (uint32_t)(entry + 1)) p = (p + 1) & mask;
    m->index[p] = (uint32_t)(entry + 1); // aucune clé n'a 0 pour résumé
    m->hashes[entry] = 0;
    m->len--;
    if (entry == m->first) while (m->first < m->used && !m->hashes[m->first]) m->first++;
}

// Donne au dictionnaire la capacité `cap` et reconstruit son index.
static void gp_map_resize(gp_map *m, int64_t cap, size_t elem) {
    size_t size;
    if (cap > INT32_MAX || __builtin_mul_overflow((size_t)cap, elem, &size)) gp_panic(NULL, "dictionnaire trop grand");
    if (cap != m->cap) {
        m->hashes = realloc(m->hashes, (size_t)cap * sizeof *m->hashes);
        m->keys = realloc(m->keys, (size_t)cap * m->key_size);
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
        char *values = m->values, *keys = (char *)m->keys;
        int64_t n = 0;
        for (int64_t i = 0; i < m->used; i++) {
            if (!m->hashes[i]) continue;
            if (n != i) {
                m->hashes[n] = m->hashes[i];
                memcpy(keys + (size_t)n * m->key_size, keys + (size_t)i * m->key_size, m->key_size);
                memcpy(values + (size_t)n * elem, values + (size_t)i * elem, elem);
            }
            n++;
        }
        m->used = n;
        m->first = 0;
    }
    gp_map_resize(m, !m->cap ? 8 : m->used > m->cap / 2 ? m->cap * 2 : m->cap, elem);
}

// Numéro de l'entrée, -1 si la clé est absente. `text` est toujours une constante :
// le compilateur C produit donc une version par sorte de clé.
static inline int64_t gp_map_search(const gp_map *m, gp_key k, uint32_t h, bool text) {
    if (!m->len) return -1;
    uint32_t mask = (uint32_t)(2 * m->cap - 1);
    for (uint32_t p = h & mask; m->index[p]; p = (p + 1) & mask) {
        int64_t e = (int64_t)(uint32_t)m->index[p] - 1;
        if (m->index[p] >> 32 == h && (text ? gp_string_eq(m->keys[e].s, k.s) : m->keys[e].i == k.i)) return e;
    }
    return -1;
}

// De même pour une struct, que `same` compare.
static inline __attribute__((always_inline)) int64_t gp_map_search_struct(const gp_map *m, const void *k, uint32_t h,
                                                                         bool (*same)(const void *, const void *)) {
    if (!m->len) return -1;
    uint32_t mask = (uint32_t)(2 * m->cap - 1);
    for (uint32_t p = h & mask; m->index[p]; p = (p + 1) & mask) {
        int64_t e = (int64_t)(uint32_t)m->index[p] - 1;
        if (m->index[p] >> 32 == h && same((const char *)m->keys + (size_t)e * m->key_size, k)) return e;
    }
    return -1;
}

static int64_t gp_map_find_text(const gp_map *m, gp_string *k) {
    return m->len ? gp_map_search(m, (gp_key){.s = k}, gp_hash_text(k), true) : -1;
}
static inline int64_t gp_map_find_int(const gp_map *m, int64_t k) {
    return gp_map_search(m, (gp_key){.i = k}, gp_hash_int(k), false);
}

// Ajoute une entrée, dont l'appelant range ensuite la clé. Sa valeur est à zéro.
static int64_t gp_map_enter(gp_map *m, uint32_t h, size_t elem) {
    if (m->used == m->cap) gp_map_grow(m, elem);
    int64_t e = m->used++;
    m->len++;
    m->hashes[e] = h;
    memset((char *)m->values + (size_t)e * elem, 0, elem);
    gp_map_link(m, e);
    return e;
}

static inline int64_t gp_map_add(gp_map *m, gp_key k, uint32_t h, size_t elem) {
    int64_t e = gp_map_enter(m, h, elem);
    m->keys[e] = k;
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

// Un objet se retrouve par son adresse : c'est lui, et non un autre qui lui ressemble.
static inline uint32_t gp_hash_object(const void *o) { return gp_hash_end(gp_hash_mix(0, (uint64_t)o)); }
static inline int64_t gp_map_find_object(const gp_map *m, void *k) {
    return gp_map_search(m, (gp_key){.o = k}, gp_hash_object(k), false);
}
static inline int64_t gp_map_slot_object(gp_map *m, void *k, size_t elem) {
    uint32_t h = gp_hash_object(k);
    int64_t e = gp_map_search(m, (gp_key){.o = k}, h, false);
    if (e >= 0) return e;
    gp_retain(k);
    return gp_map_add(m, (gp_key){.o = k}, h, elem);
}

// Copie les entrées telles quelles ; l'appelant retient leurs références.
static gp_map *gp_map_clone(const gp_map *m, size_t elem) {
    gp_map *c = gp_map_new(m->head.type);
    c->key_size = m->key_size;
    if (!m->len) return c;
    int64_t cap = 8;
    while (cap < m->len) cap *= 2;
    gp_map_resize(c, cap, elem);
    for (int64_t i = 0; i < m->used; i++) {
        if (!m->hashes[i]) continue;
        int64_t e = c->used++;
        c->hashes[e] = m->hashes[i];
        memcpy((char *)c->keys + (size_t)e * c->key_size, (const char *)m->keys + (size_t)i * m->key_size, m->key_size);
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

#ifdef GP_TASKS
// --- Recopier un objet --------------------------------------------------------------------
// Une tâche ne partage rien avec les autres : ce qu'elle reçoit est recopié, avec tout ce que cela contient. Deux références
// vers un même objet mènent ensuite à une même copie, même si cet objet se contient. Les originaux ne changent jamais, pas
// même leurs compteurs : plusieurs tâches peuvent recopier le même en même temps, si son propriétaire attend.

typedef void *__attribute__((may_alias)) gp_slot;

typedef struct gp_copier {
    gp_obj **from, **to;    // les objets que l'on pourrait retrouver, et leurs copies
    size_t count, cap;
    gp_obj **todo;          // les copies dont les références mènent encore aux originaux
    size_t todo_len, todo_cap;
    gp_slot **weak;         // où sont rangées les références faibles de ces copies
    size_t weak_len, weak_cap;
    bool is_lost;           // une adresse du C n'a pas pu être recopiée : voir gp_copy_nothing
} gp_copier;

static void *gp_more(void *data, size_t len, size_t *cap, size_t elem) { // de la place pour un élément de plus
    if (len < *cap) return data;
    *cap = *cap ? *cap * 2 : 64;
    data = realloc(data, *cap * elem);
    if (!data) gp_panic(NULL, "mémoire insuffisante");
    return data;
}

static size_t gp_copy_place(const gp_copier *c, const gp_obj *o) { // la place de cet objet dans la table, ou celle où le mettre
    size_t i = (size_t)((uintptr_t)o * 0x9E3779B97F4A7C15u >> 32) & (c->cap - 1);
    while (c->from[i] && c->from[i] != o) i = (i + 1) & (c->cap - 1);
    return i;
}

static void gp_copy_widen(gp_copier *c) {
    gp_copier old = *c;
    c->cap = old.cap ? old.cap * 4 : 64;
    c->from = calloc(c->cap, sizeof *c->from);
    c->to = malloc(c->cap * sizeof *c->to);
    if (!c->from || !c->to) gp_panic(NULL, "mémoire insuffisante");
    for (size_t i = 0; i < old.cap; i++) {
        if (!old.from[i]) continue;
        size_t place = gp_copy_place(c, old.from[i]);
        c->from[place] = old.from[i];
        c->to[place] = old.to[i];
    }
    free(old.from);
    free(old.to);
}

// La copie de cet objet, avec une référence de plus. Ce qu'elle contient attend gp_copy_end : une longue liste chaînée ne
// remplit donc pas la pile.
static void *gp_copy_object(gp_copier *c, void *object) {
    gp_obj *o = object;
    if (!o || o->rc & GP_IMMORTAL) return o;
    bool is_shared = o->rc != 1 || o->weak >= 2 * GP_WEAK; // sinon, on ne le retrouvera pas
    size_t place = 0;
    if (is_shared) {
        if (c->count * 2 >= c->cap) gp_copy_widen(c);
        place = gp_copy_place(c, o);
        if (c->from[place]) {
            gp_retain(c->to[place]);
            return c->to[place];
        }
    }
    size_t size = o->type == &gp_type_string ? sizeof(gp_string) + (size_t)((gp_string *)o)->len + 1 : o->type->size;
    gp_obj *copy = gp_alloc(size, o->type);
    memcpy(copy + 1, o + 1, size - sizeof *o);
    if (is_shared) {
        c->from[place] = o;
        c->to[place] = copy;
        c->count++;
    }
    if (o->type->remap) {
        c->todo = gp_more(c->todo, c->todo_len, &c->todo_cap, sizeof *c->todo);
        c->todo[c->todo_len++] = copy;
    }
    return copy;
}

// Une référence faible, rangée dans une copie : elle mène à la copie de son objet, s'il y en a une, et sinon à rien.
static void gp_copy_weak(gp_copier *c, void *slot) {
    c->weak = gp_more(c->weak, c->weak_len, &c->weak_cap, sizeof *c->weak);
    c->weak[c->weak_len++] = slot;
}

// Une adresse du C : cet objet reste à la tâche qui l'a créé.
static void *gp_copy_nothing(gp_copier *c, const void *address) {
    if (address) c->is_lost = true;
    return NULL;
}

static void gp_copy_end(gp_copier *c) {
    while (c->todo_len) {
        gp_obj *o = c->todo[--c->todo_len];
        o->type->remap(c, o);
    }
    for (size_t i = 0; i < c->weak_len; i++) {
        gp_obj *o = *c->weak[i];
        size_t place = o && c->cap ? gp_copy_place(c, o) : 0;
        *c->weak[i] = o && c->cap && c->from[place] ? c->to[place] : NULL;
        gp_weak_retain(*c->weak[i]);
    }
    free(c->from);
    free(c->to);
    free(c->todo);
    free(c->weak);
}

static void *gp_twin(void *object) {
    gp_copier c = {0};
    void *copy = gp_copy_object(&c, object);
    gp_copy_end(&c);
    return copy;
}

static void *gp_copy_data(const void *data, size_t used, size_t size) {
    if (!size) return NULL;
    void *copy = malloc(size);
    if (!copy) gp_panic(NULL, "mémoire insuffisante");
    if (used) memcpy(copy, data, used);
    return copy;
}

// Un tableau ou un dictionnaire que l'on vient de recopier, mais dont le contenu est encore celui de l'original.
static void gp_array_detach(gp_array *a, size_t elem) {
    size_t size = (size_t)a->len * elem;
    a->data = gp_copy_data(a->data, size, size);
    a->cap = a->len;
}
static void gp_map_detach(gp_map *m, size_t elem) {
    size_t cap = (size_t)m->cap, used = (size_t)m->used;
    m->walkers = 0;
    m->index = gp_copy_data(m->index, 2 * cap * sizeof *m->index, 2 * cap * sizeof *m->index);
    m->hashes = gp_copy_data(m->hashes, used * sizeof *m->hashes, cap * sizeof *m->hashes);
    m->keys = gp_copy_data(m->keys, used * m->key_size, cap * m->key_size);
    m->values = gp_copy_data(m->values, used * elem, cap * elem);
}
#endif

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

// Remplace x par `by`, de gauche à droite, partout ou seulement la première fois.
static gp_string *gp_string_replace(gp_string *s, const gp_string *x, const gp_string *by, bool first, const char *where) {
    if (x->len == 0) gp_panic(where, first ? "« replaceFirst » cherche un texte vide" : "« replace » cherche un texte vide");
    int64_t count = 0, added, size;
    for (int64_t at = gp_string_find(s, x, 0); at >= 0; at = first ? -1 : gp_string_find(s, x, at + x->len)) count++;
    if (count == 0) {
        gp_retain(s);
        return s;
    }
    if (__builtin_mul_overflow(count, by->len - x->len, &added) || __builtin_add_overflow(s->len, added, &size)
        || size > INT64_MAX / 2) gp_panic(NULL, "mémoire insuffisante");
    gp_string *r = gp_string_new(size);
    char *out = r->data;
    int64_t from = 0;
    while (count-- > 0) {
        int64_t at = gp_string_find(s, x, from);
        memcpy(out, s->data + from, (size_t)(at - from));
        memcpy(out + (at - from), by->data, (size_t)by->len);
        out += at - from + by->len;
        from = at + x->len;
    }
    memcpy(out, s->data + from, (size_t)(s->len - from));
    return r;
}

// --- Affichage et saisie --------------------------------------------------------------------------

// Deux tâches peuvent afficher en même temps : chaque texte sort d'un seul morceau, avec sa fin de ligne.
static inline void gp_begin_text(FILE *f) {
#ifdef GP_TASKS
    flockfile(f);
#endif
}
static inline void gp_end_text(FILE *f) {
#ifdef GP_TASKS
    funlockfile(f);
#endif
}

static void gp_print(const gp_string *s) {
    gp_begin_text(stdout);
    fwrite(s->data, 1, (size_t)s->len, stdout);
#ifdef GP_TEST
    if (s->len) gp_in_line = s->data[s->len - 1] != '\n';
#endif
    gp_end_text(stdout);
}

static void gp_println(const gp_string *s) { // NULL : seulement la fin de ligne
    gp_begin_text(stdout);
    if (s) gp_print(s);
    putchar('\n');
#ifdef GP_TEST
    gp_in_line = false;
#endif
    gp_end_text(stdout);
}

// Sortie d'erreur. Ce qui a déjà été affiché passe avant, pour que l'écran garde l'ordre du programme.
static void gp_eprint(const gp_string *s) {
    fflush(stdout);
    fwrite(s->data, 1, (size_t)s->len, stderr);
}

static void gp_eprintln(const gp_string *s) {
    fflush(stdout);
    gp_begin_text(stderr);
    if (s) fwrite(s->data, 1, (size_t)s->len, stderr);
    fputc('\n', stderr);
    gp_end_text(stderr);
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

// --- Octets ---
// Un octet est un int de 0 à 255, dans un tableau ordinaire.

__attribute__((noreturn, cold, noinline))
static void gp_panic_byte(int64_t v, int64_t i, const char *where) {
    char message[120];
    snprintf(message, sizeof message, "%lld n'est pas un octet (place %lld) : il faut un nombre de 0 à 255", (long long)v, (long long)i);
    gp_panic(where, message);
}

static void gp_check_bytes(const gp_array *a, int64_t from, int64_t to, const char *where) {
    const int64_t *data = a->data;
    uint64_t all = 0;
    for (int64_t i = from; i < to; i++) all |= (uint64_t)data[i];
    if (__builtin_expect(all > 255, 0)) for (int64_t i = from;; i++) if ((uint64_t)data[i] > 255) gp_panic_byte(data[i], i, where);
}

static inline void gp_check_width(int64_t size, const char *where) {
    if (__builtin_expect(size >= 1 && size <= 8, 1)) return;
    char message[80];
    snprintf(message, sizeof message, "un nombre occupe de 1 à 8 octets, pas %lld", (long long)size);
    gp_panic(where, message);
}

__attribute__((noreturn, cold, noinline))
static void gp_panic_short(int64_t at, int64_t size, int64_t len, const char *where) {
    char message[120];
    snprintf(message, sizeof message, "pas de nombre de %lld octet%s à la place %lld : le tableau en a %lld",
             (long long)size, size > 1 ? "s" : "", (long long)at, (long long)len);
    gp_panic(where, message);
}

// Le nombre fait de `size` octets à partir de `at`. `little` : le plus faible d'abord.
static inline int64_t gp_bytes_int(const gp_array *a, int64_t at, int64_t size, bool little, const char *where) {
    gp_check_width(size, where);
    if (__builtin_expect(at < 0 || at > a->len - size, 0)) gp_panic_short(at, size, a->len, where);
    const int64_t *data = (const int64_t *)a->data + at;
    uint64_t v = 0, all = 0;
    for (int64_t i = 0; i < size; i++) {
        uint64_t b = (uint64_t)data[little ? size - 1 - i : i];
        all |= b;
        v = v << 8 | b;
    }
    if (__builtin_expect(all > 255, 0)) gp_check_bytes(a, at, at + size, where);
    return (int64_t)v;
}

// Ajoute ce nombre, qui doit tenir sur `size` octets, avec ou sans signe.
static inline void gp_bytes_push(gp_array *a, int64_t v, int64_t size, bool little, const char *where) {
    gp_check_width(size, where);
    if (size < 8 && __builtin_expect(v < 0 ? v < -(INT64_C(1) << (8 * size - 1)) : v >> 8 * size != 0, 0)) {
        char message[80];
        snprintf(message, sizeof message, "%lld ne tient pas sur %lld octet%s", (long long)v, (long long)size, size > 1 ? "s" : "");
        gp_panic(where, message);
    }
    for (int64_t i = 0; i < size; i++) {
        if (a->len == a->cap) gp_array_grow(a, sizeof(int64_t));
        ((int64_t *)a->data)[a->len++] = v >> 8 * (little ? i : size - 1 - i) & 255;
    }
}

// Un nombre à virgule, tel que le processeur le range : 8 octets pour un double, 4 pour un float.
static inline void gp_check_double_width(int64_t size, const char *where) {
    if (__builtin_expect(size == 4 || size == 8, 1)) return;
    char message[80];
    snprintf(message, sizeof message, "un « double » occupe 4 ou 8 octets, pas %lld", (long long)size);
    gp_panic(where, message);
}
static inline double gp_bytes_double(const gp_array *a, int64_t at, int64_t size, bool little, const char *where) {
    gp_check_double_width(size, where);
    int64_t bits = gp_bytes_int(a, at, size, little, where);
    double d;
    float f;
    uint32_t half = (uint32_t)bits;
    memcpy(&d, &bits, sizeof d);
    memcpy(&f, &half, sizeof f);
    return size == 8 ? d : f;
}
static inline void gp_bytes_push_double(gp_array *a, double v, int64_t size, bool little, const char *where) {
    gp_check_double_width(size, where);
    int64_t bits;
    uint32_t half;
    float f = (float)v;
    if (size == 4 && isinf(f) && !isinf(v)) {
        char message[80];
        snprintf(message, sizeof message, "%g ne tient pas sur 4 octets", v);
        gp_panic(where, message);
    }
    memcpy(&bits, &v, sizeof bits);
    memcpy(&half, &f, sizeof half);
    gp_bytes_push(a, size == 8 ? bits : half, size, little, where);
}

// Le texte que forment ces octets ; NULL s'ils ne sont pas de l'UTF-8.
static gp_string *gp_bytes_text(const gp_array *a, const char *where) {
    gp_check_bytes(a, 0, a->len, where);
    gp_string *s = gp_string_new(a->len);
    for (int64_t i = 0; i < a->len; i++) s->data[i] = (char)((const int64_t *)a->data)[i];
    int64_t chars = 0;
    for (int64_t i = 0; i < a->len; chars++) {
        int k = gp_utf8_check(s->data + i, a->len - i);
        if (!k) {
            gp_release(s);
            return NULL;
        }
        i += k;
    }
    s->chars = chars;
    return s;
}

static gp_array *gp_string_bytes(const gp_string *s, gp_type *type) {
    gp_array *a = gp_array_new(type, s->len, sizeof(int64_t));
    for (int64_t i = 0; i < s->len; i++) ((int64_t *)a->data)[i] = (unsigned char)s->data[i];
    return a;
}

// Les caractères d'un texte, un par un.
static gp_array *gp_string_letters(gp_string *s, gp_type *type) {
    gp_array *a = gp_array_new(type, gp_string_length(s), sizeof(uint32_t));
    uint32_t *to = a->data;
    for (int64_t i = 0; i < s->len;) *to++ = gp_utf8_next(s->data, &i);
    return a;
}

// Une ligne de n octets, sans sa fin de ligne, qui peut être celle de Windows.
static gp_string *gp_string_from_line(const char *data, int64_t n) {
    if (n && data[n - 1] == '\n') n--;
    if (n && data[n - 1] == '\r') n--;
    return gp_string_from_bytes(data, n);
}

// Lit une ligne ; NULL quand il n'y a plus rien à lire.
GP_LOCAL char *gp_line;
GP_LOCAL size_t gp_line_cap;
static void gp_forget_line(void) {
    free(gp_line);
    gp_line = NULL;
    gp_line_cap = 0;
}
static gp_string *gp_read_line(void) {
    fflush(stdout); // le message d'invite doit être visible avant d'attendre
    gp_clean_later(gp_forget_line);
    ssize_t n = getline(&gp_line, &gp_line_cap, stdin);
    return n < 0 ? NULL : gp_string_from_line(gp_line, n);
}

// Lit exactement `size` octets ; NULL si l'entrée se termine avant. La place grandit avec ce qui arrive : une taille
// annoncée à tort ne réserve rien.
static gp_string *gp_read_input(int64_t size, const char *where) {
    if (size < 0) gp_panic(where, "« readInput » ne peut pas lire un nombre négatif d'octets");
    fflush(stdout);
    size_t wanted = (size_t)size, n = 0, cap = 0;
    char *data = NULL;
    while (n < wanted) {
        if (n == cap) {
            cap = cap ? cap * 2 : 4096;
            if (cap > wanted) cap = wanted;
            char *bigger = realloc(data, cap);
            if (!bigger) gp_panic(where, "mémoire insuffisante");
            data = bigger;
        }
        size_t got = fread(data + n, 1, cap - n, stdin);
        if (got == 0) break;
        n += got;
    }
    gp_string *s = n < wanted ? NULL : gp_string_from_bytes(data, size);
    free(data);
    return s;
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

// Contenu d'un fichier de texte, à libérer ; NULL en cas d'échec. *text commence après la
// marque invisible que certains logiciels Windows placent au début.
static char *gp_read_text(const gp_string *path, const char **text, int64_t *len) {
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
    char *data = gp_read_text(path, &text, &len);
    if (!data) return NULL;
    gp_string *s = gp_string_from_bytes(text, len);
    free(data);
    return s;
}

static gp_array *gp_read_lines(const gp_string *path, gp_type *type) {
    const char *text;
    int64_t len;
    char *data = gp_read_text(path, &text, &len);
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

// `count` octets de ce fichier au plus, à partir de la place `from` ; NULL s'il est illisible. Un int par octet.
static gp_array *gp_read_bytes(const gp_string *path, int64_t from, int64_t count, gp_type *type, const char *where) {
    if (from < 0) gp_panic(where, "« readBytes » ne peut pas commencer avant le début du fichier");
    if (count < 0) gp_panic(where, "« readBytes » ne peut pas lire un nombre négatif d'octets");
    FILE *f = gp_open(path, "rb");
    if (!f) return NULL;
    unsigned char part[16384];
    setvbuf(f, NULL, _IONBF, 0); // chaque lecture demande déjà un grand morceau
    struct stat st; // la taille n'est qu'une indication, comme dans gp_read_text
    bool known = fstat(fileno(f), &st) == 0;
    if (known && S_ISDIR(st.st_mode)) { // un dossier s'ouvre, mais ne se lit pas
        fclose(f);
        return NULL;
    }
    int64_t left = known && st.st_size > from ? st.st_size - from : 0;
    if (from && fseeko(f, from, SEEK_SET)) // un tube ne sait pas sauter : on lit sans rien garder
        for (size_t got; from && (got = fread(part, 1, from < (int64_t)sizeof part ? (size_t)from : sizeof part, f)) > 0;) from -= (int64_t)got;
    gp_array *a = gp_array_new(type, 0, sizeof(int64_t));
    gp_array_reserve(a, left < count ? left : count, sizeof(int64_t));
    for (size_t got; (got = fread(part, 1, count < (int64_t)sizeof part ? (size_t)count : sizeof part, f)) > 0;) {
        while (a->cap - a->len < (int64_t)got) gp_array_grow(a, sizeof(int64_t));
        for (size_t i = 0; i < got; i++) ((int64_t *)a->data)[a->len + (int64_t)i] = part[i];
        a->len += (int64_t)got;
        count -= (int64_t)got;
    }
    bool failed = ferror(f) != 0;
    fclose(f);
    if (!failed) return a;
    gp_release(a);
    return NULL;
}

static bool gp_write_bytes(const gp_string *path, const gp_array *a, const char *mode, const char *where) {
    gp_check_bytes(a, 0, a->len, where); // avant de toucher au fichier
    FILE *f = gp_open(path, mode);
    if (!f) return false;
    unsigned char part[16384];
    bool written = true;
    for (int64_t i = 0; i < a->len && written;) {
        size_t n = 0;
        while (n < sizeof part && i < a->len) part[n++] = (unsigned char)((int64_t *)a->data)[i++];
        written = fwrite(part, 1, n, f) == n;
    }
    return fclose(f) == 0 && written;
}

static gp_opt_int gp_file_size(const gp_string *path) {
    struct stat st;
    char *name = gp_c_text(path);
    bool exists = name && stat(name, &st) == 0 && !S_ISDIR(st.st_mode);
    free(name);
    return exists ? (gp_opt_int){true, st.st_size} : (gp_opt_int){0};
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

static bool gp_folder_exists(const gp_string *path) {
    struct stat st;
    char *name = gp_c_text(path);
    bool exists = name && stat(name, &st) == 0 && S_ISDIR(st.st_mode);
    free(name);
    return exists;
}

// Permet de lancer ce fichier à tous ceux qui peuvent le lire.
static bool gp_make_executable(const gp_string *path) {
    struct stat st;
    char *name = gp_c_text(path);
    bool is_done = name && stat(name, &st) == 0 && S_ISREG(st.st_mode) && chmod(name, (st.st_mode & 07777) | (st.st_mode & 0444) >> 2) == 0;
    free(name);
    return is_done;
}

// Crée ce dossier et ceux qui manquent au-dessus ; vrai aussi s'il existe déjà.
static bool gp_create_folder(const gp_string *path) {
    char *name = gp_c_text(path);
    if (!name) return false;
    for (char *p = name; *p; p++) {
        if (*p != '/' || p == name) continue;
        *p = 0;
        mkdir(name, 0777); // un échec se verra au dossier suivant
        *p = '/';
    }
    struct stat st;
    bool exists = mkdir(name, 0777) == 0 || (stat(name, &st) == 0 && S_ISDIR(st.st_mode));
    free(name);
    return exists;
}

static int gp_compare_names(const void *a, const void *b) {
    gp_rank x = {.key.s = *(gp_string *const *)a}, y = {.key.s = *(gp_string *const *)b};
    return gp_less_text(x, y) ? -1 : gp_less_text(y, x);
}

// Les noms de ce que contient un dossier, dans l'ordre de sort() ; NULL s'il est illisible.
static gp_array *gp_list_folder(const gp_string *path, gp_type *type) {
    char *name = gp_c_text(path);
    DIR *folder = name ? opendir(name) : NULL;
    free(name);
    if (!folder) return NULL;
    gp_array *a = gp_array_new(type, 0, sizeof(gp_string *));
    struct dirent *entry;
    while (errno = 0, (entry = readdir(folder))) {
        if (!strcmp(entry->d_name, ".") || !strcmp(entry->d_name, "..")) continue;
        if (a->len == a->cap) gp_array_grow(a, sizeof(gp_string *));
        ((gp_string **)a->data)[a->len++] = gp_string_from_bytes(entry->d_name, (int64_t)strlen(entry->d_name));
    }
    bool failed = errno != 0;
    closedir(folder);
    if (failed) {
        gp_release(a);
        return NULL;
    }
    if (a->len > 1) qsort(a->data, (size_t)a->len, sizeof(gp_string *), gp_compare_names);
    return a;
}

// Copie octet par octet, avec les mêmes droits. O_EXCL : jamais par-dessus un autre fichier, même créé entre-temps.
// Avec les mêmes droits et la même date : c'est parfois tout ce qui dit de quand est un fichier.
static bool gp_copy(const char *from, const char *to) {
    struct stat st;
    if (stat(from, &st) != 0 || S_ISDIR(st.st_mode)) return false;
    int in = open(from, O_RDONLY | O_CLOEXEC);
    if (in < 0) return false;
    int out = open(to, O_WRONLY | O_CREAT | O_EXCL | O_CLOEXEC, st.st_mode & 0777);
    if (out < 0) {
        close(in);
        return false;
    }
    char part[65536];
    ssize_t n;
    bool copied = true;
    while (copied && (n = read(in, part, sizeof part)) != 0) {
        if (n < 0) copied = errno == EINTR;
        for (ssize_t done = 0, w; copied && done < n; done += w > 0 ? w : 0) {
            w = write(out, part + done, (size_t)(n - done));
            copied = w >= 0 || errno == EINTR;
        }
    }
    if (copied) futimens(out, (struct timespec[]){st.st_atim, st.st_mtim});
    close(in);
    copied = close(out) == 0 && copied;
    if (!copied) unlink(to); // il est à nous, et incomplet
    return copied;
}

// Déplace un fichier, jamais un dossier. link échoue si la destination existe, alors que rename l'écraserait.
static bool gp_move(const char *from, const char *to) {
    struct stat st;
    if (lstat(from, &st) != 0 || S_ISDIR(st.st_mode)) return false;
    bool added = linkat(AT_FDCWD, from, AT_FDCWD, to, 0) == 0;
    if (!added && errno == EXDEV) added = gp_copy(from, to); // vers un autre disque
    else if (!added && errno != EEXIST && lstat(to, &st) != 0) return rename(from, to) == 0; // clé USB : link y est inconnu
    if (added && unlink(from) != 0) {
        unlink(to);
        return false;
    }
    return added;
}

// Met un fichier à la place d'un autre, d'un seul coup : à aucun moment il ne manque, même si l'ordinateur s'éteint.
static bool gp_replace(const char *from, const char *to) {
    struct stat st;
    if (lstat(from, &st) != 0 || S_ISDIR(st.st_mode)) return false;
    int file = open(from, O_RDONLY | O_CLOEXEC); // ce qu'il contient doit être sur le disque avant qu'il ne prenne la place de l'autre
    if (file >= 0) {
        fsync(file);
        close(file);
    }
    return rename(from, to) == 0;
}

static bool gp_transfer(const gp_string *from, const gp_string *to, bool (*action)(const char *, const char *)) {
    char *a = gp_c_text(from), *b = gp_c_text(to);
    bool done = a && b && action(a, b);
    free(a);
    free(b);
    return done;
}

static gp_string *gp_get_env(const gp_string *name) {
    char *text = gp_c_text(name);
    const char *value = text ? getenv(text) : NULL;
    free(text);
    return value ? gp_string_from_bytes(value, (int64_t)strlen(value)) : NULL;
}

// Le chemin depuis la racine, sans « .. » ni lien : deux chemins d'un même fichier n'en font plus qu'un.
static gp_string *gp_full_path(const gp_string *path) {
    char *name = gp_c_text(path), *full = name ? realpath(name, NULL) : NULL;
    gp_string *s = full ? gp_string_from_bytes(full, (int64_t)strlen(full)) : NULL;
    free(full);
    free(name);
    return s;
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
    static struct sigaction old[3];
    static int running;             // plusieurs tâches peuvent en lancer un : la dernière remet tout en place
    sigset_t restored;
    sigemptyset(&restored);
    gp_enter_common();
    for (int i = 0; i < 3; i++) {
        struct sigaction now = {.sa_handler = signals[i] == SIGCHLD ? SIG_DFL : SIG_IGN};
        if (!running) sigaction(signals[i], &now, &old[i]);
        if (old[i].sa_handler != SIG_IGN) sigaddset(&restored, signals[i]);
    }
    running++;
    gp_leave_common();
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
    gp_enter_common();
    running--;
    for (int i = 0; i < 3 && !running; i++) sigaction(signals[i], &old[i], NULL);
    gp_leave_common();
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

__attribute__((noreturn, cold, noinline))
static void gp_panic_shift(int64_t n, const char *where) {
    char message[80];
    snprintf(message, sizeof message, "décalage d'un nombre négatif de bits (%lld)", (long long)n);
    gp_panic(where, message);
}
// Décaler de 64 bits ou plus fait sortir tous les bits.
static inline void gp_check_shift(int64_t n, const char *where) {
    if (__builtin_expect(n < 0, 0)) gp_panic_shift(n, where);
}
static inline int64_t gp_shift_left(int64_t a, int64_t n, const char *where) {
    gp_check_shift(n, where);
    return n > 63 ? 0 : (int64_t)((uint64_t)a << n);
}
static inline int64_t gp_shift_right(int64_t a, int64_t n, const char *where) { // les bits libérés prennent celui du signe
    gp_check_shift(n, where);
    return a >> (n > 63 ? 63 : n);
}
static inline int64_t gp_shift_zero(int64_t a, int64_t n, const char *where) { // ils valent 0
    gp_check_shift(n, where);
    return n > 63 ? 0 : (int64_t)((uint64_t)a >> n);
}

static inline gp_opt_int gp_lowest_bit(int64_t a) {
    if (!a) return (gp_opt_int){0};
    return (gp_opt_int){true, __builtin_ctzll((uint64_t)a)};
}

// Les 64 bits de cet entier, en base 2 (un bit par chiffre) ou 16 (quatre), complétés par des 0 jusqu'à `width` chiffres.
static gp_string *gp_int_digits(int64_t a, int bits, int64_t width) {
    uint64_t v = (uint64_t)a;
    int64_t size = v ? (64 - __builtin_clzll(v) + bits - 1) / bits : 1;
    if (size < width) size = width;
    if (size > INT64_MAX / 8) gp_panic(NULL, "mémoire insuffisante");
    gp_string *r = gp_string_new(size);
    for (int64_t i = size; i-- > 0; v >>= bits) r->data[i] = "0123456789abcdef"[v & ((1u << bits) - 1)];
    r->chars = size;
    return r;
}

// Réel vers entier : tronque vers zéro ; hors limites, sature ; nan donne 0.
static inline int64_t gp_to_int(double v) {
    if (v >= 9223372036854775808.0) return INT64_MAX;
    if (v < -9223372036854775808.0) return INT64_MIN;
    return isnan(v) ? 0 : (int64_t)v;
}

// --- Fonctions de calcul ----------------------------------------------------------------------

// Celles de la bibliothèque C, sous un autre nom : GCC calculerait sinon lui-même sin(0.5) d'avance, avec parfois un
// dernier chiffre différent de celui que donne sin(x) quand x vaut 0.5.
#define GP_MATH(name) extern double gp_##name(double) __asm__(#name) __attribute__((const));
GP_MATH(sin) GP_MATH(cos) GP_MATH(tan) GP_MATH(asin) GP_MATH(acos) GP_MATH(atan) GP_MATH(exp) GP_MATH(log) GP_MATH(log10)
extern double gp_atan2(double, double) __asm__("atan2") __attribute__((const));
extern double gp_pow(double, double) __asm__("pow") __attribute__((const));

static inline int64_t gp_abs(int64_t x) { return x < 0 ? -x : x; }

static int64_t gp_pow_int(int64_t x, int64_t n, const char *where) {
    if (n < 0) {
        char message[80];
        snprintf(message, sizeof message, "exposant négatif (%lld) dans un « pow » de deux int", (long long)n);
        gp_panic(where, message);
    }
    int64_t result = 1;
    for (; n; n >>= 1) {
        if (n & 1) result *= x;
        x *= x;
    }
    return result;
}

// Le plus petit et le plus grand. Entre deux réels : nan s'il y en a un, et -0.0 est plus petit que 0.0. L'ordre des
// arguments ne compte donc jamais.
static inline int64_t gp_min_int(int64_t a, int64_t b) { return a < b ? a : b; }
static inline int64_t gp_max_int(int64_t a, int64_t b) { return a > b ? a : b; }
static inline double gp_min_double(double a, double b) { return a != a || a < b || (a == b && signbit(a)) ? a : b; }
static inline double gp_max_double(double a, double b) { return a != a || a > b || (a == b && signbit(b)) ? a : b; }
static inline float gp_min_float(float a, float b) { return (float)gp_min_double(a, b); }
static inline float gp_max_float(float a, float b) { return (float)gp_max_double(a, b); }

#define GP_DEFINE_NUMBERS(kind, type)                                                                                  \
    static type gp_array_sum_##kind(const gp_array *a) {                                                               \
        type sum = 0;                                                                                                  \
        for (int64_t i = 0; i < a->len; i++) sum += ((type *)a->data)[i];                                              \
        return sum;                                                                                                    \
    }                                                                                                                  \
    static gp_opt_##kind gp_array_min_##kind(const gp_array *a) {                                                      \
        if (a->len == 0) return (gp_opt_##kind){0};                                                                    \
        type x = *(type *)a->data;                                                                                     \
        for (int64_t i = 1; i < a->len; i++) x = gp_min_##kind(x, ((type *)a->data)[i]);                               \
        return (gp_opt_##kind){true, x};                                                                               \
    }                                                                                                                  \
    static gp_opt_##kind gp_array_max_##kind(const gp_array *a) {                                                      \
        if (a->len == 0) return (gp_opt_##kind){0};                                                                    \
        type x = *(type *)a->data;                                                                                     \
        for (int64_t i = 1; i < a->len; i++) x = gp_max_##kind(x, ((type *)a->data)[i]);                               \
        return (gp_opt_##kind){true, x};                                                                               \
    }

GP_DEFINE_NUMBERS(int, int64_t)
GP_DEFINE_NUMBERS(float, float)
GP_DEFINE_NUMBERS(double, double)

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

// --- Tests ----------------------------------------------------------------------
#ifdef GP_TEST
// Le texte d'une des deux valeurs comparées, ou NULL s'il n'y a rien à montrer.
static void gp_show_side(const gp_test *test, const char *label, const gp_text *value) {
    if (!value) return;
    printf("%s    %s : ", test->file ? "  " : "", label);
    fwrite(value->data, 1, (size_t)value->len, stdout);
    putchar('\n');
}

// Une condition fausse.
__attribute__((noreturn, cold, noinline))
static void gp_check_failed(const char *where, const char *source, const gp_text *left, const gp_text *right) {
    gp_stopping();
    const gp_test *test = gp_current_test;
    gp_show_test(test, false);
    gp_explain(test, where, source);
    if (!gp_thrown) { // afficher ces valeurs a pu lancer une erreur
        gp_show_side(test, "à gauche", left);
        gp_show_side(test, "à droite", right);
    }
    gp_stop(101);
}

static void gp_run_test(const gp_test *test); // écrite avec le programme

static int gp_run_tests(const gp_test *tests, int n) {
    int failed = 0;
    for (int i = 0; i < n; i++) {
        const gp_test *test = &tests[i];
        if (test->file && (i == 0 || strcmp(test->file, tests[i - 1].file))) printf("%s\n", test->file);
        fflush(stdout); // sinon, le test l'afficherait aussi
        pid_t pid = fork();
        if (pid < 0) gp_panic(NULL, "impossible de lancer un test : trop de programmes en cours ?");
        if (pid == 0) {
            gp_current_test = test;
            gp_run_test(test);
            gp_show_test(test, true);
            exit(0);
        }
        int status = -1;
        while (waitpid(pid, &status, 0) < 0 && errno == EINTR) {}
        if (WIFEXITED(status) && WEXITSTATUS(status) == 0) continue;
        failed++;
        if (WIFEXITED(status) && WEXITSTATUS(status) == 101) continue; // il a déjà dit pourquoi
        gp_show_test(test, false);
        char reason[64];
        int signal = WIFSIGNALED(status) ? WTERMSIG(status) : 0;
        snprintf(reason, sizeof reason, "arrêt brutal (%s %d)", signal ? "signal" : "code", signal ? signal : WEXITSTATUS(status));
        gp_explain(test, NULL, signal == SIGSEGV ? "accès interdit à la mémoire (récursion infinie, ou tableaux de taille "
            "fixe trop grands ?)" : signal == SIGKILL ? "arrêté par le système (mémoire insuffisante ?)" : reason);
    }
    int passed = n - failed;
    printf("%d test%s réussi%s", passed, passed > 1 ? "s" : "", passed > 1 ? "s" : "");
    if (failed) printf(", %d échec%s", failed, failed > 1 ? "s" : "");
    printf("\n");
    return failed > 0;
}
#endif
