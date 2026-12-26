#include <stdlib.h>
typedef struct Poignee { int v; } Poignee;
static int ouvertes = 0;
static Poignee *ouvre(int v) { Poignee *p = malloc(sizeof *p); p->v = v; ouvertes++; return p; }
static int valeur(Poignee *p) { return p->v; }
static void ferme(Poignee *p) { ouvertes--; free(p); }
static int reste(void) { return ouvertes; }
static int applique(long (*f)(long), int n) { return f(n); }
