// Analyse syntaxique : jetons -> AST (descente récursive).
#ifndef GALLOP_PARSER_H
#define GALLOP_PARSER_H

#include "ast.h"
#include "lexer.h"

// Ajoute à `prog` les déclarations d'un fichier, et à `module` ses imports.
void parse(TokenList tokens, Program *prog, Module *module);

#endif
