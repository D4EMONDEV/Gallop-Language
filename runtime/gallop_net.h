// Les sockets et https, pour runtime/network.gp : ce fichier ne s'ajoute qu'aux programmes qui se servent du réseau.
#include <arpa/inet.h>
#include <ctype.h>
#include <dlfcn.h>
#include <errno.h>
#include <fcntl.h>
#include <netdb.h>
#include <netinet/in.h>
#include <netinet/tcp.h>
#include <poll.h>
#include <signal.h>
#include <stdarg.h>
#include <sys/socket.h>
#include <unistd.h>

typedef struct {
    char *data;
    size_t len, cap;
} gp_bytes;

// Une socket du système. Plusieurs tâches peuvent s'en servir, chacune par son propre GpSocket.
typedef struct {
    int fd;             // -1 si elle n'est pas ouverte ; lire et écrire n'attendent jamais d'eux-mêmes : voir gp_net_wait
    void *tls;          // la connexion d'OpenSSL, pour https
    bool ended;         // l'autre n'enverra plus rien
    bool is_v6;
    gp_bytes in;        // reçu, et déjà lu jusqu'à `at`
    size_t at;
    int refs;           // les GpSocket qui la désignent
    int users;          // ceux qui s'en servent en ce moment : elle ne se ferme vraiment qu'après eux
    bool is_closed;     // on a demandé de la fermer
    bool is_reading, is_writing;    // une seule tâche à la fois lit, et une seule écrit
} gp_wire;

typedef struct GpSocket {
    gp_wire *w;
    bool is_closed;     // fermée par ce GpSocket, et non par celui d'une autre tâche
    double timeout;     // attente la plus longue, en secondes ; 0 : sans limite
    gp_bytes text;      // ce que l'on a rendu en dernier : Gallop en fait aussitôt une copie
    int port;           // le sien si elle attend des connexions ou des messages, sinon celui de l'autre
    char peer[INET6_ADDRSTRLEN];
    int peer_port;
    char error[400];
    char told[400];
} GpSocket;

static bool gp_net_fail(GpSocket *s, const char *format, ...) {
    va_list args;
    va_start(args, format);
    vsnprintf(s->error, sizeof s->error, format, args);
    va_end(args);
    return false;
}

// La raison du dernier échec, une seule fois ; NULL s'il n'y en a pas.
static const char *gp_net_error(GpSocket *s) {
    if (!s->error[0]) return NULL;
    memcpy(s->told, s->error, sizeof s->told);
    s->error[0] = 0;
    return s->told;
}

static void gp_bytes_add(gp_bytes *b, const void *data, size_t n) {
    if (b->cap - b->len <= n) { // il reste toujours la place d'un octet nul
        b->cap = b->cap * 2 > b->len + n + 1 ? b->cap * 2 : b->len + n + 256;
        b->data = realloc(b->data, b->cap);
        if (!b->data) gp_panic(NULL, "mémoire insuffisante");
    }
    if (n) memcpy(b->data + b->len, data, n);
    b->len += n;
    b->data[b->len] = 0;
}

// Un texte de Gallop connaît sa longueur, même s'il contient un octet nul.
static int64_t gp_net_size(const char *text) { return ((const gp_string *)((uintptr_t)text - offsetof(gp_string, data)))->len; }

// Des octets reçus, comme texte du C : un octet nul le couperait.
static const char *gp_net_as_text(gp_bytes *b, const char *from, size_t n) {
    b->len = 0;
    for (size_t i = 0; i < n;) {
        const char *zero = memchr(from + i, 0, n - i);
        size_t part = zero ? (size_t)(zero - from) - i : n - i;
        gp_bytes_add(b, from + i, part);
        i += part;
        if (zero) {
            gp_bytes_add(b, "\xEF\xBF\xBD", 3);
            i++;
        }
    }
    gp_bytes_add(b, "", 0);
    return b->data;
}

// --- Attendre ---

#ifndef GP_TASKS
static bool gp_pause(int *alarm) { *alarm = -1; return true; }
static void gp_resume(void) {}
#endif

// poll, sans se laisser interrompre par un signal. `timeout` en secondes ; négatif : sans limite. La dernière place de `p` est
// libre : l'arrêt de cette tâche y sonnera. -1 dans ce cas, ou en cas d'échec.
static int gp_net_poll(struct pollfd *p, size_t n, double timeout) {
    double end = gp_clock() + timeout;
    int alarm, r;
    fflush(stdout); // ce qui est déjà affiché doit se voir pendant l'attente
    if (!gp_pause(&alarm)) {
        errno = EINTR;
        return -1;
    }
    p[n] = (struct pollfd){alarm, POLLIN, 0};
    do {
        double left = timeout < 0 ? -1 : end - gp_clock();
        int ms = timeout < 0 ? -1 : left <= 0 ? 0 : left > 1e6 ? 1000000000 : (int)(left * 1000) + 1;
        r = poll(p, (nfds_t)n + 1, ms);
    } while (r < 0 && errno == EINTR);
    if (r > 0 && p[n].revents) {
        errno = EINTR;
        r = -1;
    }
    int why = errno;
    gp_resume();
    errno = why;
    return r;
}

static const char GP_NET_CLOSED[] = "cette connexion est fermée";

static bool gp_net_is_closed(GpSocket *s) { return __atomic_load_n(&s->w->is_closed, __ATOMIC_RELAXED); }

