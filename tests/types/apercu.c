// Ce que tests/types/apercu.gp utilise du C.
#include <stdlib.h>
static void parcours(int64_t (*f)(int64_t), div_t *t) { (void)f; (void)t; }
