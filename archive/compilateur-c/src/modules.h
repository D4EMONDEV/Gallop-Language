// Chargement d'un programme : le fichier donné à gallop, et tous ceux qu'il importe.
#ifndef GALLOP_MODULES_H
#define GALLOP_MODULES_H

#include "ast.h"

// Lit et analyse les fichiers du programme. Les erreurs passent par diag_error.
Program *load_program(Source *main_file);

#endif
