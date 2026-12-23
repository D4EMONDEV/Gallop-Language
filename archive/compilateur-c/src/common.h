// Outils partagés par toutes les phases du compilateur :
// arène mémoire, tableaux dynamiques, tampon de texte, diagnostics.
#ifndef GALLOP_COMMON_H
#define GALLOP_COMMON_H

#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>

#define GALLOP_VERSION "0.1.0"

#define PRINTF_LIKE(f, a) __attribute__((format(printf, f, a)))

// --- Arène -----------------------------------------------------------------
// Le compilateur est un processus court : tout est alloué dans une arène et
// libéré d'un seul coup à la fin. La mémoire rendue est mise à zéro.
void *arena_alloc(size_t size);
void arena_free_all(void);
char *arena_strndup(const char *s, size_t n);
char *arena_printf(const char *fmt, ...) PRINTF_LIKE(1, 2);

#define NEW(T) ((T *)arena_alloc(sizeof(T)))

// --- Tableaux dynamiques -----------------------------------------------------
#define VEC(T) struct { T *data; int len, cap; }

#define vec_push(v, x)                                                         \
    do {                                                                       \
        if ((v)->len == (v)->cap)                                              \
            (v)->data = vec_grow((v)->data, (v)->len, &(v)->cap,               \
                                 sizeof *(v)->data);                           \
        (v)->data[(v)->len++] = (x);                                           \
    } while (0)

void *vec_grow(void *data, int len, int *cap, size_t elem);

// --- Tampon de texte -----------------------------------------------------------
typedef struct {
    char *data;
    size_t len, cap;
} Buf;

void buf_write(Buf *b, const char *s, size_t n);
void buf_puts(Buf *b, const char *s);
void buf_printf(Buf *b, const char *fmt, ...) PRINTF_LIKE(2, 3);
void buf_free(Buf *b);

// Comme println : l'écriture la plus courte qui redonne le même nombre.
const char *double_text(double v);

// --- Sources et diagnostics ------------------------------------------------------
typedef struct {
    const char *path;
    const char *text; // terminé par '\0'
    int len;
} Source;

// Portion de fichier source, en octets.
typedef struct {
    const Source *src;
    int pos, len;
} Span;

bool file_exists(const char *path); // false pour un dossier
Source *source_load(const char *path, const char **problem); // NULL en cas d'échec, décrit dans *problem
Span span_join(Span a, Span b);
int span_line(Span s);

void diag_error(Span at, const char *fmt, ...) PRINTF_LIKE(2, 3);
void diag_warning(Span at, const char *fmt, ...) PRINTF_LIKE(2, 3);
void diag_note(Span at, const char *fmt, ...) PRINTF_LIKE(2, 3);
int diag_error_count(void);

// Erreur sans position dans le source (option invalide, fichier absent...).
void fatal(const char *fmt, ...) PRINTF_LIKE(1, 2) __attribute__((noreturn));

#endif
