#include "lexer.h"

#include <math.h>
#include <stdlib.h>
#include <string.h>

typedef struct {
    const Source *src;
    int pos;
    VEC(Token) toks;
    // Une entrée par ${ ouvert : nombre d'accolades { encore ouvertes dedans.
    VEC(int) interp;
} Lexer;

static const struct { const char *text; TokenKind kind; } keywords[] = {
#define X(name, text) {text, TOK_##name},
    KEYWORDS(X)
#undef X
#define X(text) {text, TOK_RESERVED},
    RESERVED(X)
#undef X
};

static const struct { const char *text; TokenKind kind; } punctuation[] = {
#define X(name, text) {text, TOK_##name},
    PUNCTUATION(X)
#undef X
};

const char *token_name(TokenKind kind) {
    switch (kind) {
    case TOK_EOF: return "fin du fichier";
    case TOK_IDENT: return "un nom";
    case TOK_INT: case TOK_FLOAT: return "un nombre";
    case TOK_CHAR: return "un caractère";
    case TOK_STR_BEGIN: return "une chaîne";
    case TOK_STR_TEXT: case TOK_STR_END: return "la fin de la chaîne";
    case TOK_INTERP_BEGIN: return "« ${ »";
    case TOK_INTERP_END: return "« } »";
    case TOK_RESERVED: return "un mot réservé";
#define X(name, text) case TOK_##name: return "« " text " »";
    KEYWORDS(X) PUNCTUATION(X)
#undef X
    }
    return "?";
}

static Span span_at(Lexer *lx, int pos, int len) { return (Span){lx->src, pos, len}; }

static char peek(Lexer *lx, int off) {
    int i = lx->pos + off;
    return i < lx->src->len ? lx->src->text[i] : '\0';
}

static Token *add(Lexer *lx, TokenKind kind, int start) {
    Token t = {.kind = kind, .span = span_at(lx, start, lx->pos - start)};
    vec_push(&lx->toks, t);
    return &lx->toks.data[lx->toks.len - 1];
}

static bool is_digit(char c) { return c >= '0' && c <= '9'; }

static int hex_value(char c) {
    if (is_digit(c)) return c - '0';
    if (c >= 'a' && c <= 'f') return c - 'a' + 10;
    if (c >= 'A' && c <= 'F') return c - 'A' + 10;
    return -1;
}

// Décode un caractère UTF-8 ; renvoie sa longueur en octets (1 si invalide).
static int decode_utf8(const char *s, int avail, uint32_t *cp) {
    const unsigned char *u = (const unsigned char *)s;
    int n = u[0] < 0x80 ? 1 : (u[0] & 0xE0) == 0xC0 ? 2 : (u[0] & 0xF0) == 0xE0 ? 3
          : (u[0] & 0xF8) == 0xF0 ? 4 : 0;
    *cp = 0xFFFD;
    if (n == 0 || n > avail) return 1;
    uint32_t c = n == 1 ? u[0] : u[0] & (0x7Fu >> n);
    for (int i = 1; i < n; i++) {
        if ((u[i] & 0xC0) != 0x80) return 1;
        c = c << 6 | (u[i] & 0x3F);
    }
    // Formes trop longues, demi-codes UTF-16 et valeurs hors d'Unicode.
    static const uint32_t least[] = {0, 0, 0x80, 0x800, 0x10000};
    if (c < least[n] || (c >= 0xD800 && c < 0xE000) || c > 0x10FFFF) return 1;
    *cp = c;
    return n;
}

