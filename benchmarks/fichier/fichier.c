#include <stdio.h>
#include <stdlib.h>
#include <string.h>

// Le nombre de lettres : un octet 10xxxxxx continue la précédente.
static int lettres(const char *s) {
    int n = 0;
    for (; *s; s++) n += (*s & 0xC0) != 0x80;
    return n;
}

int main(int n, char **args) {
    FILE *f = fopen(args[1], "r");
    char *ligne = NULL;
    size_t place = 0;
    long total = 0, longs = 0;
    while (getline(&ligne, &place, f) > 0) {
        char *nom = strtok(ligne, ";");
        total += atol(strtok(NULL, ";"));
        if (lettres(nom) > 8) longs++;
    }
    printf("%ld %ld\n", total, longs);
    free(ligne);
    fclose(f);
}
