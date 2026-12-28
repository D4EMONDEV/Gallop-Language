// Le C n'a pas de dictionnaire : en voici un, le plus simple qui aille vite.
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>

typedef struct {
    int64_t cle, n;     // n vaut 0 si la place est libre
} Place;

static Place *places;
static size_t taille = 16, nombre;

static size_t melange(int64_t cle) {
    uint64_t x = cle;
    x ^= x >> 32;
    x *= 0x9E3779B97F4A7C15u;
    return x ^ x >> 32;
}

static Place *cherche(Place *places, size_t taille, int64_t cle) {
    size_t i = melange(cle) & (taille - 1);
    while (places[i].n && places[i].cle != cle) i = (i + 1) & (taille - 1);
    return &places[i];
}

static void grandit(void) {
    Place *neuves = calloc(taille * 2, sizeof *neuves);
    for (size_t i = 0; i < taille; i++) {
        if (places[i].n) *cherche(neuves, taille * 2, places[i].cle) = places[i];
    }
    free(places);
    places = neuves;
    taille *= 2;
}

int main(void) {
    places = calloc(taille, sizeof *places);
    int64_t x = 42;
    for (int i = 0; i < 5000000; i++) {
        x = x * 16807 % 2147483647;
        int64_t cle = x % 1000003;
        Place *p = cherche(places, taille, cle);
        if (!p->n) {
            if (++nombre * 2 > taille) {
                grandit();
                p = cherche(places, taille, cle);
            }
            p->cle = cle;
        }
        p->n++;
    }
    int64_t total = 0;
    for (size_t i = 0; i < taille; i++) {
        if (places[i].n) total += places[i].cle * places[i].n % 7;
    }
    printf("%zu %ld\n", nombre, total);
    free(places);
}