// Longueur du caractère d'identificateur à la position donnée, 0 si ce n'en est
// pas un. Les lettres accentuées et non latines sont acceptées ; les espaces
// spéciaux et la ponctuation typographique (guillemets courbes...) ne le sont pas.
static int ident_char(Lexer *lx, bool first) {
    char c = peek(lx, 0);
    if ((c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') || c == '_') return 1;
    if (is_digit(c)) return first ? 0 : 1;
    if ((unsigned char)c < 0x80) return 0;
    uint32_t cp;
    int n = decode_utf8(lx->src->text + lx->pos, lx->src->len - lx->pos, &cp);
    bool letter = (cp >= 0xC0 && cp < 0x2000 && cp != 0xD7 && cp != 0xF7 && cp != 0x37E)
               || (cp >= 0x3040 && cp < 0xD800);
    return letter ? n : 0;
}

static void lex_ident(Lexer *lx) {
    int start = lx->pos, n;
    while ((n = ident_char(lx, false))) lx->pos += n;
    int len = lx->pos - start;
    const char *s = lx->src->text + start;
    TokenKind kind = TOK_IDENT;
    for (size_t i = 0; i < sizeof keywords / sizeof *keywords; i++)
        if ((int)strlen(keywords[i].text) == len && !memcmp(keywords[i].text, s, (size_t)len))
            kind = keywords[i].kind;
    Token *t = add(lx, kind, start);
    t->text = arena_strndup(s, (size_t)len);
    t->text_len = len;
}

static void lex_number(Lexer *lx) {
    int start = lx->pos;
    char next = peek(lx, 1);
    int base = 10;
    if (peek(lx, 0) == '0' && (next == 'x' || next == 'X')) base = 16;
    if (peek(lx, 0) == '0' && (next == 'b' || next == 'B')) base = 2;
    if (base != 10) lx->pos += 2;

    uint64_t value = 0;
    int digits = 0;
    bool overflow = false, is_float = false;
    Buf clean = {0}; // chiffres sans '_', pour strtod

    for (;; lx->pos++) {
        char c = peek(lx, 0);
        if (c == '_') continue;
        int d = hex_value(c);
        if (d < 0 || d >= base) break;
        if (value > (UINT64_MAX - (uint64_t)d) / (uint64_t)base) overflow = true;
        value = value * (uint64_t)base + (uint64_t)d;
        digits++;
        buf_write(&clean, &c, 1);
    }
    if (base == 10) {
        if (peek(lx, 0) == '.' && is_digit(peek(lx, 1))) {
            is_float = true;
            do {
                if (peek(lx, 0) != '_') buf_write(&clean, lx->src->text + lx->pos, 1);
                lx->pos++;
            } while (is_digit(peek(lx, 0)) || peek(lx, 0) == '_');
        }
        char sign = peek(lx, 1);
        if ((peek(lx, 0) == 'e' || peek(lx, 0) == 'E')
            && (is_digit(sign) || ((sign == '+' || sign == '-') && is_digit(peek(lx, 2))))) {
            is_float = true;
            do { // « e », puis un signe éventuel, puis les chiffres
                buf_write(&clean, lx->src->text + lx->pos, 1);
                lx->pos++;
            } while (is_digit(peek(lx, 0)) || ((peek(lx, 0) == '+' || peek(lx, 0) == '-')
                                               && !is_digit(peek(lx, -1))));
        }
    }
    if (ident_char(lx, false) || digits == 0) {
        int m;
        while ((m = ident_char(lx, false))) lx->pos += m;
        diag_error(span_at(lx, start, lx->pos - start), "nombre invalide « %.*s »",
                   lx->pos - start, lx->src->text + start);
        buf_free(&clean);
        return;
    }
    Token *t = add(lx, is_float ? TOK_FLOAT : TOK_INT, start);
    if (is_float) {
        buf_write(&clean, "", 1); // zéro final
        t->fval = strtod(clean.data, NULL);
        if (isinf(t->fval)) {
            t->fval = 0;
            diag_error(t->span, "nombre trop grand pour le type double");
        }
    } else {
        t->ival = value;
        if (overflow) diag_error(t->span, "entier trop grand pour le type int (64 bits)");
    }
    buf_free(&clean);
}

static void lex_escape(Lexer *lx, Buf *out) {
    int start = lx->pos++; // saute '\'
    char c = peek(lx, 0);
    lx->pos++;
    switch (c) {
    case 'n': buf_write(out, "\n", 1); return;
    case 't': buf_write(out, "\t", 1); return;
    case 'r': buf_write(out, "\r", 1); return;
    case '0': buf_write(out, "\0", 1); return;
    case '\\': case '"': case '\'': case '$': buf_write(out, &c, 1); return;
    case 'u': {
        uint32_t cp = 0;
        int digits = 0, d;
        if (peek(lx, 0) == '{') {
            lx->pos++;
            while ((d = hex_value(peek(lx, 0))) >= 0 && digits < 7) {
                cp = cp * 16 + (uint32_t)d;
                digits++;
                lx->pos++;
            }
            if (digits && peek(lx, 0) == '}' && cp <= 0x10FFFF && (cp < 0xD800 || cp > 0xDFFF)) {
                lx->pos++;
                char u[4];
                size_t n;
                if (cp < 0x80) { u[0] = (char)cp; n = 1; }
                else if (cp < 0x800) {
                    u[0] = (char)(0xC0 | cp >> 6); u[1] = (char)(0x80 | (cp & 63)); n = 2;
                } else if (cp < 0x10000) {
                    u[0] = (char)(0xE0 | cp >> 12); u[1] = (char)(0x80 | (cp >> 6 & 63));
                    u[2] = (char)(0x80 | (cp & 63)); n = 3;
                } else {
                    u[0] = (char)(0xF0 | cp >> 18); u[1] = (char)(0x80 | (cp >> 12 & 63));
                    u[2] = (char)(0x80 | (cp >> 6 & 63)); u[3] = (char)(0x80 | (cp & 63)); n = 4;
                }
                buf_write(out, u, n);
                return;
            }
        }
        diag_error(span_at(lx, start, lx->pos - start),
                   "échappement Unicode invalide ; forme attendue : \\u{1F40E}");
        return;
    }
    default:
        lx->pos--;
        if (c == '\n' || c == '\0') return; // laisse l'appelant signaler la fin
        uint32_t cp;
        lx->pos += decode_utf8(lx->src->text + lx->pos, lx->src->len - lx->pos, &cp);
        diag_error(span_at(lx, start, lx->pos - start),
                   "échappement inconnu ; valides : \\n \\t \\r \\0 \\\\ \\\" \\' \\$ \\u{...}");
    }
}

// Lit le contenu d'une chaîne jusqu'au " final ou jusqu'à un ${.
static void lex_string_body(Lexer *lx, int open) {
    Buf text = {0};
    int start = lx->pos;
    for (;;) {
        char c = peek(lx, 0);
        if (lx->pos >= lx->src->len || c == '\n') {
            diag_error(span_at(lx, open, 1), "chaîne non terminée : « \" » manquant");
            lx->interp.len = 0;
            break;
        }
        if (c == '\\') {
            lex_escape(lx, &text);
            continue;
        }
        if (c == '"' || (c == '$' && peek(lx, 1) == '{')) {
            if (text.len) {
                Token *t = add(lx, TOK_STR_TEXT, start);
                t->text = arena_strndup(text.data, text.len);
                t->text_len = (int)text.len;
            }
            int at = lx->pos;
            lx->pos += c == '"' ? 1 : 2;
            add(lx, c == '"' ? TOK_STR_END : TOK_INTERP_BEGIN, at);
            if (c == '$') vec_push(&lx->interp, 0);
            break;
        }
        // Le runtime compte sur des chaînes toujours valides en UTF-8.
        uint32_t cp;
        int n = decode_utf8(lx->src->text + lx->pos, lx->src->len - lx->pos, &cp);
        if (n == 1 && (unsigned char)c >= 0x80)
            diag_error(span_at(lx, lx->pos, 1), "octet invalide : le fichier doit être en UTF-8");
        buf_write(&text, lx->src->text + lx->pos, (size_t)n);
        lx->pos += n;
    }
    buf_free(&text);
}

// 'a', '\n', 'é'
static void lex_char(Lexer *lx) {
    int start = lx->pos++, errors = diag_error_count();
    Buf text = {0};
    int count = 0;
    while (lx->pos < lx->src->len && peek(lx, 0) != '\n' && peek(lx, 0) != '\'') {
        if (peek(lx, 0) == '\\') {
            lex_escape(lx, &text);
        } else {
            uint32_t cp;
            int n = decode_utf8(lx->src->text + lx->pos, lx->src->len - lx->pos, &cp);
            buf_write(&text, lx->src->text + lx->pos, (size_t)n);
            lx->pos += n;
        }
        count++;
    }
    bool closed = peek(lx, 0) == '\'';
    if (closed) lx->pos++;
    Token *t = add(lx, TOK_CHAR, start);
    uint32_t cp = 0;
    if (text.len) decode_utf8(text.data, (int)text.len, &cp);
    t->ival = cp;
    buf_free(&text);
    if (diag_error_count() > errors) return;
    if (!closed) diag_error(span_at(lx, start, 1), "caractère non terminé : « ' » manquant");
    else if (count != 1)
        diag_error(t->span, count ? "un seul caractère entre apostrophes ; pour un texte, utilisez \"...\""
                                  : "caractère vide ; pour un texte vide, utilisez \"\"");
}

static void skip_block_comment(Lexer *lx) {
    int start = lx->pos;
    lx->pos += 2;
    while (lx->pos < lx->src->len) {
        if (peek(lx, 0) == '*' && peek(lx, 1) == '/') {
            lx->pos += 2;
            return;
        }
        lx->pos++;
    }
    diag_error(span_at(lx, start, 2), "commentaire non terminé : « */ » manquant");
}

static void lex_punctuation(Lexer *lx) {
    int start = lx->pos;
    const char *s = lx->src->text + start;
    for (size_t i = 0; i < sizeof punctuation / sizeof *punctuation; i++) {
        size_t n = strlen(punctuation[i].text);
        if (strncmp(s, punctuation[i].text, n)) continue;
        lx->pos += (int)n;
        TokenKind kind = punctuation[i].kind;
        int *depth = lx->interp.len ? &lx->interp.data[lx->interp.len - 1] : NULL;
        if (depth && kind == TOK_LBRACE) ++*depth;
        if (depth && kind == TOK_RBRACE && (*depth)-- == 0) {
            lx->interp.len--;
            add(lx, TOK_INTERP_END, start);
            lex_string_body(lx, start);
            return;
        }
        add(lx, kind, start);
        return;
    }
    uint32_t cp;
    int n = decode_utf8(s, lx->src->len - start, &cp);
    lx->pos += n;
    if (cp == 0x201C || cp == 0x201D || cp == 0xAB || cp == 0xBB)
        diag_error(span_at(lx, start, n), "guillemet typographique ; utilisez \" pour les chaînes");
    else if (cp == 0xA0 || cp == 0x202F)
        diag_error(span_at(lx, start, n), "espace insécable dans le code ; utilisez un espace normal");
    else if (cp < 0x20 || cp == 0xFFFD)
        diag_error(span_at(lx, start, n), "octet inattendu 0x%02X", (unsigned char)s[0]);
    else
        diag_error(span_at(lx, start, n), "caractère inattendu « %.*s »", n, s);
}

TokenList lex(const Source *src) {
    Lexer lx = {.src = src};
    while (lx.pos < src->len) {
        char c = peek(&lx, 0);
        if (c == ' ' || c == '\t' || c == '\r' || c == '\n') lx.pos++;
        else if (c == '/' && peek(&lx, 1) == '/')
            while (lx.pos < src->len && peek(&lx, 0) != '\n') lx.pos++;
        else if (c == '/' && peek(&lx, 1) == '*') skip_block_comment(&lx);
        else if (c == '"') {
            int start = lx.pos++;
            add(&lx, TOK_STR_BEGIN, start);
            lex_string_body(&lx, start);
        } else if (c == '\'') lex_char(&lx);
        else if (is_digit(c)) lex_number(&lx);
        else if (ident_char(&lx, true)) lex_ident(&lx);
        else lex_punctuation(&lx);
    }
    if (lx.interp.len)
        diag_error(span_at(&lx, src->len, 0), "interpolation « ${ » non terminée");
    add(&lx, TOK_EOF, lx.pos);
    return (TokenList){lx.toks.data, lx.toks.len};
}
