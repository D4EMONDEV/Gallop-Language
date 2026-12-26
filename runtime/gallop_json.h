// Lire et écrire du JSON. Ce fichier s'ajoute, avec runtime/json.gp, à un programme qui utilise l'un de ses noms.
//
// Le compilateur écrit une fonction par type à lire ou à écrire : voir compiler/c_json.gp. Elles s'appellent les unes les autres,
// et se servent de celles-ci. La première erreur arrête tout : `failed` est alors vrai, et `trouble` dit pourquoi.

#include <ctype.h>

#define GP_JSON_DEPTH 1000 // niveaux imbriqués, au plus : protège la pile, et arrête une valeur qui se contient elle-même

// Où l'on en est : joueurs[2].age. Chaque objet ou tableau en cours a le sien, dans la fonction qui s'en occupe.
typedef struct gp_json_step {
    const struct gp_json_step *outer;
    const char *name; // du champ ; NULL pour un élément d'un tableau
    int64_t len;
    int64_t index;    // de l'élément ou du champ, dans l'ordre du texte
    int64_t start;    // position de l'accolade ou du crochet
} gp_json_step;

typedef struct { const char *text; int64_t len; } gp_json_name;

GP_LOCAL gp_text gp_json_trouble; // le message de la dernière erreur : voir gp_json_message

static inline void gp_json_add(gp_text *b, const char *s, int64_t n) { if (n) gp_text_add(b, s, n); }
static void gp_json_say(gp_text *b, const char *text) { gp_text_add(b, text, (int64_t)strlen(text)); }

static void gp_json_say_number(gp_text *b, int64_t n) {
    char text[24];
    gp_text_add(b, text, snprintf(text, sizeof text, "%lld", (long long)n));
}

// Garde ce message, que le programme demande aussitôt.
static void gp_json_keep(gp_text trouble) {
    free(gp_json_trouble.data);
    gp_json_trouble = trouble;
}

static gp_string *gp_json_message(void) {
    gp_string *s = gp_string_from_bytes(gp_json_trouble.data, gp_json_trouble.len);
    gp_json_keep((gp_text){0});
    return s;
}

// « joueurs[2].age », ou « la valeur » s'il n'y a rien autour.
static void gp_json_say_steps(gp_text *b, const gp_json_step *at) {
    if (at->outer) gp_json_say_steps(b, at->outer);
    if (!at->name) {
        gp_json_say(b, "[");
        gp_json_say_number(b, at->index);
        gp_json_say(b, "]");
        return;
    }
    if (at->outer) gp_json_say(b, ".");
    gp_json_add(b, at->name, at->len);
}

static void gp_json_say_path(gp_text *b, const gp_json_step *at) {
    if (!at) { gp_json_say(b, "la valeur"); return; }
    gp_json_say(b, "« ");
    gp_json_say_steps(b, at);
    gp_json_say(b, " »");
}

// --- Lecture -----------------------------------------------------------------------------

typedef struct gp_json {
    const char *text; // suivi d'un octet nul
    int64_t len, pos;
    const gp_json_step *at;
    int depth;
    bool failed;
    const char *name; // le dernier nom de champ lu
    int64_t name_len;
    gp_text key, content; // là où se lisent un nom et un texte qui contiennent des « \ »
    gp_text trouble;
} gp_json;

static gp_json gp_json_open(const gp_string *s) {
    bool has_mark = s->len >= 3 && !memcmp(s->data, "\xEF\xBB\xBF", 3); // que des programmes de Windows écrivent au début
    return (gp_json){.text = s->data, .len = s->len, .pos = has_mark ? 3 : 0};
}

static void gp_json_close(gp_json *r) {
    free(r->key.data);
    free(r->content.data);
    gp_json_keep(r->trouble);
}

static inline char gp_json_peek(gp_json *r) { // le prochain signe ; un octet nul à la fin
    while (r->pos < r->len && gp_is_space(r->text[r->pos])) r->pos++;
    return r->text[r->pos];
}

