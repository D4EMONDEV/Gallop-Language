// Le dessin, pour runtime/graphics.gp : des formes, des textes et des images dans un tableau de pixels, avec ou sans fenêtre.
// Ce fichier ne s'ajoute qu'aux programmes qui dessinent.
#include <dirent.h>
#include <dlfcn.h>
#include <errno.h>
#include <stdarg.h>
#include <sys/stat.h>

typedef struct GpImage {
    int w, h;                           // en pixels de l'écran
    int width, height;                  // la taille que voit le programme
    double scale;                       // pixels de l'écran pour un pixel du programme : 2 sur un écran très fin
    uint32_t *pixels;                   // 0xAARRGGBB, où les couleurs sont déjà multipliées par l'opacité
    struct GpImage *half, *sized;       // la même deux fois plus petite, et à la dernière taille montrée ; oubliées si elle change
} GpImage;

GP_LOCAL char gp_draw_error[500];

static void *gp_draw_fail(const char *format, ...) {
    va_list args;
    va_start(args, format);
    vsnprintf(gp_draw_error, sizeof gp_draw_error, format, args);
    va_end(args);
    return NULL;
}

static const char *gp_draw_problem(void) { return gp_draw_error; }

static void *gp_draw_room(void *old, size_t size) {
    void *p = realloc(old, size ? size : 1);
    if (!p) gp_panic(NULL, "mémoire insuffisante");
    return p;
}

// --- Images ---

#define GP_LARGEST 16384    // côté le plus grand d'une image

static void gp_image_free(GpImage *i) {
    if (!i) return;
    gp_image_free(i->half);
    gp_image_free(i->sized);
    free(i->pixels);
    free(i);
}

// Elle va changer : ce qui en a été tiré ne lui ressemblera plus.
static void gp_image_touch(GpImage *i) {
    gp_image_free(i->half);
    gp_image_free(i->sized);
    i->half = i->sized = NULL;
}

static GpImage *gp_image_new(int64_t width, int64_t height) {
    if (width < 1 || height < 1 || width > GP_LARGEST || height > GP_LARGEST)
        return gp_draw_fail("taille impossible : %lld x %lld ; chaque côté va de 1 à %d", (long long)width, (long long)height, GP_LARGEST);
    GpImage *i = calloc(1, sizeof *i);
    if (i) i->pixels = calloc((size_t)width * (size_t)height, sizeof *i->pixels);
    if (!i || !i->pixels) gp_panic(NULL, "mémoire insuffisante");
    i->w = i->width = (int)width;
    i->h = i->height = (int)height;
    i->scale = 1;
    return i;
}

#ifdef GP_TASKS
// Une autre tâche reçoit une copie de l'image.
static void *gp_share_GpImage(void *image) {
    const GpImage *from = image;
    GpImage *i = malloc(sizeof *i);
    size_t size = (size_t)from->w * (size_t)from->h * sizeof *from->pixels;
    uint32_t *pixels = malloc(size);
    if (!i || !pixels) gp_panic(NULL, "mémoire insuffisante");
    memcpy(pixels, from->pixels, size);
    *i = *from;
    i->pixels = pixels;
    i->half = i->sized = NULL;
    return i;
}
#endif

static int gp_image_width(GpImage *i) { return i->width; }
static int gp_image_height(GpImage *i) { return i->height; }

// c * a / 255, pour les quatre parties d'une couleur.
static inline uint32_t gp_shade(uint32_t c, uint32_t a) {
    uint32_t rb = (c & 0x00FF00FF) * a + 0x00800080, ag = (c >> 8 & 0x00FF00FF) * a + 0x00800080;
    rb = (rb + (rb >> 8 & 0x00FF00FF)) >> 8 & 0x00FF00FF;
    ag = (ag + (ag >> 8 & 0x00FF00FF)) & 0xFF00FF00;
    return rb | ag;
}

// Pose cette couleur sur ce pixel.
static inline void gp_put(uint32_t *to, uint32_t c) { *to = c >> 24 == 255 ? c : c + gp_shade(*to, 255 - (c >> 24)); }

// 0xRRGGBBAA, comme dans Gallop.
static uint32_t gp_color(int64_t c) {
    uint32_t a = (uint32_t)c & 255;
    return gp_shade(0xFF000000 | (uint32_t)(c >> 8 & 0xFFFFFF), a);
}

static int64_t gp_image_color(GpImage *i, int64_t x, int64_t y) {
    if (x < 0 || y < 0 || x >= i->width || y >= i->height) return 0;
    int px = (int)(((double)x + 0.5) * i->w / i->width), py = (int)(((double)y + 0.5) * i->h / i->height);
    uint32_t c = i->pixels[(size_t)py * (size_t)i->w + (size_t)px], a = c >> 24;
    if (!a) return 0;
    int64_t r = ((c >> 16 & 255) * 255 + a / 2) / a, g = ((c >> 8 & 255) * 255 + a / 2) / a, b = ((c & 255) * 255 + a / 2) / a;
    return r << 24 | g << 16 | b << 8 | a;
}

// Un rectangle de cette image, dans une nouvelle. Ce qui dépasse est transparent.
static GpImage *gp_image_part(GpImage *i, int64_t x, int64_t y, int64_t width, int64_t height) {
    GpImage *p = gp_image_new(width, height);
    if (!p) return NULL;
    if (x < -GP_LARGEST || y < -GP_LARGEST || x > GP_LARGEST || y > GP_LARGEST) return p;
    double sx = (double)i->w / i->width, sy = (double)i->h / i->height;
    int w = (int)round((double)width * sx), h = (int)round((double)height * sy), left = (int)round((double)x * sx), top = (int)round((double)y * sy);
    p->w = w > 0 ? w : 1;
    p->h = h > 0 ? h : 1;
    p->scale = i->scale;
    p->pixels = gp_draw_room(p->pixels, (size_t)p->w * (size_t)p->h * 4);
    for (int py = 0; py < p->h; py++)
        for (int px = 0; px < p->w; px++) {
            int fx = left + px, fy = top + py;
            bool is_in = fx >= 0 && fy >= 0 && fx < i->w && fy < i->h;
            p->pixels[(size_t)py * (size_t)p->w + (size_t)px] = is_in ? i->pixels[(size_t)fy * (size_t)i->w + (size_t)fx] : 0;
        }
    return p;
}

// --- Fichiers d'images : libpng pour .png, gdk-pixbuf pour les autres. Ces bibliothèques ne se chargent que si elles servent. ---

typedef struct { // png_image, dans png.h
    void *opaque;
    uint32_t version, width, height, format, flags, colormap_entries, warning_or_error;
    char message[64];
} gp_png;

static struct {
    void *lib;
    int (*png_image_begin_read_from_file)(gp_png *, const char *);
    int (*png_image_finish_read)(gp_png *, const void *, void *, int32_t, void *);
    int (*png_image_write_to_file)(gp_png *, const char *, int, const void *, int32_t, const void *);
    void (*png_image_free)(gp_png *);
} gp_libpng;

static void *gp_draw_open(const char *const *names, size_t n) {
    void *lib = NULL;
    for (size_t i = 0; !lib && i < n; i++) lib = dlopen(names[i], RTLD_NOW | RTLD_LOCAL);
    return lib;
}

static bool gp_png_find(void) {
    static const char *const names[] = {"libpng16.so.16", "libpng16.so", "libpng16.16.dylib"};
    if (gp_libpng.lib) return true;
    void *lib = gp_draw_open(names, 3);
    if (!lib) return gp_draw_fail("les images .png demandent libpng, qui n'est pas installée (sudo apt install libpng16-16)");
    #define GP_PNG(name) if (!(*(void **)&gp_libpng.name = dlsym(lib, #name))) return gp_draw_fail("cette version de libpng ne convient pas : " #name " y manque")
    GP_PNG(png_image_begin_read_from_file); GP_PNG(png_image_finish_read); GP_PNG(png_image_write_to_file); GP_PNG(png_image_free);
    #undef GP_PNG
    gp_libpng.lib = lib;
    return true;
}
static bool gp_png_load(void) {
    gp_enter_common();
    bool good = gp_png_find();
    gp_leave_common();
    return good;
}

