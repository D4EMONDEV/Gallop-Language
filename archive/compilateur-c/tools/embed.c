// Transforme un fichier en tableau C, pour l'intégrer au compilateur.
#include <stdio.h>

int main(int argc, char **argv) {
    FILE *f = argc == 3 ? fopen(argv[1], "rb") : NULL;
    if (!f) {
        fprintf(stderr, "usage : embed FICHIER NOM\n");
        return 1;
    }
    printf("static const char %s[] = {", argv[2]);
    int c, n = 0;
    while ((c = fgetc(f)) != EOF) printf("%s%d,", n++ % 24 ? "" : "\n", (signed char)c);
    printf("\n0};\n");
    fclose(f);
    return 0;
}
