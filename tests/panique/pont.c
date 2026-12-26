typedef struct Truc Truc;
typedef struct { const char *nom; } Etat;
#define RIEN ((const char *)0)
static void appelle(void (*f)(Truc *)) { f(0); }
static Etat casse(void) { return (Etat){0}; }