// Commence un message. Un texte d'une seule ligne n'a pas de numéro de ligne à donner.
static void gp_json_say_place(gp_json *r, int64_t pos, bool is_exact) {
    int64_t row = 1, column = 1, rows = 1, last = r->len;
    while (last > 0 && gp_is_space(r->text[last - 1])) last--;
    for (int64_t i = 0; i < last || i < pos; i++) {
        if (i < last && r->text[i] == '\n') rows++;
        if (i >= pos) continue;
        if (r->text[i] == '\n') { row++; column = 1; }
        else if (!gp_utf8_inside(r->text[i])) column++;
    }
    r->failed = true;
    if (rows > 1) {
        gp_json_say(&r->trouble, "ligne ");
        gp_json_say_number(&r->trouble, row);
        gp_json_say(&r->trouble, is_exact ? ", " : " : ");
    }
    if (is_exact) {
        gp_json_say(&r->trouble, "caractère ");
        gp_json_say_number(&r->trouble, column);
        gp_json_say(&r->trouble, " : ");
    }
}

// Le texte n'est pas du JSON à cet endroit. Renvoie toujours false.
__attribute__((cold, noinline))
static bool gp_json_broken(gp_json *r, int64_t pos, const char *expected) {
    if (r->failed) return false;
    int64_t first = 0;
    while (first < r->len && gp_is_space(r->text[first])) first++;
    if (first == r->len) {
        r->failed = true;
            gp_json_say(&r->trouble, "le texte est vide");
        return false;
    }
    gp_json_say_place(r, pos, true);
    gp_json_say(&r->trouble, expected);
    if (pos >= r->len) { gp_json_say(&r->trouble, ", mais le texte s'arrête là"); return false; }
    char c = r->text[pos];
    int64_t end = pos;
    if (c == '/' || c == '#') { gp_json_say(&r->trouble, " ; le JSON n'a pas de commentaires"); return false; }
    if (c == '\'') { gp_json_say(&r->trouble, " ; un texte s'écrit entre guillemets « \" »"); return false; }
    if (c == '\0') { gp_json_say(&r->trouble, ", pas un caractère nul"); return false; }
    if (isalpha((unsigned char)c) || c == '_') while (end < r->len && end < pos + 20 && (isalnum((unsigned char)r->text[end]) || r->text[end] == '_')) end++;
    else gp_utf8_next(r->text, &end);
    gp_json_say(&r->trouble, ", pas « ");
    gp_json_add(&r->trouble, r->text + pos, end - pos);
    gp_json_say(&r->trouble, " »");
    if (c == '<' && pos == first) gp_json_say(&r->trouble, " ; c'est sans doute une page web");
    return false;
}

// De même, quand ce qui est écrit là se passe de commentaire.
__attribute__((cold, noinline))
static bool gp_json_wrong(gp_json *r, int64_t pos, const char *why) {
    if (r->failed) return false;
    gp_json_say_place(r, pos, true);
    gp_json_say(&r->trouble, why);
    return false;
}

// Ce mot vient-il maintenant ? Le passe alors.
static bool gp_json_word(gp_json *r, const char *word) {
    size_t n = strlen(word);
    if (gp_json_peek(r) != word[0] || strncmp(r->text + r->pos, word, n)) return false;
    char next = r->text[r->pos + (int64_t)n];
    if (isalnum((unsigned char)next) || next == '_' || (next & 0x80)) return false;
    r->pos += (int64_t)n;
    return true;
}

static inline bool gp_json_at_null(gp_json *r) { return gp_json_peek(r) == 'n' && gp_json_word(r, "null"); }

static int gp_json_hex4(const char *s) { // -1 si ce ne sont pas quatre chiffres
    int code = 0;
    for (int i = 0; i < 4; i++) {
        char c = s[i];
        int digit = c >= '0' && c <= '9' ? c - '0' : c >= 'a' && c <= 'f' ? c - 'a' + 10 : c >= 'A' && c <= 'F' ? c - 'A' + 10 : -1;
        if (digit < 0) return -1;
        code = 16 * code + digit;
    }
    return code;
}

