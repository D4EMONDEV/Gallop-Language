// Affichage des étapes intermédiaires : jetons et arbre syntaxique.
// compiler/tokens.gp, tree.gp et types.gp affichent la même chose, ce que vérifie tests/compiler.py.
#ifndef GALLOP_DUMP_H
#define GALLOP_DUMP_H

#include "ast.h"
#include "lexer.h"

// Un jeton par ligne : ligne:colonne+longueur description
void print_tokens(const Source *src, TokenList toks);

// Un nœud par ligne, sous celui qui le contient : description ligne:colonne+longueur
// L'arbre doit sortir du parser, sans être passé par sema.
void print_tree(const Source *src, const Program *prog, const Module *module);

// Ce que sema a établi. Pour chaque fichier, les noms qu'il peut utiliser ; puis chaque déclaration et
// son contenu : types, variables et méthodes désignées, conversions ajoutées.
void print_types(const Program *prog);

#endif
