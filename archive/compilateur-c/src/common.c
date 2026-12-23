#include "common.h"

#include <limits.h>
#include <stdarg.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <unistd.h>

// --- Arène -----------------------------------------------------------------

typedef struct Block {
    struct Block *next;
    size_t used, cap;
    _Alignas(max_align_t) char data[];
} Block;

static Block *arena;

void *arena_alloc(size_t size) {
    size = (size + 15) & ~(size_t)15;
    if (!arena || arena->cap - arena->used < size) {
        size_t cap = size > 64 * 1024 ? size : 64 * 1024;
        Block *b = calloc(1, sizeof(Block) + cap);
        if (!b) fatal("mémoire insuffisante");
        b->cap = cap;
        b->next = arena;
        arena = b;
    }
    void *p = arena->data + arena->used;
    arena->used += size;
    return p;
}

void arena_free_all(void) {
    while (arena) {
        Block *next = arena->next;
        free(arena);
        arena = next;
    }
}

char *arena_strndup(const char *s, size_t n) {
    char *p = arena_alloc(n + 1);
    memcpy(p, s, n);
    return p;
}

char *arena_printf(const char *fmt, ...) {
    va_list ap, ap2;
    va_start(ap, fmt);
    va_copy(ap2, ap);
    int n = vsnprintf(NULL, 0, fmt, ap);
    va_end(ap);
    char *p = arena_alloc((size_t)n + 1);
    vsnprintf(p, (size_t)n + 1, fmt, ap2);
    va_end(ap2);
    return p;
}

void *vec_grow(void *data, int len, int *cap, size_t elem) {
    if (*cap > INT_MAX / 2) fatal("programme trop volumineux");
    int ncap = *cap ? *cap * 2 : 8;
    void *p = arena_alloc((size_t)ncap * elem);
    if (len) memcpy(p, data, (size_t)len * elem);
    *cap = ncap;
    return p;
}

// --- Tampon de texte -----------------------------------------------------------

static void buf_reserve(Buf *b, size_t extra) {
    if (b->cap - b->len > extra) return;
    size_t cap = b->cap ? b->cap : 256;
    while (cap - b->len <= extra) cap *= 2;
    char *p = realloc(b->data, cap);
    if (!p) fatal("mémoire insuffisante");
    b->data = p;
    b->cap = cap;
}

void buf_write(Buf *b, const char *s, size_t n) {
    buf_reserve(b, n);
    if (n) memcpy(b->data + b->len, s, n);
    b->len += n;
    b->data[b->len] = '\0';
}

void buf_puts(Buf *b, const char *s) { buf_write(b, s, strlen(s)); }

static void buf_vprintf(Buf *b, const char *fmt, va_list ap) {
    va_list ap2;
    va_copy(ap2, ap);
    int n = vsnprintf(NULL, 0, fmt, ap2);
    va_end(ap2);
    buf_reserve(b, (size_t)n);
    vsnprintf(b->data + b->len, (size_t)n + 1, fmt, ap);
    b->len += (size_t)n;
}

void buf_printf(Buf *b, const char *fmt, ...) {
    va_list ap;
    va_start(ap, fmt);
    buf_vprintf(b, fmt, ap);
    va_end(ap);
}

void buf_free(Buf *b) {
    free(b->data);
    *b = (Buf){0};
}

const char *double_text(double v) {
    char *text;
    int digits = 0;
    do text = arena_printf("%.*e", digits, v);
    while (strtod(text, NULL) != v && ++digits < 17);
    int exp = atoi(strchr(text, 'e') + 1);
    return exp < -5 || exp >= 16 ? text : arena_printf("%.*f", digits - exp > 1 ? digits - exp : 1, v);
}

// --- Sources -----------------------------------------------------------------------

bool file_exists(const char *path) {
    struct stat st;
    return stat(path, &st) == 0 && !S_ISDIR(st.st_mode);
}

