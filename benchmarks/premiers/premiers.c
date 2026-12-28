#include <stdbool.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

int main(void) {
    long n = 20000000, compte = 0;
    bool *premier = malloc(n + 1);
    memset(premier, true, n + 1);
    for (long i = 2; i <= n; i++) {
        if (premier[i]) {
            compte++;
            for (long j = i * i; j <= n; j += i) premier[j] = false;
        }
    }
    printf("%ld\n", compte);
    free(premier);
}