// Des couleurs telles quelles à celles, déjà multipliées par l'opacité, de `pixels`.
static void gp_image_ready(GpImage *i) {
    for (size_t p = 0, n = (size_t)i->w * (size_t)i->h; p < n; p++) i->pixels[p] = gp_shade(i->pixels[p] | 0xFF000000, i->pixels[p] >> 24);
}

static GpImage *gp_png_read(const char *path) {
    if (!gp_png_load()) return NULL;
    gp_png png = {.version = 1};
    if (!gp_libpng.png_image_begin_read_from_file(&png, path)) return gp_draw_fail("impossible de lire l'image « %.300s » : %.64s", path, png.message);
    GpImage *i = gp_image_new(png.width, png.height);
    if (!i) {
        gp_libpng.png_image_free(&png);
        return NULL;
    }
    png.format = 0x13;      // bleu, vert, rouge, opacité
    if (!gp_libpng.png_image_finish_read(&png, NULL, i->pixels, 0, NULL)) {
        gp_image_free(i);
        return gp_draw_fail("impossible de lire l'image « %.300s » : %.64s", path, png.message);
    }
    gp_image_ready(i);
    return i;
}

// `side` : le côté de l'image, au plus ; 0 pour la lire à sa taille.
static GpImage *gp_photo_read(const char *path, int side) {
    static const char *const names[] = {"libgdk_pixbuf-2.0.so.0", "libgdk_pixbuf-2.0.0.dylib"};
    static void *found;
    gp_enter_common();
    if (!found) found = gp_draw_open(names, 2);
    void *lib = found;
    gp_leave_common();
    if (!lib) return gp_draw_fail("« %.300s » : seules les images .png se lisent sans gdk-pixbuf (sudo apt install libgdk-pixbuf-2.0-0)", path);
    struct { uint32_t domain; int code; char *message; } *error = NULL;
    void *(*read)(const char *, void *) = (void *(*)(const char *, void *))dlsym(lib, "gdk_pixbuf_new_from_file");
    void *(*read_small)(const char *, int, int, void *) = (void *(*)(const char *, int, int, void *))dlsym(lib, "gdk_pixbuf_new_from_file_at_size");
    void *(*measure)(const char *, int *, int *) = (void *(*)(const char *, int *, int *))dlsym(lib, "gdk_pixbuf_get_file_info");
    void *(*turn)(void *) = (void *(*)(void *))dlsym(lib, "gdk_pixbuf_apply_embedded_orientation");    // une photo prise debout
    void (*forget)(void *) = (void (*)(void *))dlsym(lib, "g_object_unref");
    void (*forget_error)(void *) = (void (*)(void *))dlsym(lib, "g_error_free");
    int (*width)(void *) = (int (*)(void *))dlsym(lib, "gdk_pixbuf_get_width"), (*height)(void *) = (int (*)(void *))dlsym(lib, "gdk_pixbuf_get_height");
    int (*row)(void *) = (int (*)(void *))dlsym(lib, "gdk_pixbuf_get_rowstride"), (*parts)(void *) = (int (*)(void *))dlsym(lib, "gdk_pixbuf_get_n_channels");
    const uint8_t *(*data)(void *) = (const uint8_t *(*)(void *))dlsym(lib, "gdk_pixbuf_read_pixels");
    if (!read || !read_small || !measure || !turn || !forget || !forget_error || !width || !height || !row || !parts || !data) return gp_draw_fail("cette version de gdk-pixbuf ne convient pas");
    int w = 0, h = 0;
    bool is_large = side && measure(path, &w, &h) && (w > side || h > side);
    void *raw = is_large ? read_small(path, side, side, &error) : read(path, &error);
    if (!raw) {
        gp_draw_fail("impossible de lire l'image « %.300s » : %.150s", path, error ? error->message : "raison inconnue");
        if (error) forget_error(error);
        return NULL;
    }
    void *photo = turn(raw);
    forget(raw);
    GpImage *i = photo ? gp_image_new(width(photo), height(photo)) : gp_draw_fail("mémoire insuffisante");
    if (i) {
        int n = parts(photo);
        for (int y = 0; y < i->h; y++) {
            const uint8_t *from = data(photo) + (size_t)y * (size_t)row(photo);
            for (int x = 0; x < i->w; x++, from += n)
                i->pixels[(size_t)y * (size_t)i->w + (size_t)x] = (uint32_t)(n > 3 ? from[3] : 255) << 24 | (uint32_t)from[0] << 16 | (uint32_t)from[1] << 8 | from[2];
        }
        gp_image_ready(i);
    }
    if (photo) forget(photo);
    return i;
}

static GpImage *gp_image_open(const char *path, int side) {
    uint8_t start[8] = {0};
    FILE *f = fopen(path, "rb");
    if (!f) return gp_draw_fail("impossible de lire l'image « %.300s » : %s", path, errno == ENOENT ? "ce fichier n'existe pas" : strerror(errno));
    size_t n = fread(start, 1, 8, f);
    fclose(f);
    return n == 8 && !memcmp(start, "\x89PNG\r\n\x1A\n", 8) ? gp_png_read(path) : gp_photo_read(path, side);
}

static GpImage *gp_image_read(const char *path) { return gp_image_open(path, 0); }


static bool gp_image_save(GpImage *i, const char *path) {
    if (!gp_png_load()) return false;
    uint32_t *plain = gp_draw_room(NULL, (size_t)i->w * (size_t)i->h * 4);
    bool is_full = true;
    for (size_t p = 0, n = (size_t)i->w * (size_t)i->h; p < n; p++) {
        uint32_t c = i->pixels[p], a = c >> 24;
        if (a && a < 255) c = a << 24 | ((c >> 16 & 255) * 255 + a / 2) / a << 16 | ((c >> 8 & 255) * 255 + a / 2) / a << 8 | ((c & 255) * 255 + a / 2) / a;
        if (a < 255) is_full = false;
        plain[p] = c;
    }
    if (is_full) {          // sans opacité, le fichier est plus petit
        uint8_t *to = (uint8_t *)plain;
        for (size_t p = 0, n = (size_t)i->w * (size_t)i->h; p < n; p++) {
            uint32_t c = plain[p];
            *to++ = (uint8_t)(c >> 16);
            *to++ = (uint8_t)(c >> 8);
            *to++ = (uint8_t)c;
        }
    }
    gp_png png = {.version = 1, .width = (uint32_t)i->w, .height = (uint32_t)i->h, .format = is_full ? 0x02 : 0x13};
    bool good = gp_libpng.png_image_write_to_file(&png, path, 0, plain, 0, NULL);
    if (!good) gp_draw_fail("impossible d'écrire l'image « %.300s » : %.64s", path, png.message);
    free(plain);
    return good;
}

// --- Remplir une forme, aux bords adoucis ---

// Les côtés d'une forme, en pixels de l'écran. Un point est dedans si la forme en fait le tour.
typedef struct { double x0, y0, x1, y1; } gp_edge;
GP_LOCAL struct {
    gp_edge *edges;
    size_t n, cap;
    float *cover;           // par pixel : ce que les côtés y changent. Toujours rempli de zéros entre deux formes.
    int *from, *to;         // par ligne : la partie touchée de `cover`
    size_t cover_cap, rows_cap;
} gp_shape;

static void gp_shape_clean(void) {
    free(gp_shape.edges);
    free(gp_shape.cover);
    free(gp_shape.from);
    free(gp_shape.to);
    memset(&gp_shape, 0, sizeof gp_shape);
}