static bool gp_net_wait(GpSocket *s, short events) {
    struct pollfd p[2] = {{s->w->fd, events, 0}};
    int r = gp_net_poll(p, 1, s->timeout > 0 ? s->timeout : -1);
    if (gp_net_is_closed(s)) return gp_net_fail(s, GP_NET_CLOSED); // par une autre tâche, pendant l'attente
    if (r > 0) return true;
    return gp_net_fail(s, r ? "attente impossible : %s" : "délai dépassé%s", r ? strerror(errno) : "");
}

// Attend que l'une de ces sockets ait quelque chose à lire ; les autres deviennent -1.
static void gp_net_wait_any(int64_t *fds, int64_t n, double timeout) {
    struct pollfd *p = calloc((size_t)n + 1, sizeof *p);
    if (!p) gp_panic(NULL, "mémoire insuffisante");
    for (int64_t i = 0; i < n; i++) p[i] = (struct pollfd){(int)fds[i], POLLIN, 0};
    int r = gp_net_poll(p, (size_t)n, timeout);
    for (int64_t i = 0; i < n; i++) if (r <= 0 || !p[i].revents) fds[i] = -1;
    free(p);
}

// --- https : OpenSSL n'est chargé que si une adresse https sert vraiment ---

static struct {
    void *context;
    void *(*TLS_client_method)(void);
    void *(*SSL_CTX_new)(const void *);
    long (*SSL_CTX_ctrl)(void *, int, long, void *);
    int (*SSL_CTX_set_default_verify_paths)(void *);
    void (*SSL_CTX_set_verify)(void *, int, void *);
    void *(*SSL_new)(void *);
    void (*SSL_free)(void *);
    int (*SSL_set_fd)(void *, int);
    long (*SSL_ctrl)(void *, int, long, void *);
    int (*SSL_set1_host)(void *, const char *);
    void *(*SSL_get0_param)(void *);
    int (*X509_VERIFY_PARAM_set1_ip_asc)(void *, const char *);
    int (*SSL_connect)(void *);
    int (*SSL_read)(void *, void *, int);
    int (*SSL_write)(void *, const void *, int);
    int (*SSL_shutdown)(void *);
    int (*SSL_get_error)(const void *, int);
    long (*SSL_get_verify_result)(const void *);
    const char *(*X509_verify_cert_error_string)(long);
    void (*ERR_clear_error)(void);
} gp_tls;

static const char *gp_tls_find(void) {
    if (gp_tls.context) return NULL;
    void *lib = NULL;
    const char *names[] = {"libssl.so.3", "libssl.so.1.1", "libssl.so", "libssl.3.dylib", "libssl.dylib"};
    for (size_t i = 0; !lib && i < sizeof names / sizeof *names; i++) lib = dlopen(names[i], RTLD_NOW | RTLD_LOCAL);
    if (!lib) return "https demande OpenSSL, qui n'est pas installé sur cet ordinateur";
    #define GP_TLS(name) if (!(*(void **)&gp_tls.name = dlsym(lib, #name))) return "cette version d'OpenSSL ne convient pas : " #name " y manque"
    GP_TLS(TLS_client_method); GP_TLS(SSL_CTX_new); GP_TLS(SSL_CTX_ctrl); GP_TLS(SSL_CTX_set_default_verify_paths); GP_TLS(SSL_CTX_set_verify);
    GP_TLS(SSL_new); GP_TLS(SSL_free); GP_TLS(SSL_set_fd); GP_TLS(SSL_ctrl); GP_TLS(SSL_set1_host); GP_TLS(SSL_get0_param);
    GP_TLS(X509_VERIFY_PARAM_set1_ip_asc); GP_TLS(SSL_connect); GP_TLS(SSL_read); GP_TLS(SSL_write); GP_TLS(SSL_shutdown);
    GP_TLS(SSL_get_error); GP_TLS(SSL_get_verify_result); GP_TLS(X509_verify_cert_error_string); GP_TLS(ERR_clear_error);
    #undef GP_TLS
    void *context = gp_tls.SSL_CTX_new(gp_tls.TLS_client_method());
    if (!context) return "OpenSSL ne démarre pas";
    gp_tls.SSL_CTX_ctrl(context, 123, 0x0303, NULL);        // au moins TLS 1.2
    gp_tls.SSL_CTX_set_default_verify_paths(context);
    gp_tls.SSL_CTX_set_verify(context, 1, NULL);            // un certificat douteux est toujours refusé
    gp_tls.context = context;
    return NULL;
}

static const char *gp_tls_load(void) {
    gp_enter_common();
    const char *problem = gp_tls_find();
    gp_leave_common();
    return problem;
}

// OpenSSL écrit lui-même sur la socket : si l'autre est parti, le signal SIGPIPE arrêterait le programme.
static int gp_tls_call(GpSocket *s, int (*call)(void *), int (*read)(void *, void *, int), int (*write)(void *, const void *, int), void *data, int n) {
    sigset_t pipe, before, waiting;
    sigemptyset(&pipe);
    sigaddset(&pipe, SIGPIPE);
    sigpending(&waiting);
    pthread_sigmask(SIG_BLOCK, &pipe, &before);
    gp_tls.ERR_clear_error();
    int r = call ? call(s->w->tls) : read ? read(s->w->tls, data, n) : write(s->w->tls, data, n);
    int code = r > 0 ? 0 : gp_tls.SSL_get_error(s->w->tls, r);
    int number = 0;
    if (!sigismember(&waiting, SIGPIPE) && !sigpending(&waiting) && sigismember(&waiting, SIGPIPE)) sigwait(&pipe, &number);
    pthread_sigmask(SIG_SETMASK, &before, NULL);
    return r > 0 ? r : -code;
}

