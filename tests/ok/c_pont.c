// Ce que tests/ok/c_pont.gp utilise du C.
#include <stdlib.h>
#include <string.h>
#include <stdio.h>
typedef struct { double x, y; } Point;
typedef struct { const char *nom; int age; Point ou; long notes[3]; bool ok; char lettre; int cache; } Fiche;
typedef struct { int x, y; } Case;
static Case voisine(Case c) { c.x++; return c; }
typedef struct { const char *nom[2]; Case points[2]; struct Pile *piles[2]; } Trajet;
static Trajet retour(Trajet t) {
    Trajet r = {{t.nom[1], t.nom[0]}, {t.points[1], t.points[0]}, {0}};
    return r;
}
typedef struct Pile { int n; int64_t t[100]; } Pile;
enum { ROUGE = 7, VERT };
static const Point ORIGINE = {1, 2};
#define TITRE "Pont é"
static Pile *pile_new(int n) { if (n < 0) return NULL; Pile *p = calloc(1, sizeof *p); return p; }
// Range deux piles dans les cases données, et retire celle qui y était.
static int pile_ouvre(Pile **t) { int avant = t[0] != NULL; t[0] = pile_new(0); t[1] = NULL; return avant; }
static void pile_push(Pile *p, int64_t v) { p->t[p->n++] = v; }
static int64_t pile_pop(Pile *p) { return p->t[--p->n]; }
static void pile_free(const Pile *p) { printf("[libre]\n"); fflush(stdout); free((void *)p); }
static const Pile *pile_same(const Pile *p) { return p; }
static Point milieu(Point a, Point b) { return (Point){(a.x + b.x) / 2, (a.y + b.y) / 2}; }
static double norme(const Point *p) { return p ? p->x + p->y : -1; }
static Point *loin(int n) { static Point p = {9, 8}; return n ? &p : NULL; }
static Fiche vieillir(Fiche f) { f.age++; f.notes[2] = f.cache; f.ok = !f.ok; f.lettre++; f.ou.x *= 2; if (f.age > 50) f.nom = NULL; return f; }
static int64_t somme(const int64_t *t, int64_t n) { int64_t s = 0; for (int64_t i = 0; i < n; i++) s += t[i]; return s; }
static void doubler(double *t, int64_t n) { for (int64_t i = 0; i < n; i++) t[i] *= 2; }
static void bouger(Point *t, int64_t n) { for (int64_t i = 0; i < n; i++) t[i].x += i + 1; }
static void renommer(Fiche *t, int64_t n) { for (int64_t i = 0; i < n; i++) if (i % 2) t[i].nom = "impair"; }
static void retourner(Fiche *t, int64_t n) { for (int64_t i = 0; i < n / 2; i++) { Fiche f = t[i]; t[i] = t[n - 1 - i]; t[n - 1 - i] = f; } }
static Fiche *aine(Fiche *t, int64_t n) { Fiche *r = NULL; for (int64_t i = 0; i < n; i++) if (!r || t[i].age > r->age) r = &t[i]; return r; }
static const char *premier_nom(Fiche *a, Fiche *b) { const char *nom = a[0].nom; a[0].nom = b[0].nom; b[0].nom = nom; return nom; }
static void pendant(Fiche *t, void (*f)(void)) { f(); t[0].age = (int)strlen(t[0].nom); }
static void chaque(int64_t n, void (*f)(int64_t)) { for (int64_t i = 0; i < n; i++) f(i); }
static int64_t plier(int64_t n, int64_t (*f)(int64_t, int64_t)) { int64_t r = 0; for (int64_t i = 0; i < n; i++) r = f(r, i); return r; }
static void dire(void (*f)(const char *, Pile *, Point, const char *)) { Pile p = {0}; if (f) f("coucou", &p, (Point){3, 4}, NULL); else puts("rien"); fflush(stdout); }
static bool tester(bool (*f)(Point *)) { Point p = {5, 6}; return f(&p) && !f(NULL); }
static const char *peut(int n) { return n ? "oui \xff" : NULL; }
typedef struct { char nom[6]; const char *lien; Pile *pile; } Etat;
static Etat etat(Etat e) { if (e.nom[0] == 'p') memset(e.nom, 'z', 6); return e; }
static int64_t rappelle(int64_t (*f)(int64_t)) { return f(1) + f(2); }
static int code(int c) { return c == 0 ? -1 : c == 1 ? 0xD800 : 0x1F600; }
static void inverser(bool *t, int64_t n) { for (int64_t i = 0; i < n; i++) t[i] = !t[i]; }
static void majuscules(uint32_t *t, int64_t n) { for (int64_t i = 0; i < n; i++) t[i] -= 32; }
static char lettre(char c) { return c + 1; }
#define MAX(a, b) ((a) > (b) ? (a) : (b)) // une macro s'appelle comme une fonction
static float moitie(float x) { return x / 2; }
