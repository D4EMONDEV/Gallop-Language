#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>

typedef struct {
    const char *nom;
    int64_t score;
} Joueur;

static int par_valeur(const void *a, const void *b) {
    int64_t x = *(const int64_t *)a, y = *(const int64_t *)b;
    return (x > y) - (x < y);
}

static int par_score(const void *a, const void *b) {
    int64_t x = (*(Joueur *const *)a)->score, y = (*(Joueur *const *)b)->score;
    return (x > y) - (x < y);
}

int main(void) {
    int64_t x = 42;
    int64_t *nombres = malloc(3000000 * sizeof *nombres);
    for (int i = 0; i < 3000000; i++) {
        x = x * 16807 % 2147483647;
        nombres[i] = x;
    }
    qsort(nombres, 3000000, sizeof *nombres, par_valeur);
    Joueur **joueurs = malloc(500000 * sizeof *joueurs);
    for (int i = 0; i < 500000; i++) {
        x = x * 16807 % 2147483647;
        joueurs[i] = malloc(sizeof **joueurs);
        *joueurs[i] = (Joueur){"j", x % 100000};
    }
    qsort(joueurs, 500000, sizeof *joueurs, par_score);
    printf("%ld %ld %ld\n", nombres[0], nombres[1500000], joueurs[250000]->score);
}