// Le résultat d'un appel à OpenSSL : vrai s'il faut le refaire, après avoir attendu.
static bool gp_tls_again(GpSocket *s, int result) {
    if (result == -2) return gp_net_wait(s, POLLIN);
    if (result == -3) return gp_net_wait(s, POLLOUT);
    return false;
}

static bool gp_tls_open(GpSocket *s, const char *host) {
    const char *problem = gp_tls_load();
    if (problem) return gp_net_fail(s, "%s", problem);
    s->w->tls = gp_tls.SSL_new(gp_tls.context);
    if (!s->w->tls) return gp_net_fail(s, "OpenSSL ne démarre pas");
    struct in6_addr ip;
    if (inet_pton(AF_INET, host, &ip) == 1 || inet_pton(AF_INET6, host, &ip) == 1) {
        gp_tls.X509_VERIFY_PARAM_set1_ip_asc(gp_tls.SSL_get0_param(s->w->tls), host);
    } else {
        gp_tls.SSL_ctrl(s->w->tls, 55, 0, (void *)host);       // le nom du site voulu, si plusieurs partagent cette adresse
        gp_tls.SSL_set1_host(s->w->tls, host);
    }
    gp_tls.SSL_set_fd(s->w->tls, s->w->fd);
    int r;
    while ((r = gp_tls_call(s, gp_tls.SSL_connect, NULL, NULL, NULL, 0)) <= 0) {
        if (gp_tls_again(s, r)) continue;
        if (s->error[0]) return false;
        long why = gp_tls.SSL_get_verify_result(s->w->tls);
        if (!why) return gp_net_fail(s, "%s ne répond pas en https", host);
        return gp_net_fail(s, "le certificat de %s est refusé : %s", host, why == 10 ? "il a expiré" : why == 9 ? "il n'est pas encore valable"
            : why == 62 || why == 64 ? "il appartient à un autre site" : why >= 18 && why <= 21 ? "aucune autorité connue ne l'a signé"
            : gp_tls.X509_verify_cert_error_string(why));
    }
    return true;
}

// --- Ouvrir et fermer ---

static GpSocket *gp_net_new(double timeout) {
    GpSocket *s = calloc(1, sizeof *s);
    gp_wire *w = calloc(1, sizeof *w);
    if (!s || !w) gp_panic(NULL, "mémoire insuffisante");
    w->fd = -1;
    w->refs = 1;
    s->w = w;
    s->timeout = timeout;
    gp_bytes_add(&w->in, "", 0);
    return s;
}

static void gp_net_shut(GpSocket *s) { // plus personne ne s'en sert
    if (s->w->tls) {
        gp_tls_call(s, gp_tls.SSL_shutdown, NULL, NULL, NULL, 0);
        gp_tls.SSL_free(s->w->tls);
        s->w->tls = NULL;
    }
    if (s->w->fd >= 0) close(s->w->fd);
    s->w->fd = -1;
}

static void gp_net_close(GpSocket *s) {
    s->is_closed = true;
    gp_enter_common();
    bool is_first = !s->w->is_closed, is_free = is_first && !s->w->users;   // une autre tâche la ferme peut-être déjà
    __atomic_store_n(&s->w->is_closed, true, __ATOMIC_RELAXED);
    if (is_first && !is_free) shutdown(s->w->fd, SHUT_RDWR);    // réveille les tâches qui s'en servent
    gp_leave_common();
    if (is_free) gp_net_shut(s);
}

static void gp_net_free(GpSocket *s) {
    gp_enter_common();
    bool is_last = --s->w->refs == 0;
    gp_leave_common();
    if (is_last) {
        gp_net_shut(s);
        free(s->w->in.data);
        free(s->w);
    }
    free(s->text.data);
    free(s);
}

#ifdef GP_TASKS
// Pour une autre tâche : la même socket, avec son propre délai et ses propres erreurs.
static void *gp_share_GpSocket(void *socket) {
    GpSocket *from = socket, *s = malloc(sizeof *s);
    if (!s) gp_panic(NULL, "mémoire insuffisante");
    *s = *from;
    s->text = (gp_bytes){0};
    s->error[0] = 0;
    gp_enter_common();
    s->w->refs++;
    gp_leave_common();
    return s;
}
#endif

// Avant de se servir d'une socket ouverte ; gp_net_leave doit suivre. `turn` : une seule tâche à la fois fait cela, ou NULL.
// Faux si elle est fermée, ou si l'on arrête cette tâche.
static bool gp_net_enter(GpSocket *s, bool *turn) {
    for (;;) {
        gp_enter_common();
        bool is_open = !s->w->is_closed && s->w->fd >= 0, is_mine = is_open && !(turn && *turn);
        if (is_mine) {
            s->w->users++;
            if (turn) *turn = true;
        }
        gp_leave_common();
        if (is_mine) return true;
        if (!is_open) return gp_net_fail(s, GP_NET_CLOSED);
        struct pollfd nothing[1];
        if (gp_net_poll(nothing, 0, 0.01) < 0) return gp_net_fail(s, "attente interrompue");
    }
}

static void gp_net_leave(GpSocket *s, bool *turn) {
    gp_enter_common();
    if (turn) *turn = false;
    bool is_last = --s->w->users == 0 && s->w->is_closed;
    gp_leave_common();
    if (is_last) gp_net_shut(s);
}

