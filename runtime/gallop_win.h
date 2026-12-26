// Les fenêtres et les sons, pour runtime/graphics.gp. SDL3 s'en charge ; elle n'est chargée que si une fenêtre ou un son sert vraiment.
// Aucun de ses fichiers n'est nécessaire pour construire un programme : ce qu'il en faut est recopié ici.

typedef union {             // SDL_Event, dans SDL_events.h
    uint32_t type;
    struct { uint32_t type, reserved; uint64_t time; uint32_t window, which; int scancode; uint32_t key; uint16_t mod, raw; bool down, repeat; } key;
    struct { uint32_t type, reserved; uint64_t time; uint32_t window; const char *text; } text;
    struct { uint32_t type, reserved; uint64_t time; uint32_t window, which, state; float x, y, dx, dy; } motion;
    struct { uint32_t type, reserved; uint64_t time; uint32_t window, which; uint8_t button; bool down; uint8_t clicks, padding; float x, y; } button;
    struct { uint32_t type, reserved; uint64_t time; uint32_t window, which; float x, y; int direction; float mouse_x, mouse_y; } wheel;
    uint8_t room[256];
} gp_event;

typedef struct { int format, channels, freq; } gp_audio_spec;
typedef struct { int x, y, w, h; } gp_rect;
typedef struct { const char *name, *pattern; } gp_filter;
typedef void (*gp_chosen)(void *, const char *const *, int);

static struct {
    void *lib;
    bool (*SDL_Init)(uint32_t);
    const char *(*SDL_GetError)(void);
    bool (*SDL_SetHint)(const char *, const char *);
    bool (*SDL_SetAppMetadata)(const char *, const char *, const char *);
    void *(*SDL_CreateWindow)(const char *, int, int, uint64_t);
    void (*SDL_DestroyWindow)(void *);
    uint32_t (*SDL_GetWindowID)(void *);
    bool (*SDL_GetWindowSize)(void *, int *, int *);
    bool (*SDL_GetWindowSizeInPixels)(void *, int *, int *);
    bool (*SDL_SetWindowFullscreen)(void *, bool);
    bool (*SDL_SetWindowTitle)(void *, const char *);
    void *(*SDL_GetWindowSurface)(void *);
    bool (*SDL_UpdateWindowSurface)(void *);
    void *(*SDL_CreateSurfaceFrom)(int, int, int, void *, int);
    void (*SDL_DestroySurface)(void *);
    bool (*SDL_SetSurfaceBlendMode)(void *, uint32_t);
    bool (*SDL_BlitSurface)(void *, const gp_rect *, void *, const gp_rect *);
    bool (*SDL_FillSurfaceRect)(void *, const gp_rect *, uint32_t);
    bool (*SDL_StartTextInput)(void *);
    bool (*SDL_PollEvent)(gp_event *);
    bool (*SDL_WaitEventTimeout)(gp_event *, int32_t);
    char *(*SDL_GetClipboardText)(void);
    bool (*SDL_SetClipboardText)(const char *);
    void (*SDL_ShowOpenFileDialog)(gp_chosen, void *, void *, const gp_filter *, int, const char *, bool);
    void (*SDL_ShowSaveFileDialog)(gp_chosen, void *, void *, const gp_filter *, int, const char *);
    void (*SDL_ShowOpenFolderDialog)(gp_chosen, void *, void *, const char *, bool);
    void (*SDL_free)(void *);
    uint32_t (*SDL_GetPrimaryDisplay)(void);
    bool (*SDL_GetDisplayUsableBounds)(uint32_t, gp_rect *);
    bool (*SDL_LoadWAV)(const char *, gp_audio_spec *, uint8_t **, uint32_t *);
    uint32_t (*SDL_OpenAudioDevice)(uint32_t, const gp_audio_spec *);
    void *(*SDL_CreateAudioStream)(const gp_audio_spec *, const gp_audio_spec *);
    void (*SDL_DestroyAudioStream)(void *);
    bool (*SDL_BindAudioStream)(uint32_t, void *);
    bool (*SDL_PutAudioStreamData)(void *, const void *, int);
    bool (*SDL_FlushAudioStream)(void *);
    int (*SDL_GetAudioStreamAvailable)(void *);
    bool (*SDL_SetAudioStreamGain)(void *, float);
    bool (*SDL_SetAudioStreamGetCallback)(void *, void (*)(void *, void *, int, int), void *);
} gp_sdl;