static void gp_shape_edge(double x0, double y0, double x1, double y1) {
    if (gp_shape.n == gp_shape.cap) {
        gp_clean_later(gp_shape_clean);
        gp_shape.edges = gp_draw_room(gp_shape.edges, (gp_shape.cap = gp_shape.cap * 2 + 64) * sizeof(gp_edge));
    }
    gp_shape.edges[gp_shape.n++] = (gp_edge){x0, y0, x1, y1};
}

// Un côté dans une seule ligne de pixels, de xa à xb. `d` : la hauteur parcourue, négative vers le haut.
static void gp_shape_cell(float *row, double xa, double xb, double d) {
    double x0 = xa < xb ? xa : xb, x1 = xa < xb ? xb : xa;
    int i0 = (int)floor(x0), i1 = (int)ceil(x1);
    if (i1 <= i0 + 1) {
        double middle = 0.5 * (x0 + x1) - i0;
        row[i0] += (float)(d - d * middle);
        row[i0 + 1] += (float)(d * middle);
        return;
    }
    double s = 1 / (x1 - x0), f0 = x0 - i0, f1 = x1 - i1 + 1, a0 = 0.5 * s * (1 - f0) * (1 - f0), am = 0.5 * s * f1 * f1;
    row[i0] += (float)(d * a0);
    if (i1 == i0 + 2) row[i0 + 1] += (float)(d * (1 - a0 - am));
    else {
        double a1 = s * (1.5 - f0);
        row[i0 + 1] += (float)(d * (a1 - a0));
        for (int i = i0 + 2; i < i1 - 1; i++) row[i] += (float)(d * s);
        row[i1 - 1] += (float)(d * (1 - (a1 + (i1 - i0 - 3) * s) - am));
    }
    row[i1] += (float)(d * am);
}

// De même, mais xa et xb peuvent sortir de la partie visible, large de w : ce qui est à gauche compte encore, pas ce qui est à droite.
static void gp_shape_row(float *row, int *from, int *to, int w, double xa, double xb, double d) {
    if (xa >= w && xb >= w) {
        *to = w;
        return;
    }
    if (xa <= 0 && xb <= 0) xa = xb = 0;
    if (xa < 0 || xb < 0 || xa > w || xb > w) {
        double cut = xa < 0 || xb < 0 ? 0 : w, part = (cut - xa) / (xb - xa);
        gp_shape_row(row, from, to, w, xa, cut, d * part);
        gp_shape_row(row, from, to, w, cut, xb, d * (1 - part));
        return;
    }
    int lo = (int)(xa < xb ? xa : xb), hi = (int)(xa < xb ? xb : xa) + 1;
    if (lo < *from) *from = lo;
    if (hi > *to) *to = hi;
    gp_shape_cell(row, xa, xb, d);
}

// Remplit la forme, puis l'oublie : dans une image, ou dans `mask`, qui reçoit de 0 à 255 pour chaque pixel.
static void gp_shape_fill(GpImage *c, uint32_t color, uint8_t *mask, int w, int h) {
    double x0 = INFINITY, y0 = INFINITY, x1 = -INFINITY, y1 = -INFINITY;
    for (size_t i = 0; i < gp_shape.n; i++) {
        gp_edge e = gp_shape.edges[i];
        if (!isfinite(e.x0 + e.y0 + e.x1 + e.y1)) {     // une division par zéro dans le programme : rien à montrer
            gp_shape.n = 0;
            return;
        }
        x0 = fmin(x0, fmin(e.x0, e.x1)), x1 = fmax(x1, fmax(e.x0, e.x1));
        y0 = fmin(y0, fmin(e.y0, e.y1)), y1 = fmax(y1, fmax(e.y0, e.y1));
    }
    if (!(x1 > 0 && y1 > 0 && x0 < w && y0 < h)) {      // vide, ou dehors
        gp_shape.n = 0;
        return;
    }
    int left = (int)fmax(0, floor(x0)), top = (int)fmax(0, floor(y0)), right = (int)fmin(w, ceil(x1)), bottom = (int)fmin(h, ceil(y1));
    if (right <= left || bottom <= top) {
        gp_shape.n = 0;
        return;
    }
    int bw = right - left, bh = bottom - top;
    size_t stride = (size_t)bw + 2, need = stride * (size_t)bh;
    if (need > gp_shape.cover_cap) {
        gp_shape.cover = gp_draw_room(gp_shape.cover, need * sizeof(float));
        memset(gp_shape.cover, 0, need * sizeof(float));
        gp_shape.cover_cap = need;
    }
    if ((size_t)bh > gp_shape.rows_cap) {
        gp_shape.rows_cap = (size_t)bh;
        gp_shape.from = gp_draw_room(gp_shape.from, (size_t)bh * sizeof(int));
        gp_shape.to = gp_draw_room(gp_shape.to, (size_t)bh * sizeof(int));
    }
    for (int y = 0; y < bh; y++) {
        gp_shape.from[y] = bw;
        gp_shape.to[y] = 0;
    }
    for (size_t i = 0; i < gp_shape.n; i++) {
        gp_edge e = gp_shape.edges[i];
        double sign = e.y0 < e.y1 ? 1 : -1;
        if (e.y0 > e.y1) e = (gp_edge){e.x1, e.y1, e.x0, e.y0};
        double slope = (e.x1 - e.x0) / (e.y1 - e.y0), ya = fmax(e.y0 - top, 0), yb = fmin(e.y1 - top, bh);
        for (int y = (int)ya; ya < yb; y++) {
            double end = fmin(y + 1, yb);
            double xa = e.x0 - left + (ya + top - e.y0) * slope, xb = e.x0 - left + (end + top - e.y0) * slope;
            gp_shape_row(gp_shape.cover + stride * (size_t)y, &gp_shape.from[y], &gp_shape.to[y], bw, xa, xb, (end - ya) * sign);
            ya = end;
        }
    }
    gp_shape.n = 0;
    for (int y = 0; y < bh; y++) {
        float *row = gp_shape.cover + stride * (size_t)y, sum = 0;
        size_t at = (size_t)(top + y) * (size_t)w + (size_t)left;
        for (int x = gp_shape.from[y], next, last = gp_shape.to[y]; x <= last; x = next) {
            sum += row[x];
            row[x] = 0;
            for (next = x + 1; next <= last && row[next] == 0;) next++;     // l'intérieur : partout la même part
            float part = fabsf(sum);
            uint32_t a = part >= 1 ? 255 : (uint32_t)(part * 255 + 0.5f);
            int end = next < bw ? next : bw;
            if (!a || x >= bw) continue;
            if (mask) {
                memset(mask + at + (size_t)x, (int)a, (size_t)(end - x));
                continue;
            }
            uint32_t shade = a == 255 ? color : gp_shade(color, a), *pixels = c->pixels + at;
            if (shade >> 24 == 255) for (int i = x; i < end; i++) pixels[i] = shade;
            else for (int i = x; i < end; i++) gp_put(&pixels[i], shade);
        }
    }
}

static void gp_shape_paint(GpImage *c, int64_t color) {
    gp_image_touch(c);
    gp_shape_fill(c, gp_color(color), NULL, c->w, c->h);
}

// --- Formes. Les coordonnées sont celles du programme. ---

static void gp_draw_clear(GpImage *c, int64_t color) {
    gp_image_touch(c);
    uint32_t v = gp_color(color);
    for (size_t p = 0, n = (size_t)c->w * (size_t)c->h; p < n; p++) c->pixels[p] = v;
}