// Le texte entre guillemets qui vient : sa place dans celui que l'on lit ou, s'il contient des « \ », dans `buffer`.
static bool gp_json_quoted(gp_json *r, gp_text *buffer, const char **text, int64_t *len) {
    int64_t from = ++r->pos, i = from;
    buffer->len = 0;
    bool is_copied = false;
    for (;; i++) {
        unsigned char c = (unsigned char)r->text[i];
        if (c == '"') break;
        if (c >= ' ' && c != '\\') continue;
        if (i >= r->len) return gp_json_broken(r, i, "« \" » attendu, pour fermer un texte");
        if (c != '\\') {
            return gp_json_wrong(r, i, c == '\n' ? "« \" » attendu, pour fermer un texte ; une fin de ligne s'y écrit « \\n »" : c == '\t' ? "une tabulation dans un texte s'écrit « \\t »"
                : "ce texte contient un caractère interdit");
        }
        gp_json_add(buffer, r->text + from, i - from);
        is_copied = true;
        char next = r->text[++i], out[4];
        static const char known[] = "\"\\/bfnrt", meant[] = "\"\\/\b\f\n\r\t";
        const char *found = next ? strchr(known, next) : NULL;
        int n = 1;
        if (next == 'u') {
            int code = gp_json_hex4(r->text + i + 1);
            if (code < 0) return gp_json_broken(r, i + 1, "quatre chiffres attendus après « \\u »");
            i += 4;
            if (code >= 0xD800 && code < 0xDC00 && r->text[i + 1] == '\\' && r->text[i + 2] == 'u') { // la moitié d'un caractère
                int low = gp_json_hex4(r->text + i + 3);
                if (low >= 0xDC00 && low < 0xE000) {
                    code = 0x10000 + ((code - 0xD800) << 10) + (low - 0xDC00);
                    i += 6;
                }
            }
            if (code >= 0xD800 && code < 0xE000) code = 0xFFFD; // l'autre moitié manque
            n = gp_utf8_encode((uint32_t)code, out);
        } else if (found) {
            out[0] = meant[found - known];
        } else {
            return gp_json_broken(r, i, "après « \\ », l'un de ces signes est attendu : \" \\ / b f n r t u");
        }
        gp_json_add(buffer, out, n);
        from = i + 1;
    }
    r->pos = i + 1;
    if (!is_copied) {
        *text = r->text + from;
        *len = i - from;
        return true;
    }
    gp_json_add(buffer, r->text + from, i - from);
    *text = buffer->data;
    *len = buffer->len;
    return true;
}

// Passe le nombre qui vient. `is_whole` : il n'a ni virgule ni exposant.
static bool gp_json_number(gp_json *r, bool *is_whole) {
    const char *s = r->text;
    int64_t start = r->pos, i = start;
    if (s[i] == '-') i++;
    if (!isdigit((unsigned char)s[i])) return gp_json_broken(r, s[i] == '-' || i > start ? i : start, "un chiffre est attendu");
    if (s[i] == '0' && isdigit((unsigned char)s[i + 1])) return gp_json_wrong(r, i, "un nombre ne commence pas par 0");
    while (isdigit((unsigned char)s[i])) i++;
    *is_whole = true;
    if (s[i] == '.') {
        *is_whole = false;
        if (!isdigit((unsigned char)s[++i])) return gp_json_broken(r, i, "un chiffre est attendu après « . »");
        while (isdigit((unsigned char)s[i])) i++;
    }
    if (s[i] == 'e' || s[i] == 'E') {
        *is_whole = false;
        i++;
        if (s[i] == '+' || s[i] == '-') i++;
        if (!isdigit((unsigned char)s[i])) return gp_json_broken(r, i, "un chiffre est attendu dans l'exposant");
        while (isdigit((unsigned char)s[i])) i++;
    }
    r->pos = i;
    return true;
}

// Commence un objet ou un tableau.
static bool gp_json_enter(gp_json *r, gp_json_step *here) {
    if (r->depth >= GP_JSON_DEPTH) return gp_json_wrong(r, r->pos, "plus de 1000 niveaux imbriqués");
    *here = (gp_json_step){.outer = r->at, .index = -1, .start = r->pos++};
    r->at = here;
    r->depth++;
    return true;
}

static bool gp_json_leave(gp_json *r, const gp_json_step *here) { // toujours false : il n'y a plus rien à lire ici
    r->pos++;
    r->depth--;
    r->at = here->outer;
    return false;
}

// Va à l'élément suivant ; false s'il n'y en a plus, ou après une erreur.
static bool gp_json_next_item(gp_json *r, gp_json_step *here) {
    if (r->failed) return false;
    char c = gp_json_peek(r);
    if (here->index++ < 0) return c != ']' || gp_json_leave(r, here);
    if (c == ']') return gp_json_leave(r, here);
    if (c != ',') return gp_json_broken(r, r->pos, "« , » ou « ] » attendu");
    r->pos++;
    return gp_json_peek(r) != ']' || gp_json_broken(r, r->pos, "une valeur est attendue après « , »");
}