// De même pour lire. Si une autre tâche a fermé la connexion, il n'y a simplement plus rien à lire.
static bool gp_net_enter_read(GpSocket *s) {
    if (gp_net_enter(s, &s->w->is_reading)) return true;
    if (gp_net_is_closed(s) && !s->is_closed) s->error[0] = 0;
    return false;
}
static void gp_net_leave_read(GpSocket *s) {
    if (gp_net_is_closed(s) && !s->is_closed) s->error[0] = 0;
    gp_net_leave(s, &s->w->is_reading);
}

static void gp_net_timeout(GpSocket *s, double timeout) { s->timeout = timeout; }
static int gp_net_fd(GpSocket *s) { return s->w->fd; }
static int gp_net_port(GpSocket *s) { return s->port; }
static const char *gp_net_peer(GpSocket *s) { return s->peer; }
static int gp_net_peer_port(GpSocket *s) { return s->peer_port; }

static void gp_net_name_peer(GpSocket *s, const struct sockaddr_storage *a, socklen_t size) {
    char port[16];
    if (getnameinfo((const struct sockaddr *)a, size, s->peer, sizeof s->peer, port, sizeof port, NI_NUMERICHOST | NI_NUMERICSERV)) return;
    if (!strncmp(s->peer, "::ffff:", 7) && strchr(s->peer, '.')) memmove(s->peer, s->peer + 7, strlen(s->peer) - 6);
    s->peer_port = atoi(port);
}

// Les adresses de cet ordinateur ; NULL, et une raison dans s->error, si on ne les trouve pas.
static struct addrinfo *gp_net_find(GpSocket *s, const char *host, int64_t port, int type, int family, int flags) {
    if (port < 0 || port > 65535) {
        gp_net_fail(s, "port impossible : %lld ; il va de 1 à 65535", (long long)port);
        return NULL;
    }
    char service[16];
    snprintf(service, sizeof service, "%d", (int)port);
    struct addrinfo hints = {.ai_family = family, .ai_socktype = type, .ai_flags = flags | AI_NUMERICSERV}, *found = NULL;
    int alarm;
    if (!gp_pause(&alarm)) {    // d'autres tâches peuvent travailler pendant ce temps
        gp_net_fail(s, "attente interrompue");
        return NULL;
    }
    int r = getaddrinfo(host, service, &hints, &found);
    gp_resume();
    if (!r) return found;
    if (r == EAI_AGAIN) gp_net_fail(s, "adresse introuvable, peut-être faute de réseau : %.250s", host);
    else if (r == EAI_SYSTEM) gp_net_fail(s, "adresse introuvable : %.250s : %s", host, strerror(errno));
    else gp_net_fail(s, "adresse inconnue : %.250s", host);
    return NULL;
}

static bool gp_net_unblock(int fd) {
    return fcntl(fd, F_SETFD, FD_CLOEXEC) != -1 && fcntl(fd, F_SETFL, fcntl(fd, F_GETFL) | O_NONBLOCK) != -1;
}

static GpSocket *gp_net_connect(const char *host, int64_t port, bool is_secure, double timeout) {
    GpSocket *s = gp_net_new(timeout);
    struct addrinfo *all = gp_net_find(s, host, port, SOCK_STREAM, AF_UNSPEC, 0);
    int why = 0;
    for (struct addrinfo *a = all; a && s->w->fd < 0; a = a->ai_next) {
        s->w->fd = socket(a->ai_family, a->ai_socktype, a->ai_protocol);
        if (s->w->fd < 0 || !gp_net_unblock(s->w->fd)) why = errno;
        else if (!connect(s->w->fd, a->ai_addr, a->ai_addrlen)) break;
        else if (errno != EINPROGRESS) why = errno;
        else if (!gp_net_wait(s, POLLOUT)) why = ETIMEDOUT;
        else {
            socklen_t size = sizeof why;
            if (getsockopt(s->w->fd, SOL_SOCKET, SO_ERROR, &why, &size)) why = errno;
            if (!why) break;
        }
        s->error[0] = 0;
        if (s->w->fd >= 0) close(s->w->fd);
        s->w->fd = -1;
    }
    if (all) freeaddrinfo(all);
    if (s->w->fd < 0) {
        if (!s->error[0]) {
            const char *text = why == ECONNREFUSED ? "connexion refusée" : why == ETIMEDOUT ? "délai dépassé"
                : why == ENETUNREACH || why == EHOSTUNREACH ? "hors d'atteinte, peut-être faute de réseau" : strerror(why);
            gp_net_fail(s, "%s : %.250s:%d", text, host, (int)port);
        }
        return s;
    }
    int yes = 1;
    setsockopt(s->w->fd, IPPROTO_TCP, TCP_NODELAY, &yes, sizeof yes);
    struct sockaddr_storage peer;
    socklen_t size = sizeof peer;
    if (!getpeername(s->w->fd, (struct sockaddr *)&peer, &size)) gp_net_name_peer(s, &peer, size);
    if (is_secure && !gp_tls_open(s, host)) {
        if (s->w->tls) gp_tls.SSL_free(s->w->tls);
        s->w->tls = NULL;
        gp_net_close(s);
    }
    return s;
}