// Un rectangle droit, en pixels de l'écran. Un côté qui tombe au milieu d'un pixel ne le colore qu'en partie.
static void gp_fill_box(GpImage *c, double x0, double y0, double x1, double y1, uint32_t color) {
    if (!(x1 > x0 && y1 > y0) || !isfinite(x0 + x1 + y0 + y1)) return;
    x0 = fmax(x0, 0), y0 = fmax(y0, 0), x1 = fmin(x1, c->w), y1 = fmin(y1, c->h);
    if (x1 <= x0 || y1 <= y0) return;
    int left = (int)x0, right = (int)ceil(x1);
    for (int y = (int)y0; y < (int)ceil(y1); y++) {
        double tall = fmin(y1, y + 1) - fmax(y0, y);
        uint32_t *row = c->pixels + (size_t)y * (size_t)c->w, full = tall > 0.998 ? color : gp_shade(color, (uint32_t)(tall * 255 + 0.5));
        for (int side = 0; side < (right - left > 1 ? 2 : 1); side++) {
            int x = side ? right - 1 : left;
            double wide = fmin(x1, x + 1) - fmax(x0, x);
            gp_put(&row[x], wide > 0.998 ? full : gp_shade(full, (uint32_t)(wide * 255 + 0.5)));
        }
        if (full >> 24 == 255) for (int x = left + 1; x < right - 1; x++) row[x] = full;
        else for (int x = left + 1; x < right - 1; x++) gp_put(&row[x], full);
    }
}

static void gp_draw_box(GpImage *c, double x, double y, double w, double h, int64_t color) {
    gp_image_touch(c);
    if (w < 0) x += w, w = -w;
    if (h < 0) y += h, h = -h;
    double s = c->scale;
    gp_fill_box(c, x * s, y * s, (x + w) * s, (y + h) * s, gp_color(color));
}

// Un tour d'ellipse, ou un quart, par petits segments. `turn` : 1, ou -1 pour creuser un trou.
static void gp_shape_arc(double x, double y, double rx, double ry, double from, double to, double *lx, double *ly) {
    double r = fmax(fabs(rx), fabs(ry)), step = r > 0.2 ? acos(1 - 0.1 / fmax(r, 0.2)) * 2 : 1;
    int n = (int)fmin(2000, ceil(fabs(to - from) / fmin(step, 0.5)));
    for (int i = 0; i <= n; i++) {
        double a = from + (to - from) * i / n, px = x + rx * cos(a), py = y + ry * sin(a);
        if (!isnan(*lx)) gp_shape_edge(*lx, *ly, px, py);
        *lx = px, *ly = py;
    }
}

static void gp_shape_ellipse(double x, double y, double rx, double ry, double turn) {
    double lx = NAN, ly = NAN;
    if (rx > 0 && ry > 0) gp_shape_arc(x, y, rx, ry, 0, 2 * M_PI * turn, &lx, &ly);
}

// thickness 0 : pleine ; sinon, un trait à l'intérieur du bord.
static void gp_draw_ellipse(GpImage *c, double x, double y, double rx, double ry, double thickness, int64_t color) {
    double s = c->scale;
    gp_shape_ellipse(x * s, y * s, rx * s, ry * s, 1);
    if (thickness > 0) gp_shape_ellipse(x * s, y * s, (rx - thickness) * s, (ry - thickness) * s, -1);
    gp_shape_paint(c, color);
}

static void gp_shape_box(double x, double y, double w, double h, double r, double turn) {
    if (!(w > 0 && h > 0)) return;
    r = fmax(0, fmin(r, fmin(w, h) / 2));
    double corners[4][3] = {{x + w - r, y + h - r, 0}, {x + r, y + h - r, 1}, {x + r, y + r, 2}, {x + w - r, y + r, 3}}, lx = NAN, ly = NAN;
    for (int i = 0; i < 4; i++) {
        double *k = corners[turn > 0 ? i : 3 - i], a = k[2] * M_PI / 2, b = a + M_PI / 2;
        gp_shape_arc(k[0], k[1], r, r, turn > 0 ? a : b, turn > 0 ? b : a, &lx, &ly);
    }
    double *k = corners[turn > 0 ? 0 : 3], a = turn > 0 ? 0 : 2 * M_PI;
    gp_shape_edge(lx, ly, k[0] + r * cos(a), k[1] + r * sin(a));
}

// Un rectangle aux coins ronds, ou droits si `radius` vaut 0 ; plein, ou un trait à l'intérieur du bord.
static void gp_draw_round_box(GpImage *c, double x, double y, double w, double h, double radius, double thickness, int64_t color) {
    if (w < 0) x += w, w = -w;
    if (h < 0) y += h, h = -h;
    double s = c->scale, t = thickness * s;
    gp_shape_box(x * s, y * s, w * s, h * s, radius * s, 1);
    if (t > 0) gp_shape_box(x * s + t, y * s + t, w * s - 2 * t, h * s - 2 * t, radius * s - t, -1);
    gp_shape_paint(c, color);
}

// Un trait aux bouts ronds.
static void gp_shape_line(double x0, double y0, double x1, double y1, double thickness) {
    double a = atan2(y1 - y0, x1 - x0), r = thickness / 2, lx = NAN, ly = NAN;
    gp_shape_arc(x1, y1, r, r, a - M_PI / 2, a + M_PI / 2, &lx, &ly);
    gp_shape_arc(x0, y0, r, r, a + M_PI / 2, a + 3 * M_PI / 2, &lx, &ly);
    gp_shape_edge(lx, ly, x1 + r * cos(a - M_PI / 2), y1 + r * sin(a - M_PI / 2));
}

static void gp_draw_line(GpImage *c, double x0, double y0, double x1, double y1, double thickness, int64_t color) {
    double s = c->scale, t = fmax(1, thickness * s);
    x0 *= s, y0 *= s, x1 *= s, y1 *= s;
    if (t <= 2.5 && (x0 == x1 || y0 == y1)) {   // un trait fin et droit tombe juste sur les pixels, au lieu d'en griser deux à moitié
        double wide = round(t), left = floor(fmin(x0, x1)), top = floor(fmin(y0, y1));
        gp_image_touch(c);
        if (y0 == y1) gp_fill_box(c, left, top - floor(wide / 2), fmax(floor(fmax(x0, x1)), left + 1), top - floor(wide / 2) + wide, gp_color(color));
        else gp_fill_box(c, left - floor(wide / 2), top, left - floor(wide / 2) + wide, fmax(floor(fmax(y0, y1)), top + 1), gp_color(color));
        return;
    }
    gp_shape_line(x0, y0, x1, y1, t);
    gp_shape_paint(c, color);
}

// Des points x, y, x, y... `thickness` 0 : remplit la forme qu'ils entourent ; sinon, en trace le tour.
static void gp_draw_polygon(GpImage *c, const double *points, int64_t n, double thickness, int64_t color) {
    double s = c->scale;
    n /= 2;
    for (int64_t i = 0; i < n; i++) {
        const double *a = points + 2 * i, *b = points + 2 * ((i + 1) % n);
        if (thickness > 0) gp_shape_line(a[0] * s, a[1] * s, b[0] * s, b[1] * s, fmax(1, thickness * s));
        else gp_shape_edge(a[0] * s, a[1] * s, b[0] * s, b[1] * s);
    }
    gp_shape_paint(c, color);
}

static void gp_draw_point(GpImage *c, int64_t x, int64_t y, int64_t color) {
    if (x < 0 || y < 0 || x >= c->width || y >= c->height) return;
    if (c->scale == 1) {
        if (c->half || c->sized) gp_image_touch(c);
        gp_put(&c->pixels[(size_t)y * (size_t)c->w + (size_t)x], gp_color(color));
    } else gp_draw_box(c, (double)x, (double)y, 1, 1, color);
}

// --- Montrer une image ---

static GpImage *gp_image_sheet(int w, int h) { // comme gp_image_new, mais sans limite de taille : elle ne sort pas d'ici
    GpImage *i = calloc(1, sizeof *i);
    if (!i) gp_panic(NULL, "mémoire insuffisante");
    i->w = i->width = w;
    i->h = i->height = h;
    i->scale = 1;
    i->pixels = gp_draw_room(NULL, (size_t)w * (size_t)h * 4);
    return i;
}