// Va au champ suivant, dont le nom est alors dans r->name.
static bool gp_json_next_field(gp_json *r, gp_json_step *here) {
    if (r->failed) return false;
    char c = gp_json_peek(r);
    if (here->index++ < 0) {
        if (c == '}') return gp_json_leave(r, here);
        if (c != '"') return gp_json_broken(r, r->pos, "un nom de champ entre guillemets, ou « } », est attendu");
    } else {
        if (c == '}') return gp_json_leave(r, here);
        if (c != ',') return gp_json_broken(r, r->pos, "« , » ou « } » attendu");
        r->pos++;
        if (gp_json_peek(r) != '"') return gp_json_broken(r, r->pos, "un nom de champ entre guillemets est attendu");
    }
    if (!gp_json_quoted(r, &r->key, &r->name, &r->name_len)) return false;
    if (gp_json_peek(r) != ':') return gp_json_broken(r, r->pos, "« : » attendu après le nom d'un champ");
    r->pos++;
    return true;
}

// Passe une valeur, quelle qu'elle soit, en vérifiant qu'elle est bien écrite.
static bool gp_json_skip(gp_json *r) {
    char c = gp_json_peek(r);
    const char *text;
    int64_t len;
    bool is_whole;
    if (c == '"') return gp_json_quoted(r, &r->content, &text, &len);
    if (c == '-' || isdigit((unsigned char)c)) return gp_json_number(r, &is_whole);
    if (c == '[' || c == '{') {
        gp_json_step here;
        if (!gp_json_enter(r, &here)) return false;
        while (c == '[' ? gp_json_next_item(r, &here) : gp_json_next_field(r, &here)) gp_json_skip(r);
        return !r->failed;
    }
    return gp_json_word(r, "true") || gp_json_word(r, "false") || gp_json_word(r, "null") || gp_json_broken(r, r->pos, "une valeur est attendue");
}

// Ajoute au message la valeur écrite de `from` à la position courante.
static void gp_json_say_given(gp_json *r, int64_t from) {
    char c = r->text[from];
    if (c == '{' || c == '[') { gp_json_say(&r->trouble, c == '{' ? "un objet { }" : "un tableau [ ]"); return; }
    int64_t end = from;
    for (int n = 0; end < r->pos && n < 40; n++) gp_utf8_next(r->text, &end);
    gp_json_add(&r->trouble, r->text + from, end - from);
    if (end < r->pos) gp_json_say(&r->trouble, c == '"' ? "...\"" : "...");
}

// La valeur qui commence en `start` n'est pas celle qu'on attend. Si elle est mal écrite, c'est cela que dit le message.
__attribute__((cold, noinline))
static bool gp_json_refuse(gp_json *r, int64_t start, const char *expected) {
    if (r->failed) return false;
    const gp_json_step *at = r->at;
    r->pos = start;
    if (!gp_json_skip(r)) return false;
    gp_json_say_place(r, start, false);
    gp_json_say_path(&r->trouble, at);
    gp_json_say(&r->trouble, " devrait être ");
    gp_json_say(&r->trouble, expected);
    gp_json_say(&r->trouble, ", pas ");
    gp_json_say_given(r, start);
    return false;
}

static bool gp_json_expect(gp_json *r, char open, const char *expected) {
    return gp_json_peek(r) == open || gp_json_refuse(r, r->pos, expected);
}

// Un champ que rien ne remplace.
__attribute__((cold, noinline))
static void gp_json_missing(gp_json *r, gp_json_step *here, const char *name, int64_t len) {
    if (r->failed) return;
    here->name = name;
    here->len = len;
    gp_json_say_place(r, here->start, false);
    gp_json_say_path(&r->trouble, here);
    gp_json_say(&r->trouble, " est absent");
}

// Le rang de ce nom parmi ceux-ci, ou -1. Les champs arrivent souvent dans l'ordre : `guess` est le premier rang à essayer.
static int gp_json_find(const char *text, int64_t len, const gp_json_name *names, int count, int64_t guess) {
    if (guess < count && names[guess].len == len && !memcmp(names[guess].text, text, (size_t)len)) return (int)guess;
    for (int i = 0; i < count; i++) if (names[i].len == len && !memcmp(names[i].text, text, (size_t)len)) return i;
    return -1;
}

// Le rang du champ qui vient d'être lu ; -1 s'il ne sert à rien.
static int gp_json_field(gp_json *r, gp_json_step *here, const gp_json_name *names, int count) {
    int i = gp_json_find(r->name, r->name_len, names, count, here->index);
    here->name = i < 0 ? NULL : names[i].text;
    here->len = i < 0 ? 0 : names[i].len;
    return i;
}

