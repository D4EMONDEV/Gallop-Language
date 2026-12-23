// Analyse sémantique : résolution des noms, typage, surcharge, sûreté des null.
#ifndef GALLOP_SEMA_H
#define GALLOP_SEMA_H

#include "ast.h"

extern Type ty_error, ty_void, ty_null, ty_bool, ty_char, ty_int, ty_float, ty_double, ty_string, ty_untyped,
            ty_lambda;

// Vérifie et annote le programme. Les erreurs passent par diag_error.
void analyze(Program *prog);

// Retire le « ? » éventuel : T? donne T, T donne T.
Type *underlying(Type *t);

// Vrai si une valeur de ce type contient des références à compter.
bool type_has_refs(const Type *t);

// Nom du type tel qu'il s'écrit en Gallop.
const char *type_name(const Type *t);

#endif
