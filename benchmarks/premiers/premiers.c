#include <inttypes.h>
#include <stdbool.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

int main(void) {
    int64_t n = 20000000, compte = 0;       // sous Windows, un long n'a que 32 bits
    bool *premier = malloc(n + 1);
    memset(premier, true, n + 1);
    for (int64_t i = 2; i <= n; i++) {
        if (premier[i]) {
            compte++;
            for (int64_t j = i * i; j <= n; j += i) premier[j] = false;
        }
    }
    printf("%" PRId64 "\n", compte);
    free(premier);
}