static bool gp_sdl_find(void) {
    static const char *const names[] = {"libSDL3.so.0", "libSDL3.so", "libSDL3.0.dylib"};
    if (gp_sdl.lib) return true;
    void *lib = gp_draw_open(names, 3);
    if (!lib) return gp_draw_fail("les fenêtres et les sons demandent SDL3, qui n'est pas installée (sudo apt install libsdl3-0)");
    #define GP_SDL(name) if (!(*(void **)&gp_sdl.name = dlsym(lib, #name))) return gp_draw_fail("cette version de SDL3 ne convient pas : " #name " y manque")
    GP_SDL(SDL_Init); GP_SDL(SDL_GetError); GP_SDL(SDL_SetHint); GP_SDL(SDL_SetAppMetadata); GP_SDL(SDL_CreateWindow); GP_SDL(SDL_DestroyWindow);
    GP_SDL(SDL_GetWindowID); GP_SDL(SDL_GetWindowSize); GP_SDL(SDL_GetWindowSizeInPixels); GP_SDL(SDL_SetWindowFullscreen); GP_SDL(SDL_SetWindowTitle);
    GP_SDL(SDL_GetWindowSurface); GP_SDL(SDL_UpdateWindowSurface); GP_SDL(SDL_CreateSurfaceFrom); GP_SDL(SDL_DestroySurface); GP_SDL(SDL_SetSurfaceBlendMode);
    GP_SDL(SDL_BlitSurface); GP_SDL(SDL_FillSurfaceRect); GP_SDL(SDL_StartTextInput); GP_SDL(SDL_PollEvent); GP_SDL(SDL_GetClipboardText); GP_SDL(SDL_free);
    GP_SDL(SDL_WaitEventTimeout); GP_SDL(SDL_SetClipboardText); GP_SDL(SDL_ShowOpenFileDialog); GP_SDL(SDL_ShowSaveFileDialog);
    GP_SDL(SDL_ShowOpenFolderDialog);
    GP_SDL(SDL_GetPrimaryDisplay); GP_SDL(SDL_GetDisplayUsableBounds); GP_SDL(SDL_LoadWAV); GP_SDL(SDL_OpenAudioDevice); GP_SDL(SDL_CreateAudioStream);
    GP_SDL(SDL_DestroyAudioStream); GP_SDL(SDL_BindAudioStream); GP_SDL(SDL_PutAudioStreamData); GP_SDL(SDL_FlushAudioStream);
    GP_SDL(SDL_GetAudioStreamAvailable); GP_SDL(SDL_SetAudioStreamGain); GP_SDL(SDL_SetAudioStreamGetCallback);
    #undef GP_SDL
    gp_sdl.SDL_SetHint("SDL_NO_SIGNAL_HANDLERS", "1");      // Ctrl+C dans le terminal arrête le programme, comme d'habitude
    gp_sdl.lib = lib;
    return true;
}
static bool gp_sdl_load(void) {
    gp_enter_common();
    bool good = gp_sdl_find();
    gp_leave_common();
    return good;
}

// --- Fenêtres ---

#define GP_KEYS 32

// Ce que l'utilisateur a fait pendant une image.
typedef struct gp_inputs {
    uint32_t pressed[GP_KEYS];
    char *typed;
    double wheel;
    uint32_t clicked, released;
    int clicks;                 // du bouton gauche, de suite au même endroit
} gp_inputs;

typedef struct GpWindow {
    GpImage *canvas;            // celui de l'objet Gallop, qui vit plus longtemps qu'elle
    void *handle;               // NULL une fois fermée
    uint32_t id;
    bool is_closing, is_full;
    bool is_far;                // reçue par une autre tâche, qui ne peut rien y dessiner
    double left, top;           // où commence le dessin, en pixels de l'écran : la fenêtre n'a pas toujours ses proportions
    uint32_t down[GP_KEYS], buttons;
    double mouse_x, mouse_y;
    gp_inputs now, coming;      // depuis l'image d'avant ; et ce qu'une autre fenêtre a lu entre-temps, pour la prochaine
    int quiet;                  // les images montrées depuis le dernier geste de l'utilisateur
    double shown, next;         // l'heure de la dernière image, et celle de la prochaine
    char *title;
    struct GpWindow *following;
} GpWindow;