// Après la valeur, il ne doit plus rien y avoir.
static bool gp_json_finish(gp_json *r) {
    if (gp_json_peek(r) == '\0' && r->pos >= r->len) return true;
    return gp_json_broken(r, r->pos, "la fin du texte est attendue");
}

// --- Valeurs simples ---

static bool gp_json_to_int(const char *s, const char *end, int64_t *out) { // des chiffres seulement
    bool is_negative = *s == '-';
    uint64_t n = 0;
    for (s += is_negative; s < end; s++) {
        unsigned digit = (unsigned)(*s - '0');
        if (n > (UINT64_MAX - digit) / 10) return false;
        n = 10 * n + digit;
    }
    if (n > (uint64_t)INT64_MAX + is_negative) return false;
    *out = is_negative ? (int64_t)(0 - n) : (int64_t)n;
    return true;
}

static inline bool gp_json_at_number(gp_json *r) {
    char c = gp_json_peek(r);
    return c == '-' || isdigit((unsigned char)c);
}

static bool gp_json_read_int(gp_json *r, int64_t *out) {
    bool is_whole;
    bool is_number = gp_json_at_number(r);
    int64_t start = r->pos;
    if (!is_number) return gp_json_refuse(r, start, "un int");
    if (!gp_json_number(r, &is_whole)) return false;
    if (is_whole) return gp_json_to_int(r->text + start, r->text + r->pos, out) || gp_json_refuse(r, start, "un int, de 64 bits au plus");
    double v = strtod(r->text + start, NULL); // 12.0 et 1e3 sont des entiers
    if (v != floor(v) || fabs(v) > 9007199254740992.0) return gp_json_refuse(r, start, "un int");
    *out = (int64_t)v;
    return true;
}

static bool gp_json_read_double(gp_json *r, double *out) {
    bool is_whole;
    if (!gp_json_at_number(r)) return gp_json_refuse(r, r->pos, "un nombre");
    int64_t start = r->pos;
    if (!gp_json_number(r, &is_whole)) return false;
    *out = strtod(r->text + start, NULL);
    return isfinite(*out) || gp_json_refuse(r, start, "un nombre moins grand");
}

static bool gp_json_read_float(gp_json *r, float *out) {
    double v;
    int64_t start = (gp_json_peek(r), r->pos);
    if (!gp_json_read_double(r, &v)) return false;
    *out = strtof(r->text + start, NULL);
    return isfinite(*out) || gp_json_refuse(r, start, "un nombre moins grand");
}

static bool gp_json_read_bool(gp_json *r, bool *out) {
    *out = gp_json_word(r, "true");
    return *out || gp_json_word(r, "false") || gp_json_refuse(r, r->pos, "true ou false");
}

static gp_string *gp_json_new_string(const char *text, int64_t len) {
    gp_string *s = gp_string_new(len);
    if (len) memcpy(s->data, text, (size_t)len);
    return s;
}

static bool gp_json_read_string(gp_json *r, gp_string **out) {
    const char *text;
    int64_t len;
    if (!gp_json_expect(r, '"', "un texte") || !gp_json_quoted(r, &r->content, &text, &len)) return false;
    *out = gp_json_new_string(text, len);
    return true;
}

static bool gp_json_one_char(const char *text, int64_t len, uint32_t *out) {
    int64_t end = 0;
    if (len) *out = gp_utf8_next(text, &end);
    return len && end == len;
}

static bool gp_json_read_char(gp_json *r, uint32_t *out) {
    const char *text;
    int64_t len, start = (gp_json_peek(r), r->pos);
    if (!gp_json_expect(r, '"', "un seul caractère") || !gp_json_quoted(r, &r->content, &text, &len)) return false;
    return gp_json_one_char(text, len, out) || gp_json_refuse(r, start, "un seul caractère");
}

// Le rang du texte qui vient parmi ces noms, ceux des cas d'un enum ; -1 après une erreur.
static int gp_json_choice(gp_json *r, const gp_json_name *names, int count, const char *expected) {
    const char *text;
    int64_t len, start = (gp_json_peek(r), r->pos);
    if (!gp_json_expect(r, '"', expected) || !gp_json_quoted(r, &r->content, &text, &len)) return -1;
    int i = gp_json_find(text, len, names, count, 0);
    if (i < 0) gp_json_refuse(r, start, expected);
    return i;
}