static uint32_t gp_mean(uint32_t a, uint32_t b, uint32_t c, uint32_t d) {
    uint32_t rb = (a & 0xFF00FF) + (b & 0xFF00FF) + (c & 0xFF00FF) + (d & 0xFF00FF) + 0x020002;
    uint32_t ag = (a >> 8 & 0xFF00FF) + (b >> 8 & 0xFF00FF) + (c >> 8 & 0xFF00FF) + (d >> 8 & 0xFF00FF) + 0x020002;
    return (rb >> 2 & 0xFF00FF) | (ag >> 2 & 0xFF00FF) << 8;
}

// La même, deux fois plus petite : chaque pixel est la moyenne de quatre.
static GpImage *gp_image_half(GpImage *i) {
    if (i->half) return i->half;
    GpImage *t = gp_image_sheet((i->w + 1) / 2, (i->h + 1) / 2);
    for (int y = 0; y < t->h; y++) {
        const uint32_t *a = i->pixels + (size_t)(2 * y) * (size_t)i->w, *b = 2 * y + 1 < i->h ? a + i->w : a;
        for (int x = 0; x < t->w; x++) {
            int l = 2 * x, r = l + 1 < i->w ? l + 1 : l;
            t->pixels[(size_t)y * (size_t)t->w + (size_t)x] = gp_mean(a[l], a[r], b[l], b[r]);
        }
    }
    return i->half = t;
}

// Entre a (f = 0) et b (f = 256).
static inline uint32_t gp_between(uint32_t a, uint32_t b, uint32_t f) {
    uint32_t rb = ((a & 0xFF00FF) * (256 - f) + (b & 0xFF00FF) * f) >> 8 & 0xFF00FF;
    return rb | (((a >> 8 & 0xFF00FF) * (256 - f) + (b >> 8 & 0xFF00FF) * f) & 0xFF00FF00);
}

// La couleur en ce point, entre les quatre pixels les plus proches, ou celle du plus proche.
static inline uint32_t gp_image_at(const GpImage *i, double u, double v, bool is_smooth) {
    if (!is_smooth) {
        int x = (int)u, y = (int)v;
        x = u < 0 ? 0 : x >= i->w ? i->w - 1 : x, y = v < 0 ? 0 : y >= i->h ? i->h - 1 : y;
        return i->pixels[(size_t)y * (size_t)i->w + (size_t)x];
    }
    u = u < 0.5 ? 0 : u - 0.5, v = v < 0.5 ? 0 : v - 0.5;
    if (u > i->w - 1) u = i->w - 1;
    if (v > i->h - 1) v = i->h - 1;
    int x = (int)u, y = (int)v, next = x + 1 < i->w;
    uint32_t fx = (uint32_t)((u - x) * 256), fy = (uint32_t)((v - y) * 256);
    const uint32_t *p = i->pixels + (size_t)y * (size_t)i->w + (size_t)x, *q = y + 1 < i->h ? p + i->w : p;
    return gp_between(gp_between(p[0], p[next], fx), gp_between(q[0], q[next], fx), fy);
}

// L'image, ou l'une de ses moitiés, qu'il vaut mieux lire pour la montrer à cette taille.
static GpImage *gp_image_near(GpImage *i, double w, double h, bool is_smooth) {
    while (is_smooth && i->w >= 2 * w && i->h >= 2 * h && i->w > 1 && i->h > 1) i = gp_image_half(i);
    return i;
}

static GpImage *gp_image_sized(GpImage *i, int w, int h, bool is_smooth) {
    if (w == i->w && h == i->h) return i;
    if (i->sized && i->sized->w == w && i->sized->h == h && (i->sized->scale == 1) == is_smooth) return i->sized;
    GpImage *from = gp_image_near(i, w, h, is_smooth), *t = gp_image_sheet(w, h);
    double sx = (double)from->w / w, sy = (double)from->h / h;
    for (int y = 0; y < h; y++)
        for (int x = 0; x < w; x++) t->pixels[(size_t)y * (size_t)w + (size_t)x] = gp_image_at(from, (x + 0.5) * sx, (y + 0.5) * sy, is_smooth);
    if (!is_smooth) t->scale = 0;   // pour la reconnaître
    gp_image_free(i->sized);
    return i->sized = t;
}

// L'image de ce fichier, réduite si elle ne tient pas dans cette place.
static GpImage *gp_image_read_within(const char *path, int64_t width, int64_t height) {
    if (width < 1 || height < 1) return gp_draw_fail("taille impossible : %lld x %lld ; chaque côté va de 1 à %d", (long long)width, (long long)height, GP_LARGEST);
    int64_t side = width > height ? width : height;
    GpImage *i = gp_image_open(path, side < GP_LARGEST ? (int)side : GP_LARGEST);     // une photo prise debout ne se tourne qu'ensuite
    if (!i || (i->w <= width && i->h <= height)) return i;
    double ratio = fmin((double)width / i->w, (double)height / i->h);
    GpImage *t = gp_image_sized(i, (int)fmax(round(i->w * ratio), 1), (int)fmax(round(i->h * ratio), 1), true);
    i->sized = NULL;    // elle ne lui appartient plus
    gp_image_free(i);
    return t;
}

static void gp_draw_image(GpImage *c, GpImage *i, double x, double y, double width, double height, double angle, bool is_smooth) {
    double s = c->scale, w = width * s, h = height * s;
    if (!(w > 0 && h > 0) || !isfinite(x + y + w + h + angle)) return;
    double a = fmod(angle, 360) * M_PI / 180, cosa = cos(a), sina = sin(a), mx = (x + width / 2) * s, my = (y + height / 2) * s;
    double rx = fabs(w / 2 * cosa) + fabs(h / 2 * sina) + 1, ry = fabs(w / 2 * sina) + fabs(h / 2 * cosa) + 1;
    if (mx - rx >= c->w || mx + rx <= 0 || my - ry >= c->h || my + ry <= 0) return;        // dehors
    GpImage *copy = NULL;
    if (i == c) i = copy = gp_image_part(c, 0, 0, c->width, c->height);
    gp_image_touch(c);
    double left = round(x * s), top = round(y * s), right = round((x + width) * s), bottom = round((y + height) * s);
    if (angle == 0 && right > left && bottom > top && (right - left) * (bottom - top) <= 4.0 * c->w * c->h + 65536) {     // droite : sur des pixels entiers
        GpImage *from = gp_image_sized(i, (int)(right - left), (int)(bottom - top), is_smooth);
        for (int py = (int)fmax(top, 0); py < fmin(bottom, c->h); py++) {
            const uint32_t *a = from->pixels + (size_t)(py - top) * (size_t)from->w;
            uint32_t *b = c->pixels + (size_t)py * (size_t)c->w;
            for (int px = (int)fmax(left, 0), end = (int)fmin(right, c->w); px < end; px++) gp_put(&b[px], a[px - (int)left]);
        }
    } else {
        GpImage *from = gp_image_near(i, w, h, is_smooth);
        double su = from->w / w, sv = from->h / h;
        for (int py = (int)fmax(floor(my - ry), 0); py < fmin(my + ry, c->h); py++)
            for (int px = (int)fmax(floor(mx - rx), 0); px < fmin(mx + rx, c->w); px++) {
                double dx = px + 0.5 - mx, dy = py + 0.5 - my, u = dx * cosa + dy * sina + w / 2, v = dy * cosa - dx * sina + h / 2;
                double eu = u < w - u ? u : w - u, ev = v < h - v ? v : h - v;      // la distance au bord : il est adouci sur un pixel
                if (eu <= -0.5 || ev <= -0.5) continue;
                uint32_t color = gp_image_at(from, u * su, v * sv, is_smooth);
                if (eu < 0.498 || ev < 0.498) color = gp_shade(color, (uint32_t)((eu < 0.5 ? eu + 0.5 : 1) * (ev < 0.5 ? ev + 0.5 : 1) * 255 + 0.5));
                gp_put(&c->pixels[(size_t)py * (size_t)c->w + (size_t)px], color);
            }
    }
    gp_image_free(copy);
}

