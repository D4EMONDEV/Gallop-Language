// Ce que tests/ok/c_signes.gp utilise du C : des entiers de 32 bits dans des struct, reçus et donnés dans les deux sens.
#include <stdint.h>
typedef struct { double x; int32_t n; } Mesure;
typedef struct { Mesure m; } Boite;
typedef struct { Boite b; } Caisse;
typedef struct { int64_t grand; int16_t petit; } Court;
static Mesure appelle(Mesure (*f)(Boite, int64_t, float, Caisse), int32_t n) { return f((Boite){{392.0, n}}, 5, 1.5f, (Caisse){{{-436.0, n + 1}}}); }
static Mesure melange(Mesure (*f)(Boite, Court, Caisse), int32_t n) { return f((Boite){{0.5, n}}, (Court){n, (int16_t)n}, (Caisse){{{2.0, n / 2}}}); }
static Mesure rend(Boite b, Court c, Caisse k) { return (Mesure){b.m.x + k.b.m.x, b.m.n / 2 + c.petit + k.b.m.n / 2}; }