static bool gp_json_digits(const char **s, int count, int64_t *out) { // exactement ce nombre de chiffres
    *out = 0;
    for (int i = 0; i < count; i++, ++*s) {
        if (!isdigit((unsigned char)**s)) return false;
        *out = 10 * *out + (**s - '0');
    }
    return true;
}

// 2026-12-25, 2026-12-25T20:05, 2026-12-25 20:05:41.123, 2026-12-25T20:05:41Z ou +02:00 : ces deux dernières passent à l'heure de l'ordinateur.
static bool gp_json_to_date(const char *s, const char *end, int64_t *part) {
    static const int days[] = {31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31};
    memset(part, 0, 7 * sizeof *part);
    if (!gp_json_digits(&s, 4, &part[0]) || *s++ != '-' || !gp_json_digits(&s, 2, &part[1]) || *s++ != '-' || !gp_json_digits(&s, 2, &part[2])) return false;
    int64_t y = part[0], m = part[1];
    if (y < 1 || m < 1 || m > 12 || part[2] < 1) return false;
    if (part[2] > days[m - 1] + (m == 2 && ((y % 4 == 0 && y % 100 != 0) || y % 400 == 0))) return false;
    bool has_zone = false;
    int64_t shift = 0; // en minutes
    if (s < end) {
        if (*s != 'T' && *s != 't' && *s != ' ') return false;
        s++;
        if (!gp_json_digits(&s, 2, &part[3]) || *s++ != ':' || !gp_json_digits(&s, 2, &part[4])) return false;
        if (*s == ':') {
            s++;
            if (!gp_json_digits(&s, 2, &part[5])) return false;
            if (*s == '.') {
                if (!isdigit((unsigned char)*++s)) return false;
                while (isdigit((unsigned char)*s)) s++;
            }
        }
        if (part[3] > 23 || part[4] > 59 || part[5] > 59) return false;
        if (*s == 'Z' || *s == 'z') { has_zone = true; s++; }
        else if (*s == '+' || *s == '-') {
            int64_t hours, minutes = 0;
            int sign = *s++ == '-' ? -1 : 1;
            if (!gp_json_digits(&s, 2, &hours)) return false;
            if (*s == ':') s++;
            if (s < end && !gp_json_digits(&s, 2, &minutes)) return false;
            if (hours > 23 || minutes > 59) return false;
            has_zone = true;
            shift = sign * (60 * hours + minutes);
        }
        if (s != end) return false;
    }
    struct tm t = {
        .tm_year = (int)y - 1900, .tm_mon = (int)m - 1, .tm_mday = (int)part[2], .tm_hour = (int)part[3], .tm_min = (int)part[4], .tm_sec = (int)part[5]
    };
    time_t when = timegm(&t); // complète aussi le jour de la semaine
    if (has_zone) {
        when -= (time_t)(60 * shift);
        tzset();
        if (!localtime_r(&when, &t)) return false;
        part[0] = (int64_t)t.tm_year + 1900;
        part[1] = t.tm_mon + 1;
        part[2] = t.tm_mday;
        part[3] = t.tm_hour;
        part[4] = t.tm_min;
        part[5] = t.tm_sec;
    }
    part[6] = t.tm_wday ? t.tm_wday : 7;
    return true;
}

static bool gp_json_read_date(gp_json *r, int64_t *part) {
    const char *text, *expected = "une date comme \"2026-12-25T20:05:41\"";
    int64_t len, start = (gp_json_peek(r), r->pos);
    if (!gp_json_expect(r, '"', expected) || !gp_json_quoted(r, &r->content, &text, &len)) return false;
    char copy[64]; // suivie d'un octet nul, elle se lit sans regarder où elle finit
    if (len < (int64_t)sizeof copy) {
        memcpy(copy, text, (size_t)len);
        copy[len] = '\0';
        if (gp_json_to_date(copy, copy + len, part)) return true;
    }
    return gp_json_refuse(r, start, expected);
}

// Ce qui vient, pour lire une valeur dont on ne connaît pas la forme : le rang d'un cas de Json, dans runtime/json.gp.
enum { GP_JSON_NULL, GP_JSON_BOOL, GP_JSON_INT, GP_JSON_DOUBLE, GP_JSON_TEXT, GP_JSON_LIST, GP_JSON_OBJECT };