// Une autre taille pour un dessin, qui garde ce qu'il montre : la fenêtre a changé.
static void gp_image_resize(GpImage *c, int w, int h) {
    if (w == c->w && h == c->h) return;
    GpImage *t = gp_image_sized(c, w, h, true);
    uint32_t *old = c->pixels;
    c->pixels = t->pixels;
    t->pixels = old;
    gp_image_touch(c);
    c->w = w;
    c->h = h;
    c->scale = (double)w / c->width;
}

// --- Polices : les fichiers .ttf, lus ici même ---

typedef struct {
    uint8_t *data;
    size_t size;
    size_t cmap, glyf, loca, hmtx;      // où ils commencent ; 0 : absent
    bool is_long, is_wide;              // `loca` et `cmap` ont deux formes
    int glyphs, metrics;
    double em, ascent, descent, gap;
    char *path;
} gp_font;

typedef struct {
    int font, glyph, size, shift;       // size : en 64es de pixel ; shift : en quarts de pixel
    int w, h, left, top;
    uint8_t *mask;
} gp_glyph;

#define GP_FONTS 32
#define GP_GLYPHS 4096
GP_LOCAL gp_font gp_fonts[GP_FONTS];
GP_LOCAL int gp_font_count;
GP_LOCAL gp_glyph *gp_glyphs;
GP_LOCAL int gp_glyph_count;
GP_LOCAL struct { int fonts[8], count; size_t tried; } gp_usual;    // voir gp_font_usual

static void gp_font_clean(void) {
    for (int i = 0; i < gp_font_count; i++) {
        free(gp_fonts[i].data);
        free(gp_fonts[i].path);
    }
    for (int i = 0; gp_glyphs && i < GP_GLYPHS; i++) free(gp_glyphs[i].mask);
    free(gp_glyphs);
    gp_glyphs = NULL;
    gp_font_count = gp_glyph_count = 0;
    memset(&gp_usual, 0, sizeof gp_usual);
}

// Une police peut être abîmée : lire en dehors donne 0.
static uint32_t gp_font_u16(const gp_font *f, size_t at) { return at + 2 <= f->size ? (uint32_t)f->data[at] << 8 | f->data[at + 1] : 0; }
static int gp_font_i16(const gp_font *f, size_t at) { return (int16_t)gp_font_u16(f, at); }
static uint32_t gp_font_u32(const gp_font *f, size_t at) { return gp_font_u16(f, at) << 16 | gp_font_u16(f, at + 2); }

static int gp_font_glyph(const gp_font *f, uint32_t c) {
    size_t t = f->cmap;
    uint32_t found = 0;
    if (f->is_wide) {
        uint32_t lo = 0, hi = gp_font_u32(f, t + 12);
        while (lo < hi) {
            uint32_t mid = (lo + hi) / 2;
            size_t g = t + 16 + (size_t)mid * 12;
            if (c > gp_font_u32(f, g + 4)) lo = mid + 1;
            else if (c < gp_font_u32(f, g)) hi = mid;
            else {
                found = gp_font_u32(f, g + 8) + c - gp_font_u32(f, g);
                break;
            }
        }
    } else if (c < 0xFFFF) {
        uint32_t n = gp_font_u16(f, t + 6) / 2, lo = 0, hi = n;
        while (lo < hi) {       // le premier groupe qui finit à c ou après
            uint32_t mid = (lo + hi) / 2;
            if (gp_font_u16(f, t + 14 + (size_t)mid * 2) < c) lo = mid + 1; else hi = mid;
        }
        size_t start = t + 16 + (size_t)n * 2 + (size_t)lo * 2, delta = start + (size_t)n * 2, range = delta + (size_t)n * 2;
        if (lo < n && c >= gp_font_u16(f, start)) {
            uint32_t r = gp_font_u16(f, range);
            found = r ? gp_font_u16(f, range + r + (size_t)(c - gp_font_u16(f, start)) * 2) : c;
            if (found) found = (found + gp_font_u16(f, delta)) & 0xFFFF;
        }
    }
    return found < (uint32_t)f->glyphs ? (int)found : 0;
}

static double gp_font_advance(const gp_font *f, int glyph) {
    int i = glyph < f->metrics ? glyph : f->metrics - 1;
    return gp_font_u16(f, f->hmtx + (size_t)i * 4);
}

typedef struct { double a, b, c, d, x, y; } gp_place;   // x' = a x + c y + x ; y' = b x + d y + y

static void gp_font_curve(gp_place m, double *last, double cx, double cy, double x, double y) {
    double px = m.a * x + m.c * y + m.x, py = m.b * x + m.d * y + m.y, qx = m.a * cx + m.c * cy + m.x, qy = m.b * cx + m.d * cy + m.y;
    double bend = hypot(last[0] - 2 * qx + px, last[1] - 2 * qy + py);
    int n = (int)fmin(ceil(sqrt(bend * 2.5)), 40);
    for (int i = 1; i < n; i++) {
        double t = (double)i / n, u = 1 - t, nx = u * u * last[0] + 2 * u * t * qx + t * t * px, ny = u * u * last[1] + 2 * u * t * qy + t * t * py;
        gp_shape_edge(i == 1 ? last[0] : last[2], i == 1 ? last[1] : last[3], nx, ny);
        last[2] = nx, last[3] = ny;
    }
    gp_shape_edge(n > 1 ? last[2] : last[0], n > 1 ? last[3] : last[1], px, py);
    last[0] = px, last[1] = py;
}

