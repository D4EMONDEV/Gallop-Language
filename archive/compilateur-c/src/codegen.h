// Génération de code : AST annoté -> C.
#ifndef GALLOP_CODEGEN_H
#define GALLOP_CODEGEN_H

#include "ast.h"

typedef struct {
    bool debug;      // émet des #line pour déboguer directement le source .gp
    bool leak_check; // signale à la fin les objets jamais libérés
} CodegenOptions;

void codegen(const Program *prog, CodegenOptions opts, Buf *out);

#endif
