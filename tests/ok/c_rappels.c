// Ce que tests/ok/c_rappels.gp utilise du C.
#include <string.h>
typedef struct { const char *nom; int n; } Fiche;
static const char *garde(const char *s, void (*f)(void)) { f(); return s; }
static long somme(const int64_t *t, int n, void (*f)(void)) { long r = t[0]; f(); while (n--) r += t[n]; return r; }
static int taille(Fiche a, void (*f)(void)) { f(); return strlen(a.nom); }
static int adresse(const Fiche *a, void (*f)(void)) { f(); return strlen(a->nom); }