// Ajoute à la forme le contour de ce signe. Un signe comme « é » se compose de deux autres.
static void gp_font_outline(const gp_font *f, int glyph, gp_place m, int depth) {
    size_t from, to;
    if (f->is_long) from = gp_font_u32(f, f->loca + (size_t)glyph * 4), to = gp_font_u32(f, f->loca + (size_t)glyph * 4 + 4);
    else from = 2 * (size_t)gp_font_u16(f, f->loca + (size_t)glyph * 2), to = 2 * (size_t)gp_font_u16(f, f->loca + (size_t)glyph * 2 + 2);
    if (to <= from || depth > 5) return;
    size_t at = f->glyf + from;
    int contours = gp_font_i16(f, at);
    at += 10;
    if (contours < 0) {
        for (int part = 0; part < 64; part++) {
            uint32_t flags = gp_font_u16(f, at), other = gp_font_u16(f, at + 2);
            bool is_word = flags & 1;
            double dx = 0, dy = 0;
            if (flags & 2) dx = is_word ? gp_font_i16(f, at + 4) : (int8_t)(gp_font_u16(f, at + 4) >> 8), dy = is_word ? gp_font_i16(f, at + 6) : (int8_t)(gp_font_u16(f, at + 4) & 255);
            at += is_word ? 8 : 6;
            double k[4] = {1, 0, 0, 1};
            if (flags & 8) k[0] = k[3] = gp_font_i16(f, at) / 16384.0, at += 2;
            else if (flags & 0x40) k[0] = gp_font_i16(f, at) / 16384.0, k[3] = gp_font_i16(f, at + 2) / 16384.0, at += 4;
            else if (flags & 0x80) {
                for (int i = 0; i < 4; i++) k[i] = gp_font_i16(f, at + (size_t)i * 2) / 16384.0;
                at += 8;
            }
            gp_place inner = {m.a * k[0] + m.c * k[1], m.b * k[0] + m.d * k[1], m.a * k[2] + m.c * k[3], m.b * k[2] + m.d * k[3], m.a * dx + m.c * dy + m.x, m.b * dx + m.d * dy + m.y};
            if (other < (uint32_t)f->glyphs) gp_font_outline(f, (int)other, inner, depth + 1);
            if (!(flags & 0x20)) return;
        }
        return;
    }
    size_t ends = at;
    int points = contours ? (int)gp_font_u16(f, ends + (size_t)(contours - 1) * 2) + 1 : 0;
    at += (size_t)contours * 2;
    at += 2 + gp_font_u16(f, at);       // les instructions pour les écrans à gros pixels
    if (!points || at + (size_t)points / 256 > f->size) return;
    struct { double x, y; uint8_t flags; } *p = gp_draw_room(NULL, (size_t)points * sizeof *p);
    for (int i = 0; i < points;) {
        uint8_t flags = at < f->size ? f->data[at++] : 0;
        int times = flags & 8 && at < f->size ? f->data[at++] + 1 : 1;
        while (times-- && i < points) p[i++].flags = flags;
    }
    for (int axis = 0; axis < 2; axis++) {
        int value = 0;
        for (int i = 0; i < points; i++) {
            int is_short = p[i].flags >> (1 + axis) & 1, is_same = p[i].flags >> (4 + axis) & 1;
            if (is_short) value += (at < f->size ? f->data[at] : 0) * (is_same ? 1 : -1), at++;
            else if (!is_same) value += gp_font_i16(f, at), at += 2;
            if (axis) p[i].y = value; else p[i].x = value;
        }
    }
    int first = 0;
    for (int k = 0; k < contours; k++) {
        int end = (int)gp_font_u16(f, ends + (size_t)k * 2), n = end - first + 1;
        if (end >= points || n < 2) {
            if (end >= points) break;
            first = end + 1;
            continue;
        }
        // Un point « hors courbe » tire la ligne vers lui. Entre deux points de cette sorte, la courbe passe au milieu.
        #define GP_AT(i) p[first + (i) % n]
        #define GP_ON(i) (GP_AT(i).flags & 1)
        int s = GP_ON(0) ? 0 : GP_ON(n - 1) ? n - 1 : -1;
        double sx = s >= 0 ? GP_AT(s).x : (GP_AT(0).x + GP_AT(n - 1).x) / 2, sy = s >= 0 ? GP_AT(s).y : (GP_AT(0).y + GP_AT(n - 1).y) / 2;
        double last[4] = {m.a * sx + m.c * sy + m.x, m.b * sx + m.d * sy + m.y, 0, 0};
        int start = s >= 0 ? s + 1 : 0, count = s >= 0 ? n - 1 : n;
        for (int i = 0; i < count; i++) {
            double x = GP_AT(start + i).x, y = GP_AT(start + i).y;
            if (GP_ON(start + i)) {
                double px = m.a * x + m.c * y + m.x, py = m.b * x + m.d * y + m.y;
                gp_shape_edge(last[0], last[1], px, py);
                last[0] = px, last[1] = py;
            } else if (i + 1 == count) gp_font_curve(m, last, x, y, sx, sy);
            else if (GP_ON(start + i + 1)) {
                gp_font_curve(m, last, x, y, GP_AT(start + i + 1).x, GP_AT(start + i + 1).y);
                i++;
            } else gp_font_curve(m, last, x, y, (x + GP_AT(start + i + 1).x) / 2, (y + GP_AT(start + i + 1).y) / 2);
        }
        gp_shape_edge(last[0], last[1], m.a * sx + m.c * sy + m.x, m.b * sx + m.d * sy + m.y);
        #undef GP_AT
        #undef GP_ON
        first = end + 1;
    }
    free(p);
}

// Lit une police ; -1 si elle ne convient pas.
static int gp_font_read(const char *path) {
    for (int i = 0; i < gp_font_count; i++) if (!strcmp(gp_fonts[i].path, path)) return i;
    if (gp_font_count == GP_FONTS) return gp_draw_fail("trop de polices différentes : %d au plus", GP_FONTS), -1;
    FILE *file = fopen(path, "rb");
    if (!file) return gp_draw_fail("impossible de lire la police « %.300s » : %s", path, errno == ENOENT ? "ce fichier n'existe pas" : strerror(errno)), -1;
    gp_font f = {0};
    struct stat st;
    if (!fstat(fileno(file), &st) && S_ISREG(st.st_mode) && st.st_size < 100000000) {
        f.data = gp_draw_room(NULL, (size_t)st.st_size + 1);
        f.size = fread(f.data, 1, (size_t)st.st_size, file);
    }
    fclose(file);
    size_t start = gp_font_u32(&f, 0) == 0x74746366 ? gp_font_u32(&f, 12) : 0, head = 0, hhea = 0, maxp = 0, cmap = 0;     // « ttcf » : plusieurs polices
    for (uint32_t i = 0, n = gp_font_u16(&f, start + 4); i < n; i++) {
        size_t t = start + 12 + (size_t)i * 16, at = gp_font_u32(&f, t + 8);
        switch (gp_font_u32(&f, t)) {
            case 0x68656164: head = at; break;
            case 0x68686561: hhea = at; break;
            case 0x6D617870: maxp = at; break;
            case 0x636D6170: cmap = at; break;
            case 0x676C7966: f.glyf = at; break;
            case 0x6C6F6361: f.loca = at; break;
            case 0x686D7478: f.hmtx = at; break;
        }
    }
    for (uint32_t i = 0, n = cmap ? gp_font_u16(&f, cmap + 2) : 0; i < n && !f.is_wide; i++) {
        size_t t = cmap + gp_font_u32(&f, cmap + 4 + (size_t)i * 8 + 4);
        uint32_t platform = gp_font_u16(&f, cmap + 4 + (size_t)i * 8), format = gp_font_u16(&f, t);
        if (platform != 0 && platform != 3) continue;
        if (format == 12) f.cmap = t, f.is_wide = true;
        else if (format == 4) f.cmap = t;
    }
    f.em = gp_font_u16(&f, head + 18);
    f.is_long = gp_font_u16(&f, head + 50);
    f.ascent = gp_font_i16(&f, hhea + 4), f.descent = -gp_font_i16(&f, hhea + 6), f.gap = gp_font_i16(&f, hhea + 8);
    f.metrics = (int)gp_font_u16(&f, hhea + 34);
    f.glyphs = (int)gp_font_u16(&f, maxp + 4);
    if (!head || !hhea || !maxp || !f.cmap || !f.glyf || !f.loca || !f.hmtx || f.em < 16 || !f.metrics || !f.glyphs) {
        free(f.data);
        return gp_draw_fail("« %.300s » n'est pas une police .ttf", path), -1;
    }
    f.path = strdup(path);
    gp_clean_later(gp_font_clean);
    gp_fonts[gp_font_count] = f;
    return gp_font_count++;
}

// Cherche dans ce dossier une police de ce nom, ou à défaut n'importe laquelle.
static bool gp_font_search(const char *folder, const char *name, char *found, size_t room, int depth) {
    DIR *d = depth < 6 ? opendir(folder) : NULL;
    if (!d) return false;
    bool is_found = false;
    for (struct dirent *e; !is_found && (e = readdir(d));) {
        char path[1024];
        struct stat st;
        if (e->d_name[0] == '.' || snprintf(path, sizeof path, "%s/%s", folder, e->d_name) >= (int)sizeof path || stat(path, &st)) continue;
        size_t n = strlen(e->d_name);
        if (S_ISDIR(st.st_mode)) is_found = gp_font_search(path, name, found, room, depth + 1);
        else if (name ? !strcmp(e->d_name, name) : n > 4 && !strcmp(e->d_name + n - 4, ".ttf")) is_found = snprintf(found, room, "%s", path) < (int)room;
    }
    closedir(d);
    return is_found;
}