static GpWindow *gp_windows;

static void gp_window_type(gp_inputs *in, const char *text) {
    size_t old = in->typed ? strlen(in->typed) : 0, n = strlen(text);
    in->typed = gp_draw_room(in->typed, old + n + 1);
    memcpy(in->typed + old, text, n + 1);
}

// Ce qui attendait devient ce que voit le programme.
static void gp_window_take(GpWindow *w) {
    char *typed = w->now.typed;
    w->now = w->coming;
    memset(&w->coming, 0, sizeof w->coming);
    if (typed) typed[0] = 0;
    w->coming.typed = typed;
}

static double gp_win_now(void) {
    struct timespec t;
    clock_gettime(CLOCK_MONOTONIC, &t);
    return (double)t.tv_sec + (double)t.tv_nsec / 1e9;
}

static bool gp_key_has(const uint32_t *keys, uint32_t key) {
    for (int i = 0; i < GP_KEYS; i++) if (keys[i] == key) return true;
    return false;
}

static void gp_key_set(uint32_t *keys, uint32_t key, bool is_in) {
    if (gp_key_has(keys, key) == is_in) return;
    for (int i = 0; i < GP_KEYS; i++)
        if (keys[i] == (is_in ? 0 : key)) {
            keys[i] = is_in ? key : 0;
            return;
        }
}

// Le pavé numérique, et les touches qui existent en double, comptent comme les autres.
static uint32_t gp_key_plain(uint32_t key) {
    if (key >= 'A' && key <= 'Z') return key + 32;
    if (key >= 0x40000059 && key <= 0x40000061) return key - 0x40000059 + '1';
    switch (key) {
        case 0x40000062: return '0';
        case 0x40000058: return 13;
        case 0x400000E4: return 0x400000E0;
        case 0x400000E5: return 0x400000E1;
        case 0x400000E6: return 0x400000E2;
        default: return key;
    }
}

// Donne au dessin la taille de la fenêtre, en gardant ses proportions.
static void gp_window_fit(GpWindow *w) {
    int pw = 0, ph = 0;
    if (!gp_sdl.SDL_GetWindowSizeInPixels(w->handle, &pw, &ph) || pw < 1 || ph < 1) return;
    GpImage *c = w->canvas;
    double scale = fmin((double)pw / c->width, (double)ph / c->height);
    int rw = (int)fmax(1, round(c->width * scale)), rh = (int)fmax(1, round(c->height * scale));
    if (rw > GP_LARGEST || rh > GP_LARGEST) return;
    gp_image_resize(c, rw, rh);
    w->left = floor((pw - rw) / 2.0);
    w->top = floor((ph - rh) / 2.0);
}

static void gp_window_aim(GpWindow *w, float x, float y) {
    int ww = 1, wh = 1, pw = 1, ph = 1;
    gp_sdl.SDL_GetWindowSize(w->handle, &ww, &wh);
    gp_sdl.SDL_GetWindowSizeInPixels(w->handle, &pw, &ph);
    w->mouse_x = floor((x * pw / fmax(ww, 1) - w->left) / w->canvas->scale);
    w->mouse_y = floor((y * ph / fmax(wh, 1) - w->top) / w->canvas->scale);
}

