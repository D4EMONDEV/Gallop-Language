// La partie en C de compresse.gp.
#include <stdlib.h>
#include <string.h>
#include <zlib.h>

typedef struct {
    Bytef *octets;   // le texte compressé
    uLongf taille;
    char *texte;     // le texte retrouvé, gardé ici : Gallop en fait une copie, mais ne le libère pas
    uLongf longueur;
} Paquet;

static void paquet_libere(Paquet *p) {
    free(p->octets);
    free(p->texte);
    free(p);
}

static Paquet *paquet_cree(const char *texte, int niveau) {
    Paquet *p = calloc(1, sizeof *p);
    if (!p) return NULL;
    p->longueur = strlen(texte);
    p->taille = compressBound(p->longueur);
    p->octets = malloc(p->taille);
    if (p->octets && compress2(p->octets, &p->taille, (const Bytef *)texte, p->longueur, niveau) == Z_OK) return p;
    paquet_libere(p);
    return NULL;
}

static uLong paquet_taille(const Paquet *p) { return p->taille; }

static const char *paquet_texte(Paquet *p) {
    uLongf place = p->longueur + 1;
    if (!p->texte) p->texte = calloc(1, place);
    if (!p->texte || uncompress((Bytef *)p->texte, &place, p->octets, p->taille) != Z_OK) return NULL;
    return p->texte;
}
