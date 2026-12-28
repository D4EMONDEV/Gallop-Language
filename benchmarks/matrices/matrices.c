#include <stdio.h>
#include <stdlib.h>

double **remplit(long n, long k) {
    double **m = malloc(n * sizeof *m);
    for (long i = 0; i < n; i++) {
        m[i] = malloc(n * sizeof *m[i]);
        for (long j = 0; j < n; j++) m[i][j] = (i * k + j) % 10;
    }
    return m;
}

int main(void) {
    long n = 500;
    double **a = remplit(n, 3), **b = remplit(n, 7), **c = remplit(n, 0);
    for (long i = 0; i < n; i++) {
        for (long j = 0; j < n; j++) {
            double somme = 0;
            for (long k = 0; k < n; k++) somme += a[i][k] * b[k][j];
            c[i][j] = somme;
        }
    }
    double total = 0;
    for (long i = 0; i < n; i++) total += c[i][i];
    printf("%ld\n", (long)total);
}