static int gp_json_kind(gp_json *r) {
    char c = gp_json_peek(r);
    if (c == '"') return GP_JSON_TEXT;
    if (c == '[') return GP_JSON_LIST;
    if (c == '{') return GP_JSON_OBJECT;
    if (c == '-' || isdigit((unsigned char)c)) {
        bool is_whole;
        int64_t start = r->pos, n;
        if (!gp_json_number(r, &is_whole)) return -1;
        is_whole = is_whole && gp_json_to_int(r->text + start, r->text + r->pos, &n);
        r->pos = start;
        return is_whole ? GP_JSON_INT : GP_JSON_DOUBLE;
    }
    if (gp_json_word(r, "null")) return GP_JSON_NULL;
    int64_t start = r->pos;
    if (gp_json_word(r, "true") || gp_json_word(r, "false")) { r->pos = start; return GP_JSON_BOOL; }
    gp_json_broken(r, r->pos, "une valeur est attendue");
    return -1;
}

// Un T[3] n'a pas reçu le bon nombre d'éléments.
__attribute__((cold, noinline))
static void gp_json_miscounted(gp_json *r, int64_t start, int64_t expected, int64_t given) {
    if (r->failed) return;
    gp_json_say_place(r, start, false);
    gp_json_say_path(&r->trouble, r->at);
    gp_json_say(&r->trouble, " devrait avoir ");
    gp_json_say_number(&r->trouble, expected);
    gp_json_say(&r->trouble, expected > 1 ? " éléments, pas " : " élément, pas ");
    gp_json_say_number(&r->trouble, given);
}

// Un cas d'enum avec ses données s'écrit {"Rond": {...}} ; il porte ici un autre nom.
__attribute__((cold, noinline))
static void gp_json_wrong_case(gp_json *r, gp_json_step *here, const char *expected) {
    gp_text given = {0};
    gp_json_say(&given, "{\"");
    gp_json_add(&given, r->name, r->name_len);
    gp_json_say(&given, "\": ...}");
    int64_t start = here->start;
    r->at = here->outer; // le chemin s'arrête à l'enum
    r->depth--;
    r->pos = start;
    if (gp_json_skip(r)) {
        gp_json_say_place(r, start, false);
        gp_json_say_path(&r->trouble, r->at);
        gp_json_say(&r->trouble, " devrait être ");
        gp_json_say(&r->trouble, expected);
        gp_json_say(&r->trouble, ", pas ");
        gp_json_add(&r->trouble, given.data, given.len);
    }
    free(given.data);
}

// --- Clés d'un dictionnaire ---

__attribute__((cold, noinline))
static bool gp_json_refuse_key(gp_json *r, const char *expected) {
    if (r->failed) return false;
    gp_json_say_place(r, r->pos, false);
    gp_json_say(&r->trouble, "la clé \"");
    gp_json_add(&r->trouble, r->name, r->name_len);
    gp_json_say(&r->trouble, "\"");
    if (r->at->outer) {
        gp_json_say(&r->trouble, " de ");
        gp_json_say_path(&r->trouble, r->at->outer);
    }
    gp_json_say(&r->trouble, " devrait être ");
    gp_json_say(&r->trouble, expected);
    return false;
}

static bool gp_json_key_int(gp_json *r, int64_t *out) {
    const char *s = r->name, *end = s + r->name_len;
    bool is_valid = r->name_len > (*s == '-');
    for (const char *c = s + (*s == '-'); c < end; c++) is_valid = is_valid && isdigit((unsigned char)*c);
    return (is_valid && gp_json_to_int(s, end, out)) || gp_json_refuse_key(r, "un int");
}

static bool gp_json_key_char(gp_json *r, uint32_t *out) {
    return gp_json_one_char(r->name, r->name_len, out) || gp_json_refuse_key(r, "un seul caractère");
}

static const gp_json_name gp_json_bools[] = {{"false", 5}, {"true", 4}};

// Le rang de la clé parmi ces noms, ceux des cas d'un enum ; -1 après une erreur.
static int gp_json_key_choice(gp_json *r, const gp_json_name *names, int count, const char *expected) {
    int i = gp_json_find(r->name, r->name_len, names, count, 0);
    if (i < 0) gp_json_refuse_key(r, expected);
    return i;
}

// Garde le nom d'une clé, pour dire où l'on en est : celui que l'on vient de lire ne reste pas.
static void gp_json_label(gp_json *r, gp_json_step *here, char *label, int64_t size) {
    here->len = r->name_len < size ? r->name_len : size;
    memcpy(label, r->name, (size_t)here->len);
    here->name = label;
}

// --- Écriture ----------------------------------------------------------------------------