// Attend des connexions, ou des messages UDP. `host` vide : par toutes les adresses de cet ordinateur.
static GpSocket *gp_net_listen(const char *host, int64_t port, bool is_udp) {
    GpSocket *s = gp_net_new(0);
    int why = 0, yes = 1, no = 0;
    const int families[] = {AF_INET6, AF_INET};             // une socket IPv6 reçoit aussi l'IPv4 ; pour « localhost », l'IPv4 d'abord
    for (int i = 0; i < 2 && s->w->fd < 0 && !(host[0] && why == EADDRINUSE); i++) {
        int family = families[host[0] ? 1 - i : i];
        s->error[0] = 0;
        struct addrinfo *a = gp_net_find(s, host[0] ? host : NULL, port, is_udp ? SOCK_DGRAM : SOCK_STREAM, family, AI_PASSIVE);
        if (!a) continue;
        s->w->fd = socket(a->ai_family, a->ai_socktype, a->ai_protocol);
        s->w->is_v6 = a->ai_family == AF_INET6;
        if (s->w->fd >= 0 && !is_udp) setsockopt(s->w->fd, SOL_SOCKET, SO_REUSEADDR, &yes, sizeof yes);
        if (s->w->fd >= 0 && is_udp) setsockopt(s->w->fd, SOL_SOCKET, SO_BROADCAST, &yes, sizeof yes);
        if (s->w->fd >= 0 && s->w->is_v6) setsockopt(s->w->fd, IPPROTO_IPV6, IPV6_V6ONLY, &no, sizeof no);
        if (s->w->fd < 0 || !gp_net_unblock(s->w->fd) || bind(s->w->fd, a->ai_addr, a->ai_addrlen) || (!is_udp && listen(s->w->fd, 128))) {
            why = errno;
            if (s->w->fd >= 0) close(s->w->fd);
            s->w->fd = -1;
        }
        freeaddrinfo(a);
    }
    if (s->w->fd < 0) {
        if (why) s->error[0] = 0;
        if (why == EADDRINUSE) gp_net_fail(s, "le port %d est déjà utilisé", (int)port);
        else if (why == EACCES) gp_net_fail(s, "le port %d est réservé à l'administrateur ; prenez-en un à partir de 1024", (int)port);
        else if (why == EADDRNOTAVAIL) gp_net_fail(s, "cet ordinateur n'a pas l'adresse %.250s", host);
        else if (why) gp_net_fail(s, "impossible d'attendre sur le port %d : %s", (int)port, strerror(why));
        return s;
    }
    struct sockaddr_storage own;
    socklen_t size = sizeof own;
    if (!getsockname(s->w->fd, (struct sockaddr *)&own, &size))
        s->port = ntohs(s->w->is_v6 ? ((struct sockaddr_in6 *)&own)->sin6_port : ((struct sockaddr_in *)&own)->sin_port);
    return s;
}

static GpSocket *gp_net_accept(GpSocket *server) {
    GpSocket *s = gp_net_new(0);
    struct sockaddr_storage peer;
    socklen_t size = sizeof peer;
    bool good = gp_net_enter(server, NULL);
    while (good && (s->w->fd = accept(server->w->fd, (struct sockaddr *)&peer, &size)) < 0) {
        if (errno == EINTR || errno == ECONNABORTED) continue;
        good = errno == EAGAIN || errno == EWOULDBLOCK ? gp_net_wait(server, POLLIN)
            : gp_net_fail(server, "connexion impossible : %s", strerror(errno));
        if (!good) gp_net_leave(server, NULL);
    }
    if (!good) {
        if (gp_net_is_closed(server)) gp_net_fail(s, "ce serveur est fermé");
        else memcpy(s->error, server->error, sizeof s->error);
        server->error[0] = 0;
        return s;
    }
    gp_net_leave(server, NULL);
    int yes = 1;
    gp_net_unblock(s->w->fd);
    setsockopt(s->w->fd, IPPROTO_TCP, TCP_NODELAY, &yes, sizeof yes);
    gp_net_name_peer(s, &peer, size);
    return s;
}

// --- Recevoir ---

// Ajoute à s->w->in ce qui arrive. Faux si l'autre a fini, ou en cas d'échec. `waits` : attend qu'il arrive quelque chose.
static bool gp_net_fill(GpSocket *s, bool waits) {
    if (s->w->ended) return false;
    if (s->w->at) { // ce qui est déjà lu laisse sa place
        memmove(s->w->in.data, s->w->in.data + s->w->at, s->w->in.len - s->w->at);
        s->w->in.len -= s->w->at;
        s->w->at = 0;
    }
    char part[16384];
    for (;;) {
        int64_t n;
        if (s->w->tls) {
            n = gp_tls_call(s, NULL, gp_tls.SSL_read, NULL, part, sizeof part);
            if (gp_tls_again(s, (int)n)) continue;
            if (s->error[0]) return false;
            if (n < 0 && n != -6) return gp_net_fail(s, "la connexion a été coupée");
            if (n == -6) n = 0;
        } else {
            n = recv(s->w->fd, part, sizeof part, 0);
            if (n < 0 && errno == EINTR) continue;
            if (n < 0 && (errno == EAGAIN || errno == EWOULDBLOCK)) {
                if (!waits) return true;
                if (!gp_net_wait(s, POLLIN)) return false;
                continue;
            }
        }
        if (n <= 0) {       // fermée, proprement ou non
            s->w->ended = true;
            return false;
        }
        gp_bytes_add(&s->w->in, part, (size_t)n);
        return true;
    }
}

