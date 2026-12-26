#include "outils/trois.h"
enum { DEPART = 10 };
typedef struct { int cote; } Forme;
typedef struct { int cote; } Interne;
static const Interne INTERNE = {55};
static int nombre = DEPART;
static int suivant(void) { return nombre++; }
static Forme agrandir(Forme f) { return (Forme){f.cote * TROIS}; }