typedef struct gp_json_out {
    gp_text text;
    int64_t indent; // espaces à chaque niveau ; 0 : tout sur une ligne
    const gp_json_step *at;
    int depth;
    bool failed;
    gp_text trouble;
} gp_json_out;

static void gp_json_line(gp_json_out *o) {
    if (!o->indent) return;
    static const char blank[] = "                                ";
    gp_text_add(&o->text, "\n", 1);
    for (int64_t n = o->indent * o->depth; n > 0; n -= 32) gp_text_add(&o->text, blank, n < 32 ? n : 32);
}

// Commence un objet ou un tableau.
static bool gp_json_begin(gp_json_out *o, gp_json_step *here, const char *sign) {
    if (o->failed) return false;
    if (o->depth >= GP_JSON_DEPTH) {
        o->failed = true;
        gp_json_say(&o->trouble, "plus de 1000 niveaux imbriqués : cette valeur se contient sans doute elle-même");
        return false;
    }
    *here = (gp_json_step){.outer = o->at, .index = -1};
    o->at = here;
    o->depth++;
    gp_text_add(&o->text, sign, 1);
    return true;
}

static void gp_json_end(gp_json_out *o, gp_json_step *here, const char *sign) {
    o->depth--;
    if (here->index >= 0) gp_json_line(o);
    gp_text_add(&o->text, sign, 1);
    o->at = here->outer;
}

static void gp_json_item(gp_json_out *o, gp_json_step *here) {
    if (++here->index) gp_text_add(&o->text, ",", 1);
    gp_json_line(o);
}

static void gp_json_write_text(gp_json_out *o, const char *s, int64_t n) {
    gp_text *b = &o->text;
    gp_text_add(b, "\"", 1);
    int64_t from = 0;
    for (int64_t i = 0; i < n; i++) {
        unsigned char c = (unsigned char)s[i];
        if (c >= ' ' && c != '"' && c != '\\') continue;
        gp_text_add(b, s + from, i - from);
        from = i + 1;
        char out[8] = {'\\', (char)c};
        int len = 2;
        if (c == '\n') out[1] = 'n';
        else if (c == '\t') out[1] = 't';
        else if (c == '\r') out[1] = 'r';
        else if (c == '\b') out[1] = 'b';
        else if (c == '\f') out[1] = 'f';
        else if (c < ' ') len = snprintf(out, sizeof out, "\\u%04x", c);
        gp_text_add(b, out, len);
    }
    gp_text_add(b, s + from, n - from);
    gp_text_add(b, "\"", 1);
}

static void gp_json_member(gp_json_out *o, gp_json_step *here, const char *name, int64_t len) {
    gp_json_item(o, here);
    gp_json_write_text(o, name, len);
    gp_text_add(&o->text, ": ", o->indent ? 2 : 1);
    here->name = name;
    here->len = len;
}

static void gp_json_write_string(gp_json_out *o, const gp_string *s) { gp_json_write_text(o, s->data, s->len); }
static void gp_json_write_part(gp_json_out *o, gp_part p) { gp_json_write_text(o, p.text ? p.text : p.buf, p.len); }

// `is_kept` : garde le « .0 » d'un nombre rond, pour relire le même Json.
static void gp_json_write_real(gp_json_out *o, double v, gp_part text, bool is_kept) {
    if (isfinite(v)) {
        if (!is_kept && text.len > 2 && !memcmp(text.buf + text.len - 2, ".0", 2)) text.len -= 2;
        gp_text_part(&o->text, text);
        return;
    }
    if (o->failed) return;
    o->failed = true;
    gp_json_say_path(&o->trouble, o->at);
    gp_json_say(&o->trouble, " vaut ");
    gp_text_part(&o->trouble, text);
    gp_json_say(&o->trouble, ", que le JSON ne sait pas écrire");
}

static void gp_json_write_date(gp_json_out *o, const int64_t *part) {
    char text[160];
    int len = snprintf(text, sizeof text, "\"%04lld-%02lld-%02lldT%02lld:%02lld:%02lld\"", (long long)part[0], (long long)part[1],
                       (long long)part[2], (long long)part[3], (long long)part[4], (long long)part[5]);
    gp_text_add(&o->text, text, len);
}

// Le texte obtenu ; NULL après une erreur.
static gp_string *gp_json_result(gp_json_out *o) {
    gp_string *s = o->failed ? NULL : gp_json_new_string(o->text.data, o->text.len);
    free(o->text.data);
    gp_json_keep(o->trouble);
    return s;
}