// La prochaine ligne, sans sa fin ; NULL s'il n'y en a plus. `limit` : sa plus grande longueur, ou 0.
static const char *gp_net_read_line_now(GpSocket *s, int64_t limit) {
    size_t seen = 0;
    for (;;) {
        size_t left = s->w->in.len - s->w->at;
        const char *from = s->w->in.data + s->w->at, *end = left > seen ? memchr(from + seen, '\n', left - seen) : NULL;
        size_t n = end ? (size_t)(end - from) : left;
        if (limit && n > (size_t)limit) {
            gp_net_fail(s, "ligne trop longue");
            return NULL;
        }
        if (!end) {
            seen = left;
            if (gp_net_fill(s, true)) continue;
            if (!left || s->error[0]) return NULL;
            from = s->w->in.data + s->w->at;
        }
        s->w->at += n + (end != NULL);
        if (n && from[n - 1] == '\r') n--;
        return gp_net_as_text(&s->text, from, n);
    }
}
static const char *gp_net_read_line(GpSocket *s, int64_t limit) {
    if (!gp_net_enter_read(s)) return NULL;
    const char *result = gp_net_read_line_now(s, limit);
    gp_net_leave_read(s);
    return result;
}

// Exactement `size` octets ; NULL si l'autre s'arrête avant.
static const char *gp_net_read_now(GpSocket *s, int64_t size) {
    while (s->w->in.len - s->w->at < (size_t)(size > 0 ? size : 0)) if (!gp_net_fill(s, true)) return NULL;
    const char *from = s->w->in.data + s->w->at;
    s->w->at += (size_t)(size > 0 ? size : 0);
    return gp_net_as_text(&s->text, from, (size_t)(size > 0 ? size : 0));
}
static const char *gp_net_read(GpSocket *s, int64_t size) {
    if (!gp_net_enter_read(s)) return NULL;
    const char *result = gp_net_read_now(s, size);
    gp_net_leave_read(s);
    return result;
}

// Tout ce que l'autre envoie, jusqu'à ce qu'il ferme la connexion.
static const char *gp_net_read_all_now(GpSocket *s) {
    while (gp_net_fill(s, true)) {}
    if (s->error[0]) return NULL;
    const char *from = s->w->in.data + s->w->at;
    size_t n = s->w->in.len - s->w->at;
    s->w->at = s->w->in.len;
    return gp_net_as_text(&s->text, from, n);
}
static const char *gp_net_read_all(GpSocket *s) {
    if (!gp_net_enter_read(s)) return NULL;
    const char *result = gp_net_read_all_now(s);
    gp_net_leave_read(s);
    return result;
}

// Où en est une demande reçue par un serveur web, sans jamais attendre : 0, elle n'est pas encore complète ; 1, son en-tête est là ;
// 2, il est trop long ; -1, l'autre est parti.
static int gp_net_pull_now(GpSocket *s) {
    bool more = gp_net_fill(s, false);
    size_t left = s->w->in.len - s->w->at;
    const char *from = s->w->in.data + s->w->at;
    if (left && (memmem(from, left, "\r\n\r\n", 4) || memmem(from, left, "\n\n", 2))) return 1;
    s->error[0] = 0;
    if (!more) return -1;
    return left > 65536 ? 2 : 0;
}
static int gp_net_pull(GpSocket *s) {
    if (!gp_net_enter_read(s)) return -1;
    int result = gp_net_pull_now(s);
    gp_net_leave_read(s);
    return result;
}

// --- Le corps d'un message HTTP ---

typedef struct {
    FILE *file;             // où le ranger ; sinon, il reste dans s->text
    int64_t done, limit;    // limite : 0 s'il n'y en a pas
} gp_net_sink;

static bool gp_net_take(GpSocket *s, gp_net_sink *to, int64_t size) { // -1 : jusqu'à la fermeture
    while (size) {
        size_t n = s->w->in.len - s->w->at;
        if (!n) {
            if (gp_net_fill(s, true)) continue;
            if (s->error[0]) return false;
            return size < 0 ? true : gp_net_fail(s, "la connexion a été coupée avant la fin");
        }
        if (size > 0 && n > (uint64_t)size) n = (size_t)size;
        to->done += (int64_t)n;
        if (to->limit && to->done > to->limit) return gp_net_fail(s, "texte trop long");
        if (!to->file) gp_bytes_add(&s->text, s->w->in.data + s->w->at, n);
        else if (fwrite(s->w->in.data + s->w->at, 1, n, to->file) != n) return gp_net_fail(s, "écriture impossible : %s", strerror(errno));
        s->w->at += n;
        if (size > 0) size -= (int64_t)n;
    }
    return true;
}