Source *source_load(const char *path, const char **problem) {
    *problem = arena_printf(file_exists(path) ? "impossible de lire « %s » (droits d'accès ?)"
                                              : "fichier introuvable : « %s »", path);
    FILE *f = fopen(path, "rb");
    if (!f) return NULL;
    Buf b = {0};
    char chunk[8192];
    size_t n;
    while ((n = fread(chunk, 1, sizeof chunk, f)) > 0) buf_write(&b, chunk, n);
    bool failed = ferror(f) != 0; // un dossier s'ouvre, mais ne se lit pas
    if (b.len > INT_MAX / 2) *problem = arena_printf("fichier trop volumineux : « %s »", path);
    fclose(f);
    if (failed || b.len > INT_MAX / 2) {
        buf_free(&b);
        return NULL;
    }
    // Marque invisible que certains logiciels Windows placent au début d'un fichier.
    size_t mark = b.len >= 3 && !memcmp(b.data, "\xEF\xBB\xBF", 3) ? 3 : 0;
    Source *s = NEW(Source);
    s->path = arena_strndup(path, strlen(path));
    s->text = arena_strndup(b.data ? b.data + mark : "", b.len - mark);
    s->len = (int)(b.len - mark);
    buf_free(&b);
    return s;
}

Span span_join(Span a, Span b) {
    int end = b.pos + b.len;
    return (Span){a.src, a.pos, end > a.pos ? end - a.pos : a.len};
}

int span_line(Span s) {
    int line = 1;
    for (int i = 0; i < s.pos; i++)
        if (s.src->text[i] == '\n') line++;
    return line;
}

// --- Diagnostics ---------------------------------------------------------------------

enum { MAX_ERRORS = 20 };
static int error_count;

int diag_error_count(void) { return error_count; }

static void diag_print(Span at, const char *label, const char *color, const char *fmt,
                       va_list ap) {
    static int tty = -1;
    if (tty < 0) tty = isatty(STDERR_FILENO) && !getenv("NO_COLOR");
    const char *on = tty ? color : "", *bold = tty ? "\033[1m" : "", *off = tty ? "\033[0m" : "";

    const char *text = at.src->text;
    int start = at.pos;
    while (start > 0 && text[start - 1] != '\n') start--;
    int end = at.pos;
    while (end < at.src->len && text[end] != '\n' && text[end] != '\r') end++;

    int col = 1; // en caractères, pas en octets
    for (int i = start; i < at.pos; i++)
        if (((unsigned char)text[i] & 0xC0) != 0x80) col++;

    fprintf(stderr, "%s%s%s%s: ", bold, on, label, off);
    fputs(bold, stderr);
    vfprintf(stderr, fmt, ap);
    fprintf(stderr, "%s\n", off);

    int line = span_line(at);
    int width = snprintf(NULL, 0, "%d", line);
    fprintf(stderr, "%*s--> %s:%d:%d\n", width + 1, "", at.src->path, line, col);
    fprintf(stderr, " %d | ", line);
    fwrite(text + start, 1, (size_t)(end - start), stderr); // la ligne peut contenir des octets nuls
    fputc('\n', stderr);
    fprintf(stderr, " %*s | ", width, "");
    for (int i = start; i < at.pos; i++) {
        if (text[i] == '\t') fputc('\t', stderr);
        else if (((unsigned char)text[i] & 0xC0) != 0x80) fputc(' ', stderr);
    }
    fputs(on, stderr);
    int stop = at.pos + at.len < end ? at.pos + at.len : end;
    fputc('^', stderr);
    for (int i = at.pos + 1; i < stop; i++)
        if (((unsigned char)text[i] & 0xC0) != 0x80) fputc('~', stderr);
    fprintf(stderr, "%s\n", off);
}

void diag_error(Span at, const char *fmt, ...) {
    va_list ap;
    va_start(ap, fmt);
    diag_print(at, "erreur", "\033[31m", fmt, ap);
    va_end(ap);
    if (++error_count >= MAX_ERRORS) fatal("trop d'erreurs, arrêt de la compilation");
}

void diag_warning(Span at, const char *fmt, ...) {
    va_list ap;
    va_start(ap, fmt);
    diag_print(at, "attention", "\033[33m", fmt, ap);
    va_end(ap);
}

void diag_note(Span at, const char *fmt, ...) {
    va_list ap;
    va_start(ap, fmt);
    diag_print(at, "note", "\033[36m", fmt, ap);
    va_end(ap);
}

void fatal(const char *fmt, ...) {
    va_list ap;
    va_start(ap, fmt);
    fputs("gallop: ", stderr);
    vfprintf(stderr, fmt, ap);
    fputc('\n', stderr);
    va_end(ap);
    arena_free_all();
    exit(1);
}