// Lit tout ce que l'utilisateur vient de faire. S'il n'a rien fait, attend son prochain geste, au plus `wait` millisecondes.
static bool gp_window_events(int32_t wait) {
    gp_event e;
    memset(&e, 0, sizeof e);
    bool any = false;
    while (wait && !any ? gp_sdl.SDL_WaitEventTimeout(&e, wait) : gp_sdl.SDL_PollEvent(&e)) {
        any = true;
        for (GpWindow *all = gp_windows; all; all = all->following) all->quiet = 0;
        GpWindow *w = gp_windows;
        while (w && w->id != e.key.window) w = w->following;     // toutes ces formes d'événement commencent de même
        if (e.type == 0x100) for (GpWindow *all = gp_windows; all; all = all->following) all->is_closing = true;
        if (!w || !w->handle) continue;
        switch (e.type) {
            case 0x210: w->is_closing = true; break;
            case 0x20F: memset(w->down, 0, sizeof w->down); w->buttons = 0; break;      // elle n'est plus au premier plan
            case 0x300:
            case 0x301:
                if (e.type == 0x300 && !e.key.repeat) gp_key_set(w->coming.pressed, gp_key_plain(e.key.key), true);
                if (e.type == 0x300 && e.key.repeat) gp_key_set(w->coming.pressed, gp_key_plain(e.key.key) | 0x20000000, true);    // pour wasTyped
                gp_key_set(w->down, gp_key_plain(e.key.key), e.type == 0x300);
                break;
            case 0x303: gp_window_type(&w->coming, e.text.text); break;
            case 0x400: gp_window_aim(w, e.motion.x, e.motion.y); break;
            case 0x401:
            case 0x402:
                gp_window_aim(w, e.button.x, e.button.y);
                if (e.button.button > 5) break;
                if (e.type == 0x401 && e.button.button == 1) w->coming.clicks = e.button.clicks;
                if (e.type == 0x401) w->buttons |= 1u << e.button.button, w->coming.clicked |= 1u << e.button.button;
                else w->buttons &= ~(1u << e.button.button), w->coming.released |= 1u << e.button.button;
                break;
            case 0x403: w->coming.wheel += e.wheel.y; break;
        }
    }
    return any;
}

static void gp_window_close(GpWindow *w) {
    if (!w->handle) return;
    gp_sdl.SDL_DestroyWindow(w->handle);
    w->handle = NULL;
}

static void gp_window_free(GpWindow *w) {
    gp_window_close(w);
    for (GpWindow **p = &gp_windows; *p; p = &(*p)->following)
        if (*p == w) {
            *p = w->following;
            break;
        }
    free(w->now.typed);
    free(w->coming.typed);
    free(w->title);
    free(w);
}

// Montre le dessin : l'image peut être plus petite que la fenêtre, avec du noir de chaque côté.
static void gp_window_paint(GpWindow *w) {
    void *screen = gp_sdl.SDL_GetWindowSurface(w->handle);
    void *drawing = screen ? gp_sdl.SDL_CreateSurfaceFrom(w->canvas->w, w->canvas->h, 0x16161804, w->canvas->pixels, w->canvas->w * 4) : NULL;
    if (!drawing) return;
    gp_rect place = {(int)w->left, (int)w->top, w->canvas->w, w->canvas->h};
    if (w->left > 0 || w->top > 0) gp_sdl.SDL_FillSurfaceRect(screen, NULL, 0);
    gp_sdl.SDL_SetSurfaceBlendMode(drawing, 0);
    gp_sdl.SDL_BlitSurface(drawing, NULL, screen, &place);
    gp_sdl.SDL_DestroySurface(drawing);
    gp_sdl.SDL_UpdateWindowSurface(w->handle);
}

#ifdef GP_TASKS
static void *gp_share_GpWindow(void *window) {
    GpWindow *w = calloc(1, sizeof *w);
    if (!w) gp_panic(NULL, "mémoire insuffisante");
    w->canvas = ((GpWindow *)window)->canvas;
    w->is_far = true;
    return w;
}
#endif

static GpWindow *gp_window_open(GpImage *canvas, const char *title) {
    if (gp_is_task()) return gp_draw_fail("une fenêtre s'ouvre dans le programme principal, pas dans une tâche");
    if (!gp_sdl_load()) return NULL;
    if (!gp_windows) {
        gp_sdl.SDL_SetAppMetadata(title, NULL, NULL);
        if (!gp_sdl.SDL_Init(0x20)) return gp_draw_fail("impossible d'ouvrir une fenêtre : %.300s ; ce programme a-t-il un écran ?", gp_sdl.SDL_GetError());
    }
    double fit = 1;
    gp_rect room;
    if (gp_sdl.SDL_GetDisplayUsableBounds(gp_sdl.SDL_GetPrimaryDisplay(), &room) && room.w > 0 && room.h > 0)
        fit = fmin(1, fmin((double)room.w / canvas->width, (double)room.h / canvas->height));      // plus grande que l'écran, elle en sortirait
    void *handle = gp_sdl.SDL_CreateWindow(title, (int)fmax(1, canvas->width * fit), (int)fmax(1, canvas->height * fit), 0x20 | 0x2000);
    if (!handle) return gp_draw_fail("impossible d'ouvrir une fenêtre : %.300s", gp_sdl.SDL_GetError());
    GpWindow *w = calloc(1, sizeof *w);
    if (!w) gp_panic(NULL, "mémoire insuffisante");
    w->canvas = canvas;
    w->handle = handle;
    w->id = gp_sdl.SDL_GetWindowID(handle);
    w->title = strdup(title);
    w->mouse_x = w->mouse_y = -1;
    w->following = gp_windows;
    gp_windows = w;
    gp_sdl.SDL_StartTextInput(handle);
    gp_window_fit(w);
    gp_window_events(0);
    return w;
}