// La police habituelle, puis celles qui la complètent ; -1 après la dernière.
static int gp_font_usual(int rank) {
    static const char *const names[] = {"DejaVuSans.ttf", "NotoSans-Regular.ttf", "LiberationSans-Regular.ttf", "Arial.ttf", "NotoSansSymbols2-Regular.ttf", "NotoSansSymbols-Regular.ttf", NULL};
    while (rank >= gp_usual.count && gp_usual.tried < sizeof names / sizeof *names) {
        const char *name = names[gp_usual.tried++], *home = getenv("HOME");
        if (!name && gp_usual.count) break;      // n'importe laquelle, si aucune de celles-là n'est installée
        char own[600], path[1024];
        snprintf(own, sizeof own, "%s/.local/share/fonts", home ? home : "");
        const char *folders[] = {"/usr/share/fonts", "/usr/local/share/fonts", own, "/System/Library/Fonts", "/Library/Fonts"};
        for (size_t i = 0; i < 5; i++)
            if (gp_font_search(folders[i], name, path, sizeof path, 0)) {
                int f = gp_font_read(path);
                if (f >= 0) gp_usual.fonts[gp_usual.count++] = f;
                break;
            }
    }
    return rank < gp_usual.count ? gp_usual.fonts[rank] : -1;
}

// Le contour de ce signe, en 255es d'opacité.
static gp_glyph *gp_glyph_find(int font, int glyph, int size, int shift) {
    if (!gp_glyphs) gp_glyphs = calloc(GP_GLYPHS, sizeof *gp_glyphs);
    if (!gp_glyphs) gp_panic(NULL, "mémoire insuffisante");
    if (gp_glyph_count > GP_GLYPHS * 3 / 4) {
        for (int i = 0; i < GP_GLYPHS; i++) free(gp_glyphs[i].mask);
        memset(gp_glyphs, 0, GP_GLYPHS * sizeof *gp_glyphs);
        gp_glyph_count = 0;
    }
    uint32_t h = ((uint32_t)glyph * 2654435761u ^ (uint32_t)size * 40503u ^ (uint32_t)(font * 4 + shift) * 7919u) % GP_GLYPHS;
    for (; gp_glyphs[h].size; h = (h + 1) % GP_GLYPHS) {
        gp_glyph *g = &gp_glyphs[h];
        if (g->font == font && g->glyph == glyph && g->size == size && g->shift == shift) return g;
    }
    gp_glyph *g = &gp_glyphs[h];
    *g = (gp_glyph){.font = font, .glyph = glyph, .size = size, .shift = shift};
    gp_glyph_count++;
    double s = size / 64.0 / gp_fonts[font].em, x0 = INFINITY, y0 = INFINITY, x1 = -INFINITY, y1 = -INFINITY;
    gp_shape.n = 0;
    gp_font_outline(&gp_fonts[font], glyph, (gp_place){s, 0, 0, -s, shift / 4.0, 0}, 0);
    for (size_t i = 0; i < gp_shape.n; i++) {
        gp_edge e = gp_shape.edges[i];
        x0 = fmin(x0, fmin(e.x0, e.x1)), x1 = fmax(x1, fmax(e.x0, e.x1)), y0 = fmin(y0, fmin(e.y0, e.y1)), y1 = fmax(y1, fmax(e.y0, e.y1));
    }
    if (!gp_shape.n || x1 - x0 > 4096 || y1 - y0 > 4096) {
        gp_shape.n = 0;
        return g;
    }
    g->left = (int)floor(x0), g->top = (int)floor(y0);
    g->w = (int)ceil(x1) - g->left, g->h = (int)ceil(y1) - g->top;
    if (g->w < 1 || g->h < 1) {
        g->w = g->h = 0;
        gp_shape.n = 0;
        return g;
    }
    g->mask = calloc((size_t)g->w, (size_t)g->h);
    if (!g->mask) gp_panic(NULL, "mémoire insuffisante");
    for (size_t i = 0; i < gp_shape.n; i++) {
        gp_edge *e = &gp_shape.edges[i];
        e->x0 -= g->left, e->x1 -= g->left, e->y0 -= g->top, e->y1 -= g->top;
    }
    gp_shape_fill(NULL, 0, g->mask, g->w, g->h);
    return g;
}

static uint32_t gp_utf8(const char **s) {
    const uint8_t *p = (const uint8_t *)*s;
    int n = *p < 0x80 ? 1 : *p < 0xE0 ? 2 : *p < 0xF0 ? 3 : 4;
    uint32_t c = n == 1 ? *p : *p & (0xFF >> (n + 1));
    for (int i = 1; i < n; i++) c = c << 6 | (p[i] & 0x3F);
    *s += n;
    return c;
}

// Écrit un texte dont le coin en haut à gauche est en (x, y), et donne sa largeur ; -1 s'il n'y a pas de police. Sans image, mesure seulement.
static double gp_draw_text(GpImage *c, double x, double y, const char *text, double size, const char *font, double scale, int64_t color) {
    int main = font ? gp_font_read(font) : gp_font_usual(0);
    if (main < 0) {
        if (!font) gp_draw_fail("aucune police trouvée pour écrire du texte (sudo apt install fonts-dejavu-core)");
        return -1;
    }
    double px = size * scale;
    if (!(px >= 0.5) || !isfinite(x + y + px)) return 0;
    px = fmin(px, 2000);
    gp_font *f = &gp_fonts[main];
    double s = px / f->em, pen = 0, widest = 0, line = round(y * scale + f->ascent * s), left = x * scale;
    uint32_t v = gp_color(color);
    if (c) gp_image_touch(c);
    for (const char *t = text; *t;) {
        uint32_t code = gp_utf8(&t);
        if (code == '\n') {
            widest = fmax(widest, pen);
            pen = 0;
            line += round((f->ascent + f->descent + f->gap) * s);
            continue;
        }
        if (code < 32 && code != '\t') continue;
        int which = main, glyph = gp_font_glyph(f, code == '\t' || code == 0xA0 || code == 0x202F ? ' ' : code);
        for (int i = 0, other; !glyph && (other = gp_font_usual(i)) >= 0; i++)
            if ((glyph = gp_font_glyph(&gp_fonts[other], code))) which = other;
        gp_font *own = &gp_fonts[which];
        double advance = gp_font_advance(own, glyph) * px / own->em * (code == '\t' ? 4 : 1), at = left + pen;
        if (c && at > -px * 4 && at < c->w + px && line > -px * 4 && line < c->h + px * 4) {
            int shift = (int)floor((at - floor(at)) * 4);
            gp_glyph *g = gp_glyph_find(which, glyph, (int)round(px * 64), shift);
            int gx = (int)floor(at) + g->left, gy = (int)line + g->top;
            for (int py = gy < 0 ? -gy : 0; py < g->h && gy + py < c->h; py++) {
                uint32_t *row = c->pixels + (size_t)(gy + py) * (size_t)c->w;
                const uint8_t *mask = g->mask + (size_t)py * (size_t)g->w;
                for (int qx = gx < 0 ? -gx : 0; qx < g->w && gx + qx < c->w; qx++)
                    if (mask[qx]) gp_put(&row[gx + qx], mask[qx] == 255 ? v : gp_shade(v, mask[qx]));
            }
        }
        pen += advance;
    }
    return fmax(widest, pen) / scale;
}

static double gp_text_width(const char *text, double size, const char *font) { return gp_draw_text(NULL, 0, 0, text, size, font, 1, 0); }

static bool gp_canvas_text(GpImage *c, double x, double y, const char *text, double size, const char *font, int64_t color) {
    return gp_draw_text(c, x, y, text, size, font, c->scale, color) >= 0;
}

// La hauteur d'une ligne de cette taille.
static double gp_text_height(double size, const char *font) {
    int f = font ? gp_font_read(font) : gp_font_usual(0);
    return f < 0 ? size * 1.2 : (gp_fonts[f].ascent + gp_fonts[f].descent + gp_fonts[f].gap) * size / gp_fonts[f].em;
}
