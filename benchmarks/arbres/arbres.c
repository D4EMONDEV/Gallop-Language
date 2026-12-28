#include <stdio.h>
#include <stdlib.h>

typedef struct Noeud {
    struct Noeud *gauche, *droite;
} Noeud;

Noeud *arbre(int hauteur) {
    Noeud *n = malloc(sizeof *n);
    n->gauche = hauteur == 0 ? NULL : arbre(hauteur - 1);
    n->droite = hauteur == 0 ? NULL : arbre(hauteur - 1);
    return n;
}

long compte(Noeud *n) {
    long total = 1;
    if (n->gauche) total += compte(n->gauche);
    if (n->droite) total += compte(n->droite);
    return total;
}

void libere(Noeud *n) {
    if (n->gauche) libere(n->gauche);
    if (n->droite) libere(n->droite);
    free(n);
}

int main(void) {
    long total = 0;
    for (int i = 0; i < 40; i++) {
        Noeud *a = arbre(17);
        total += compte(a);
        libere(a);
    }
    printf("%ld\n", total);
}