// `size` octets, -1 : jusqu'à la fermeture, ou -2 : par morceaux, chacun précédé de sa taille. `path` : le fichier où les ranger.
static bool gp_net_read_body_now(GpSocket *s, int64_t size, const char *path, int64_t limit) {
    gp_net_sink to = {NULL, 0, limit};
    if (path && !(to.file = fopen(path, "wb"))) return gp_net_fail(s, "impossible d'écrire « %.250s » : %s", path, strerror(errno));
    bool good = true;
    if (size != -2) {
        s->text.len = 0;
        good = gp_net_take(s, &to, size);
    }
    gp_bytes body = {0};
    while (size == -2) {
        const char *line = gp_net_read_line_now(s, 1000);       // elle se range dans s->text
        char *end = NULL;
        errno = 0;
        long long n = line && isxdigit((unsigned char)line[0]) ? strtoll(line, &end, 16) : -1;
        good = n >= 0 && !errno && (!*end || *end == ';' || *end == ' ');
        if (!good) {
            if (!s->error[0]) gp_net_fail(s, line ? "réponse incompréhensible" : "la connexion a été coupée avant la fin");
            break;
        }
        if (!n) {                                           // le dernier ; quelques en-têtes le suivent parfois
            while ((line = gp_net_read_line_now(s, 65536)) && line[0]) {}
            good = !s->error[0];
            break;
        }
        gp_bytes line_place = s->text;
        s->text = body;
        good = gp_net_take(s, &to, n);
        body = s->text;
        s->text = line_place;
        if (!good) break;
        line = gp_net_read_line_now(s, 10);
        good = line && !line[0];
        if (!good) {
            if (!s->error[0]) gp_net_fail(s, line ? "réponse incompréhensible" : "la connexion a été coupée avant la fin");
            break;
        }
    }
    if (size == -2) {
        free(s->text.data);
        s->text = body;
    }
    if (to.file && fclose(to.file) && good) good = gp_net_fail(s, "écriture impossible : %s", strerror(errno));
    return good;
}
static bool gp_net_read_body(GpSocket *s, int64_t size, const char *path, int64_t limit) {
    if (!gp_net_enter_read(s)) return false;
    bool result = gp_net_read_body_now(s, size, path, limit);
    gp_net_leave_read(s);
    return result;
}

// La taille du corps gardé par gp_net_read_body, si gp_net_body doit y changer quelque chose pour en faire un texte ; sinon 0.
static int64_t gp_net_body_size(GpSocket *s, bool is_latin) {
    for (size_t i = 0; i < s->text.len;) {
        int n = gp_utf8_check(s->text.data + i, (int64_t)(s->text.len - i));
        if (!n || !s->text.data[i] || (is_latin && n > 1)) return (int64_t)s->text.len;
        i += (size_t)n;
    }
    return 0;
}
static void gp_net_body_bytes(GpSocket *s, int64_t *bytes) {
    for (size_t i = 0; i < s->text.len; i++) bytes[i] = (unsigned char)s->text.data[i];
}

// Le corps gardé par gp_net_read_body. `is_latin` : il est en ISO-8859-1, comme sur certains vieux sites.
static const char *gp_net_body(GpSocket *s, bool is_latin) {
    gp_bytes from = s->text, to = {0};
    if (!is_latin) gp_net_as_text(&to, from.data ? from.data : "", from.len);
    else {
        for (size_t i = 0; i < from.len; i++) {
            unsigned char c = (unsigned char)from.data[i], two[2] = {0xC0 | c >> 6, 0x80 | (c & 0x3F)};
            if (c) gp_bytes_add(&to, c < 0x80 ? &c : two, c < 0x80 ? 1 : 2);
        }
        gp_bytes_add(&to, "", 0);
    }
    free(from.data);
    s->text = to;
    return to.data;
}

// --- Envoyer ---

static bool gp_net_send(GpSocket *s, const char *data, int64_t size) {
    while (size > 0) {
        int64_t n;
        if (s->w->tls) {
            n = gp_tls_call(s, NULL, NULL, gp_tls.SSL_write, (void *)data, size > 16384 ? 16384 : (int)size);
            if (gp_tls_again(s, (int)n)) continue;
            if (s->error[0]) return false;
            if (n <= 0) return gp_net_fail(s, "l'autre a fermé la connexion");
        } else {
            n = send(s->w->fd, data, (size_t)size, MSG_NOSIGNAL);
            if (n < 0 && errno == EINTR) continue;
            if (n < 0 && (errno == EAGAIN || errno == EWOULDBLOCK)) {
                if (!gp_net_wait(s, POLLOUT)) return false;
                continue;
            }
            if (n < 0) return gp_net_fail(s, errno == EPIPE || errno == ECONNRESET ? "l'autre a fermé la connexion" : "envoi impossible : %s", strerror(errno));
        }
        data += n;
        size -= n;
    }
    return true;
}

static bool gp_net_write(GpSocket *s, const char *text) {
    if (!gp_net_enter(s, &s->w->is_writing)) return false;
    bool good = gp_net_send(s, text, gp_net_size(text));
    gp_net_leave(s, &s->w->is_writing);
    return good;
}

// La taille d'un fichier que l'on peut envoyer ; -1 s'il est introuvable, ou si c'est un dossier.
static int64_t gp_net_file_size(const char *path) {
    struct stat st;
    return strlen(path) == (size_t)gp_net_size(path) && !stat(path, &st) && S_ISREG(st.st_mode) && !access(path, R_OK) ? (int64_t)st.st_size : -1;
}

// Exactement `size` octets, même si le fichier change entre-temps.
static bool gp_net_send_file_now(GpSocket *s, const char *path, int64_t size) {
    FILE *f = fopen(path, "rb");
    if (!f) return gp_net_fail(s, "impossible de lire « %.250s »", path);
    char part[65536];
    bool good = true;
    while (good && size > 0) {
        size_t n = fread(part, 1, size < (int64_t)sizeof part ? (size_t)size : sizeof part, f);
        good = n ? gp_net_send(s, part, (int64_t)n) : gp_net_fail(s, "« %.250s » a changé pendant son envoi", path);
        size -= (int64_t)n;
    }
    fclose(f);
    return good;
}
static bool gp_net_send_file(GpSocket *s, const char *path, int64_t size) {
    if (!gp_net_enter(s, &s->w->is_writing)) return false;
    bool result = gp_net_send_file_now(s, path, size);
    gp_net_leave(s, &s->w->is_writing);
    return result;
}