// Montre l'image, attend le moment de la suivante, puis lit le clavier et la souris. Donne les secondes passées depuis l'image d'avant.
static double gp_window_show(GpWindow *w, const char *title, bool is_full) {
    if (w->is_far) gp_panic(gp_site, "une fenêtre ne se dessine que dans le programme principal ; cette tâche n'en a qu'une copie");
    fflush(stdout);
    if (w->handle) {
        if (strcmp(title, w->title)) {
            free(w->title);
            w->title = strdup(title);
            gp_sdl.SDL_SetWindowTitle(w->handle, title);
        }
        if (is_full != w->is_full) gp_sdl.SDL_SetWindowFullscreen(w->handle, w->is_full = is_full);
        gp_window_paint(w);
    }
    double now = gp_win_now();
    if (w->next > now) {
        struct timespec pause = {0, (long)(fmin(w->next - now, 0.1) * 1e9)};
        while (nanosleep(&pause, &pause) && errno == EINTR) {}
        now = gp_win_now();
    }
    w->next = fmax(w->next + 1 / 60.0, now + 1 / 120.0);        // en retard, on repart d'ici au lieu de courir après
    double elapsed = w->shown > 0 ? fmin(now - w->shown, 0.1) : 0;
    w->shown = now;
    if (w->handle) {
        w->quiet++;
        gp_window_events(0);
        gp_window_fit(w);
    }
    gp_window_take(w);
    return elapsed;
}

// Dort jusqu'au prochain geste de l'utilisateur, au plus `seconds`. Un geste peut changer l'image suivante et celle d'après : tant
// qu'elles ne sont pas montrées, il n'y a pas à attendre.
static bool gp_window_wait(GpWindow *w, double seconds) {
    if (!w->handle || w->is_far || w->is_closing || w->quiet < 3 || !(seconds > 0)) return false;
    fflush(stdout);
    if (!gp_window_events((int32_t)fmin(ceil(seconds * 1000), 1e9))) return false;
    gp_window_fit(w);
    gp_window_take(w);
    return true;
}

static bool gp_window_is_open(GpWindow *w) { return w->handle && !w->is_closing; }
static bool gp_window_is_down(GpWindow *w, int64_t key) { return gp_key_has(w->down, (uint32_t)key); }
static bool gp_window_was_pressed(GpWindow *w, int64_t key) { return gp_key_has(w->now.pressed, (uint32_t)key); }
static const char *gp_window_typed(GpWindow *w) { return w->now.typed ? w->now.typed : ""; }
static int gp_window_mouse_x(GpWindow *w) { return (int)w->mouse_x; }
static int gp_window_mouse_y(GpWindow *w) { return (int)w->mouse_y; }
static double gp_window_wheel(GpWindow *w) { return w->now.wheel; }

// what : 0, ce bouton est enfoncé ; 1, il vient de l'être ; 2, il vient d'être relâché.
static bool gp_window_mouse(GpWindow *w, int64_t button, int64_t what) {
    return (what == 0 ? w->buttons : what == 1 ? w->now.clicked : w->now.released) >> button & 1;
}

static const char *gp_window_clipboard(GpWindow *w) {
    static char kept[65536];
    char *text = w->handle ? gp_sdl.SDL_GetClipboardText() : NULL;
    kept[0] = 0;
    if (text && strlen(text) < sizeof kept) strcpy(kept, text);
    if (text) gp_sdl.SDL_free(text);
    return kept;
}

static int gp_window_clicks(GpWindow *w) { return w->now.clicks; }

static void gp_window_copy(GpWindow *w, const char *text) { if (w->handle) gp_sdl.SDL_SetClipboardText(text); }

