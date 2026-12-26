// Joue le rôle de l'utilisateur : ajoute des événements à ceux que SDL a reçus. tests/fenetre.py s'en sert sans écran.
#include <dlfcn.h>

static void *sdl(const char *name) { return dlsym(dlopen("libSDL3.so.0", RTLD_NOW), name); }

static uint32_t window_of(int64_t rank) { // la dernière ouverte est la plus grande
    uint32_t id = 0, wanted = 0;
    for (id = 1; id < 1000; id++) if (((void *(*)(uint32_t))sdl("SDL_GetWindowFromID"))(id) && !rank--) wanted = id;
    return wanted;
}

typedef union {
    uint32_t type;
    struct { uint32_t type, reserved; uint64_t time; uint32_t window, which; int32_t a; uint32_t b; uint16_t c, d; bool e, f; } key;
    struct { uint32_t type, reserved; uint64_t time; uint32_t window; const char *text; } text;
    struct { uint32_t type, reserved; uint64_t time; uint32_t window, which, state; float x, y; } motion;
    struct { uint32_t type, reserved; uint64_t time; uint32_t window, which; uint8_t button; bool down; uint8_t clicks; float x, y; } button;
    struct { uint32_t type, reserved; uint64_t time; uint32_t window, which; float x, y; } wheel;
    uint8_t room[256];
} event;

static void push(event *e, uint32_t type, int64_t rank) {
    e->type = type;
    e->key.window = window_of(rank);
    ((bool (*)(event *))sdl("SDL_PushEvent"))(e);
}

static void pousse_touche(int64_t rang, int64_t touche, bool enfonce, bool repete) {
    event e = {0};
    e.key.b = (uint32_t)touche;
    e.key.e = enfonce;
    e.key.f = repete;
    push(&e, enfonce ? 0x300 : 0x301, rang);
}

static void pousse_texte(int64_t rang, const char *texte) {
    static char kept[16][200];      // SDL ne copie pas le texte
    static int next;
    event e = {0};
    e.text.text = strcpy(kept[next = (next + 1) % 16], texte);
    push(&e, 0x303, rang);
}

static void pousse_souris(int64_t rang, double x, double y) {
    event e = {0};
    e.motion.x = (float)x, e.motion.y = (float)y;
    push(&e, 0x400, rang);
}

static void pousse_bouton(int64_t rang, int64_t bouton, bool enfonce, double x, double y) {
    event e = {0};
    e.button.button = (uint8_t)bouton, e.button.down = enfonce, e.button.x = (float)x, e.button.y = (float)y;
    push(&e, enfonce ? 0x401 : 0x402, rang);
}

// Le énième clic de suite au même endroit.
static void pousse_clic(int64_t rang, int64_t nombre, double x, double y) {
    event e = {0};
    e.button.button = 1, e.button.down = true, e.button.clicks = (uint8_t)nombre, e.button.x = (float)x, e.button.y = (float)y;
    push(&e, 0x401, rang);
    e.button.down = false;
    push(&e, 0x402, rang);
}

static void pousse_molette(int64_t rang, double y) {
    event e = {0};
    e.wheel.y = (float)y;
    push(&e, 0x403, rang);
}

static void pousse_autre(int64_t rang, int64_t type) {
    event e = {0};
    push(&e, (uint32_t)type, rang);
}

static void change_taille(int64_t rang, int64_t largeur, int64_t hauteur) {
    void *w = ((void *(*)(uint32_t))sdl("SDL_GetWindowFromID"))(window_of(rang));
    ((bool (*)(void *, int, int))sdl("SDL_SetWindowSize"))(w, (int)largeur, (int)hauteur);
    ((bool (*)(void *))sdl("SDL_SyncWindow"))(w);
}

static const char *titre(int64_t rang) {
    void *w = ((void *(*)(uint32_t))sdl("SDL_GetWindowFromID"))(window_of(rang));
    return ((const char *(*)(void *))sdl("SDL_GetWindowTitle"))(w);
}

// Ce que montre la fenêtre à cet endroit : 0xRRGGBB.
static int64_t ecran(int64_t rang, int64_t x, int64_t y) {
    void *w = ((void *(*)(uint32_t))sdl("SDL_GetWindowFromID"))(window_of(rang));
    uint8_t r = 0, g = 0, b = 0, a;
    ((bool (*)(void *, int, int, uint8_t *, uint8_t *, uint8_t *, uint8_t *))sdl("SDL_ReadSurfacePixel"))(((void *(*)(void *))sdl("SDL_GetWindowSurface"))(w), (int)x, (int)y, &r, &g, &b, &a);
    return r << 16 | g << 8 | b;
}

static bool est_plein(int64_t rang) {
    void *w = ((void *(*)(uint32_t))sdl("SDL_GetWindowFromID"))(window_of(rang));
    return ((uint64_t (*)(void *))sdl("SDL_GetWindowFlags"))(w) & 1;
}

static const char *copie(void) {
    static char kept[1000];
    char *text = ((char *(*)(void))sdl("SDL_GetClipboardText"))();
    snprintf(kept, sizeof kept, "%s", text);
    ((void (*)(void *))sdl("SDL_free"))(text);
    return kept;
}

static void colle(const char *texte) { ((bool (*)(const char *))sdl("SDL_SetClipboardText"))(texte); }