// Ferme une connexion dont on n'a pas lu toute la demande. Sans attendre un peu, la réponse serait perdue avec le reste.
static void gp_net_finish(GpSocket *s) {
    if (!gp_net_enter_read(s)) return;
    shutdown(s->w->fd, SHUT_WR);
    double end = gp_clock() + 1;
    s->timeout = 0.3;
    while (gp_clock() < end) {
        s->w->in.len = s->w->at = 0;
        if (!gp_net_fill(s, true)) break;
    }
    gp_net_leave_read(s);
    s->error[0] = 0;
    gp_net_close(s);
}

// --- UDP ---

static bool gp_net_send_to_now(GpSocket *s, const char *host, int64_t port, const char *text) {
    struct addrinfo *a = gp_net_find(s, host, port, SOCK_DGRAM, s->w->is_v6 ? AF_INET6 : AF_INET, s->w->is_v6 ? AI_V4MAPPED | AI_ALL : 0);
    if (!a) return false;
    struct addrinfo *to = a;    // l'IPv4 d'abord : bien des programmes n'écoutent qu'elle
    for (struct addrinfo *b = a; s->w->is_v6 && b; b = b->ai_next)
        if (IN6_IS_ADDR_V4MAPPED(&((struct sockaddr_in6 *)b->ai_addr)->sin6_addr)) { to = b; break; }
    ssize_t n;
    bool good = true;
    while (good && (n = sendto(s->w->fd, text, (size_t)gp_net_size(text), MSG_NOSIGNAL, to->ai_addr, to->ai_addrlen)) < 0) {
        if (errno == EINTR) continue;
        if (errno == EAGAIN || errno == EWOULDBLOCK) good = gp_net_wait(s, POLLOUT);
        else if (errno == EMSGSIZE) good = gp_net_fail(s, "message trop long pour l'UDP : %lld octets, sur 65507 au plus", (long long)gp_net_size(text));
        else good = gp_net_fail(s, "envoi impossible à %.250s:%d : %s", host, (int)port, strerror(errno));
    }
    freeaddrinfo(a);
    return good;
}
static bool gp_net_send_to(GpSocket *s, const char *host, int64_t port, const char *text) {
    if (!gp_net_enter(s, NULL)) return false;
    bool result = gp_net_send_to_now(s, host, port, text);
    gp_net_leave(s, NULL);
    return result;
}

// Le prochain message ; gp_net_peer et gp_net_peer_port disent ensuite d'où il vient.
static const char *gp_net_receive_now(GpSocket *s) {
    static _Thread_local char part[65536];
    for (;;) {
        struct sockaddr_storage peer;
        socklen_t size = sizeof peer;
        ssize_t n = recvfrom(s->w->fd, part, sizeof part, 0, (struct sockaddr *)&peer, &size);
        if (n >= 0) {
            gp_net_name_peer(s, &peer, size);
            return gp_net_as_text(&s->text, part, (size_t)n);
        }
        if (errno == EINTR) continue;
        if (errno != EAGAIN && errno != EWOULDBLOCK) {
            gp_net_fail(s, "réception impossible : %s", strerror(errno));
            return NULL;
        }
        if (!gp_net_wait(s, POLLIN)) return NULL;
    }
}
static const char *gp_net_receive(GpSocket *s) {
    if (!gp_net_enter(s, NULL)) return NULL;
    const char *result = gp_net_receive_now(s);
    gp_net_leave(s, NULL);
    return result;
}

// --- Adresses ---

GP_LOCAL gp_bytes gp_net_encoded, gp_net_raw, gp_net_decoded;   // ce que l'on a rendu en dernier
static void gp_net_clean(void) {
    free(gp_net_encoded.data);
    free(gp_net_raw.data);
    free(gp_net_decoded.data);
    gp_net_encoded = gp_net_raw = gp_net_decoded = (gp_bytes){0};
}

// é -> %C3%A9. `keep` : les signes à laisser tels quels, en plus des lettres et des chiffres.
static const char *gp_net_encode(const char *text, const char *keep) {
    gp_bytes *to = &gp_net_encoded;
    gp_clean_later(gp_net_clean);
    to->len = 0;
    for (int64_t i = 0, n = gp_net_size(text); i < n; i++) {
        unsigned char c = (unsigned char)text[i];
        char three[4];
        if (c && c < 0x80 && (isalnum(c) || strchr(keep, c))) gp_bytes_add(to, &c, 1);
        else gp_bytes_add(to, three, (size_t)snprintf(three, sizeof three, "%%%02X", c));
    }
    gp_bytes_add(to, "", 0);
    return to->data;
}

// %C3%A9 -> é. `is_form` : un « + » est une espace, comme dans ce qui suit le « ? » d'une adresse.
static const char *gp_net_decode(const char *text, bool is_form) {
    gp_bytes *raw = &gp_net_raw;
    gp_clean_later(gp_net_clean);
    raw->len = 0;
    for (int64_t i = 0, n = gp_net_size(text); i < n; i++) {
        char c = text[i];
        if (c == '+' && is_form) c = ' ';
        else if (c == '%' && i + 2 < n && isxdigit((unsigned char)text[i + 1]) && isxdigit((unsigned char)text[i + 2])) {
            char two[3] = {text[i + 1], text[i + 2], 0};
            c = (char)strtol(two, NULL, 16);
            i += 2;
        }
        gp_bytes_add(raw, &c, 1);
    }
    return gp_net_as_text(&gp_net_decoded, raw->data ? raw->data : "", raw->len);
}