// Le choix d'un fichier. Le système répond quand il veut, parfois depuis une autre tâche à lui, et peut-être après que le programme a
// cessé d'attendre : le dernier des deux libère cette demande.
typedef struct {
    int state;                  // 0 : pas encore de réponse ; 1 : la voici ; 2 : plus personne ne l'attend
    char *path;                 // "" : l'utilisateur a renoncé ; NULL : ce choix n'a pas pu s'ouvrir
    char error[200];
    char *name, *pattern, *label;   // lus par SDL jusqu'à la réponse
    gp_filter filter;
} gp_request;

static void gp_request_free(gp_request *r) {
    free(r->path);
    free(r->name);
    free(r->pattern);
    free(r->label);
    free(r);
}

static void gp_request_answer(void *request, const char *const *files, int filter) {
    gp_request *r = request;
    if (files) r->path = strdup(files[0] ? files[0] : "");
    else snprintf(r->error, sizeof r->error, "%.199s", gp_sdl.SDL_GetError());
    if (__atomic_exchange_n(&r->state, 1, __ATOMIC_ACQ_REL) == 2) gp_request_free(r);
}

// kind : 0, un fichier qui existe ; 1, un fichier à écrire ; 2, un dossier. Donne "" si l'utilisateur renonce, NULL si rien ne s'ouvre.
static const char *gp_window_choose(GpWindow *w, int64_t kind, const char *name, const char *endings, const char *label) {
    static char *kept;
    if (w->is_far) gp_panic(gp_site, "un fichier ne se choisit que dans le programme principal ; cette tâche n'a qu'une copie de la fenêtre");
    if (!w->handle || w->is_closing) return "";
    fflush(stdout);
    gp_request *r = calloc(1, sizeof *r);
    if (!r) gp_panic(NULL, "mémoire insuffisante");
    r->name = strdup(name);
    r->pattern = strdup(endings);
    r->label = strdup(label);
    r->filter = (gp_filter){r->label, r->pattern};
    const char *place = *name ? r->name : NULL;
    if (kind == 0) gp_sdl.SDL_ShowOpenFileDialog(gp_request_answer, r, w->handle, *endings ? &r->filter : NULL, *endings ? 1 : 0, place, false);
    else if (kind == 1) gp_sdl.SDL_ShowSaveFileDialog(gp_request_answer, r, w->handle, NULL, 0, place);
    else gp_sdl.SDL_ShowOpenFolderDialog(gp_request_answer, r, w->handle, place, false);
    while (!__atomic_load_n(&r->state, __ATOMIC_ACQUIRE) && !w->is_closing) {   // la fenêtre reste dessinée pendant ce temps
        gp_window_events(30);
        gp_window_fit(w);
        gp_window_paint(w);
    }
    bool is_answered = __atomic_exchange_n(&r->state, 2, __ATOMIC_ACQ_REL) == 1, is_failed = is_answered && !r->path;
    free(kept);
    kept = strdup(is_answered && r->path ? r->path : "");
    if (is_failed) gp_draw_fail("impossible d'ouvrir le choix d'un fichier : %.190s", r->error);
    if (is_answered) gp_request_free(r);
    // Ce que l'utilisateur a tapé et cliqué pendant ce choix ne s'adressait pas au programme.
    gp_window_take(w);
    gp_window_take(w);
    memset(w->down, 0, sizeof w->down);
    w->buttons = 0;
    w->quiet = 0;
    w->shown = 0;
    return is_failed ? NULL : kept;
}

// --- Sons ---

// La carte son sert à toutes les tâches : on n'y touche qu'entre gp_enter_common et gp_leave_common.
typedef struct GpSound {
    int owners;                 // les objets Gallop qui le désignent
    int uses;                   // eux, et chaque lecture en cours
    gp_audio_spec spec;
    uint8_t *data;
    int size;
} GpSound;

typedef struct gp_play {
    void *stream;
    GpSound *sound;
    bool is_loop;
    struct gp_play *following;
} gp_play;

static gp_play *gp_plays;
static uint32_t gp_audio;       // la sortie du son ; 0 : pas encore ouverte, ou impossible

static void gp_sound_forget(GpSound *s) {
    if (--s->uses) return;
    gp_sdl.SDL_free(s->data);
    free(s);
}

// Oublie les lectures finies, et celles de `stopped`.
static void gp_sound_sweep(GpSound *stopped, bool only_loops) {
    for (gp_play **p = &gp_plays; *p;) {
        gp_play *play = *p;
        bool is_stopped = play->sound == stopped && (play->is_loop || !only_loops);
        if (!is_stopped && (play->is_loop || gp_sdl.SDL_GetAudioStreamAvailable(play->stream) > 0)) {
            p = &play->following;
            continue;
        }
        *p = play->following;
        gp_sdl.SDL_DestroyAudioStream(play->stream);
        gp_sound_forget(play->sound);
        free(play);
    }
}

static GpSound *gp_sound_read(const char *path) {
    if (!gp_sdl_load()) return NULL;
    if (access(path, R_OK)) return gp_draw_fail("impossible de lire le son « %.300s » : %s", path, errno == ENOENT ? "ce fichier n'existe pas" : strerror(errno));
    GpSound *s = calloc(1, sizeof *s);
    if (!s) gp_panic(NULL, "mémoire insuffisante");
    uint32_t size = 0;
    if (!gp_sdl.SDL_LoadWAV(path, &s->spec, &s->data, &size) || size > INT32_MAX) {
        gp_sdl.SDL_free(s->data);
        free(s);
        return gp_draw_fail("« %.300s » n'est pas un son .wav : %.150s", path, gp_sdl.SDL_GetError());
    }
    s->size = (int)size;
    s->uses = s->owners = 1;
    return s;
}

#ifdef GP_TASKS
static void *gp_share_GpSound(void *sound) {
    GpSound *s = sound;
    gp_enter_common();
    s->uses++;
    s->owners++;
    gp_leave_common();
    return s;
}
#endif

static void gp_sound_free(GpSound *s) {
    gp_enter_common();
    if (!--s->owners) gp_sound_sweep(s, true);  // un son qui tourne en boucle s'arrête avec l'objet ; les autres finissent
    gp_sound_forget(s);
    gp_leave_common();
}

static void gp_sound_again(void *sound, void *stream, int more, int total) {
    GpSound *s = sound;
    for (int given = 0; given < more && s->size; given += s->size) gp_sdl.SDL_PutAudioStreamData(stream, s->data, s->size);
}

static void gp_sound_start(GpSound *s, double volume, bool is_loop) {
    static bool is_told;
    gp_sound_sweep(is_loop ? s : NULL, true);
    if (!gp_audio && !is_told && gp_sdl.SDL_Init(0x10)) gp_audio = gp_sdl.SDL_OpenAudioDevice(0xFFFFFFFF, NULL);
    if (!gp_audio) {            // un jeu reste jouable sans le son
        if (!is_told) fprintf(stderr, "pas de son : %s\n", gp_sdl.SDL_GetError());
        is_told = true;
        return;
    }
    void *stream = gp_sdl.SDL_CreateAudioStream(&s->spec, &s->spec);
    gp_play *play = calloc(1, sizeof *play);
    if (!stream || !play) gp_panic(NULL, "mémoire insuffisante");
    *play = (gp_play){stream, s, is_loop, gp_plays};
    gp_plays = play;
    s->uses++;
    gp_sdl.SDL_SetAudioStreamGain(stream, (float)fmin(fmax(volume, 0), 10));
    if (is_loop) gp_sdl.SDL_SetAudioStreamGetCallback(stream, gp_sound_again, s);
    else {
        gp_sdl.SDL_PutAudioStreamData(stream, s->data, s->size);
        gp_sdl.SDL_FlushAudioStream(stream);
    }
    gp_sdl.SDL_BindAudioStream(gp_audio, stream);
}

static void gp_sound_play(GpSound *s, double volume, bool is_loop) {
    gp_enter_common();
    gp_sound_start(s, volume, is_loop);
    gp_leave_common();
}

static void gp_sound_stop(GpSound *s) {
    gp_enter_common();
    gp_sound_sweep(s, false);
    gp_leave_common();
}

static bool gp_sound_is_playing(GpSound *s) {
    bool found = false;
    gp_enter_common();
    gp_sound_sweep(NULL, true);
    for (gp_play *p = gp_plays; p; p = p->following) found |= p->sound == s;
    gp_leave_common();
    return found;
}
