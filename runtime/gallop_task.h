// Les tâches, pour runtime/tasks.gp : ce fichier ne s'ajoute qu'aux programmes qui en lancent.
//
// Chaque tâche est un fil (thread) du système, qui a sa propre mémoire. Ce qu'elle reçoit est recopié, et ce qu'elle renvoie
// change de main quand elle est finie : deux fils ne touchent donc jamais au même objet du programme. Ce qu'ils ont en
// commun, les tâches et les canaux, ne se lit et ne s'écrit que dans ce fichier, en tenant toujours le même verrou.
#include <pthread.h>
#include <sched.h>

typedef gp_obj GpObject;
typedef struct gp_waiter gp_waiter;
typedef struct { gp_waiter *first, *last; } gp_queue;

// Un fil qui attend.
struct gp_waiter {
    pthread_cond_t bell;
    bool is_woken, is_good;         // réveillé, et par ce qu'il attendait
    bool has_limit;                 // il se réveillera de toute façon
    const char *where, *what;       // pour dire ce qui bloque le programme
    gp_queue *queue;
    gp_waiter *before, *after;      // dans cette file
    gp_waiter *older, *newer;       // parmi tous ceux qui attendent
};

typedef struct GpTask {
    int refs;                       // les Task du programme qui la désignent, plus une tant qu'elle n'est pas finie
    bool is_done, is_cancelled;
    bool is_seen;                   // l'erreur qui l'a arrêtée est sortie de wait
    gp_func *job;                   // ce qu'elle doit faire
    void *result;                   // le tableau où elle range ce qu'elle renvoie
    void *statics;
    gp_error *error;
    bool has_seed;
    int64_t seed;
    const char *where;              // la ligne qui l'a lancée
    gp_queue waiting;               // ceux qui attendent sa fin
    gp_waiter *rest;                // où elle attend, si on peut l'interrompre
    int alarm[2];                   // un tuyau, pour interrompre une attente du réseau
    struct GpTask *next;            // derrière elle, parmi celles qui attendent leur tour
} GpTask;

static pthread_mutex_t gp_lock = PTHREAD_MUTEX_INITIALIZER;
static pthread_condattr_t gp_steady;
static pthread_attr_t gp_thread;
static GpTask *gp_next_task, *gp_last_task;     // celles qui attendent leur tour
static int gp_awake = 1;        // les fils qui travaillent, dont celui du programme principal
static int gp_alive = 1;        // de même, avec ceux qui n'attendent que pour un temps
static int gp_most_awake;       // on n'en lance pas d'autre au-delà
static int gp_unfinished;       // les tâches lancées et pas encore finies
static gp_queue gp_ending;      // le programme principal, une fois terminé
static gp_waiter *gp_newest;    // de tous ceux qui attendent
static _Thread_local GpTask *gp_task;   // NULL dans le programme principal

static bool gp_is_task(void) { return gp_task != NULL; }

static int gp_processors(void) {
#ifdef CPU_COUNT
    cpu_set_t set;
    if (!sched_getaffinity(0, sizeof set, &set)) return CPU_COUNT(&set);
#endif
    long n = sysconf(_SC_NPROCESSORS_ONLN);
    return n > 0 ? (int)n : 1;
}

static void gp_prepare(void) { // une seule fois, avec la première tâche
    if (gp_most_awake) return;
    gp_most_awake = gp_processors() * 4 > 32 ? gp_processors() * 4 : 32;
    pthread_condattr_init(&gp_steady);
    pthread_condattr_setclock(&gp_steady, CLOCK_MONOTONIC);
    size_t stack = 0;
    pthread_attr_init(&gp_thread);
    pthread_attr_setdetachstate(&gp_thread, PTHREAD_CREATE_DETACHED);
    pthread_attr_getstacksize(&gp_thread, &stack);
    if (stack < 8u << 20) pthread_attr_setstacksize(&gp_thread, 8u << 20);
}

// --- Attendre ---

static void *gp_run_task(void *first);

// Lance les tâches qui attendent leur tour, sans dépasser le nombre de fils qui travaillent. Celles qui dorment ou attendent
// ne comptent pas. Dix mille tâches qui lisent chacune un fichier n'en ouvrent donc que quelques-uns à la fois.
static void gp_launch(void) {
    while (gp_next_task && gp_awake < gp_most_awake) {
        GpTask *t = gp_next_task;
        pthread_t thread;
        if (pthread_create(&thread, &gp_thread, gp_run_task, t)) { // la prochaine finie la prendra
            if (!gp_awake) gp_panic(t->where, "impossible de lancer cette tâche : trop de tâches ou de programmes en cours");
            return;
        }
        gp_next_task = t->next;
        gp_awake++;
        gp_alive++;
    }
}

// Plus personne ne travaille : ceux qui attendent attendraient toujours.
static void gp_check_stuck(void) {
    if (gp_alive || !gp_newest) return;
    static const char *const order[] = {"receive", "send", "wait"};
    gp_waiter *main = NULL;
    for (int i = 0; i < 3 && !main; i++)
        for (gp_waiter *w = gp_newest; w; w = w->older) if (w->where && !strcmp(w->what, order[i])) main = w;
    char text[1000];
    int n = snprintf(text, sizeof text, "le programme est bloqué : %s", !main ? "ses tâches attendent toujours"
        : !strcmp(main->what, "receive") ? "ce message n'arrivera jamais, car plus personne ne peut l'envoyer ; quand il n'y a plus rien "
          "à envoyer, fermez le canal avec close()"
        : !strcmp(main->what, "send") ? "ce canal est plein, et plus personne ne peut y recevoir"
        : "cette tâche attend la fin d'une autre, qui attend toujours");
    int more = 0;
    for (gp_waiter *w = gp_newest; w && more < 5; w = w->older) {
        if (w == main || !w->where) continue;
        n += snprintf(text + n, sizeof text - (size_t)n, "%s%.100s (%s)", more++ ? ", " : "\n    attendent aussi : ", w->where, w->what);
    }
    gp_panic(main ? main->where : NULL, text);
}

// Un destructeur va au bout de son travail, même si l'on arrête sa tâche.
static bool gp_is_stopped(void) { return gp_task && !gp_destructors && __atomic_load_n(&gp_task->is_cancelled, __ATOMIC_RELAXED); }

static void gp_leave_queue(gp_waiter *w) {
    if (w->before) w->before->after = w->after; else w->queue->first = w->after;
    if (w->after) w->after->before = w->before; else w->queue->last = w->before;
    if (w->newer) w->newer->older = w->older; else gp_newest = w->older;
    if (w->older) w->older->newer = w->newer;
    gp_awake++;
    if (!w->has_limit) gp_alive++;
}

// Réveille ce fil, qui repart dès que le verrou est rendu. Il compte aussitôt parmi ceux qui travaillent : le programme n'a
// ainsi jamais l'air bloqué à tort.
static void gp_wake(gp_waiter *w, bool good) {
    gp_leave_queue(w);
    w->is_woken = true;
    w->is_good = good;
    pthread_cond_signal(&w->bell);
}

// Attend dans cette file d'être réveillé, au plus `seconds`, ou sans limite si c'est négatif. Le verrou est tenu, sauf pendant
// l'attente. Faux si le délai est passé, ou si l'on arrête cette tâche. `is_firm` : rien ne l'interrompt.
static bool gp_rest(gp_queue *queue, double seconds, const char *what, bool is_firm) {
    is_firm |= !gp_task || gp_destructors;
    if (!is_firm && gp_is_stopped()) return false;
    gp_prepare();
    gp_waiter me = {.has_limit = seconds >= 0, .where = gp_site, .what = what, .queue = queue, .before = queue->last, .older = gp_newest};
    struct timespec end = {0};
    if (me.has_limit) {
        double at = gp_clock() + (seconds < 1e9 ? seconds : 1e9);
        end.tv_sec = (time_t)at;
        end.tv_nsec = (long)((at - (double)end.tv_sec) * 1e9);
    }
    pthread_cond_init(&me.bell, &gp_steady);
    if (me.before) me.before->after = &me; else queue->first = &me;
    queue->last = &me;
    if (me.older) me.older->newer = &me;
    gp_newest = &me;
    if (!is_firm) gp_task->rest = &me;
    gp_awake--;
    if (!me.has_limit) gp_alive--;
    gp_launch();
    gp_check_stuck();
    int late = 0;
    while (!me.is_woken && late != ETIMEDOUT) {
        late = me.has_limit ? pthread_cond_timedwait(&me.bell, &gp_lock, &end) : pthread_cond_wait(&me.bell, &gp_lock);
    }
    if (!me.is_woken) gp_leave_queue(&me);
    if (!is_firm) gp_task->rest = NULL;
    pthread_cond_destroy(&me.bell);
    return me.is_good;
}

static void gp_wake_all(gp_queue *queue) { while (queue->first) gp_wake(queue->first, true); }

// --- Arrêter une tâche ---

// Si l'on a demandé à cette tâche de s'arrêter, elle quitte ici ce qu'elle faisait, comme avec une erreur que rien n'attrape.
static bool gp_try_stop(void) {
    if (!gp_is_stopped()) return false;
    if (!gp_thrown) gp_thrown = &gp_stopped;
    return true;
}

static void gp_cancel_locked(GpTask *t) {
    if (t->is_done) return;
    __atomic_store_n(&t->is_cancelled, true, __ATOMIC_RELAXED);
    if (t->rest) gp_wake(t->rest, false);
    if (t->alarm[1] >= 0 && write(t->alarm[1], "", 1) < 0) {} // plein : il sonne déjà
}

static void gp_task_cancel(GpTask *t) {
    pthread_mutex_lock(&gp_lock);
    gp_cancel_locked(t);
    pthread_mutex_unlock(&gp_lock);
}

// Autour d'une attente du système, comme celle du réseau : d'autres tâches peuvent travailler pendant ce temps. `alarm` reçoit
// ce qu'il faut surveiller en même temps, ou -1. Faux si l'on arrête déjà cette tâche.
static bool gp_pause(int *alarm) {
    *alarm = -1;
    pthread_mutex_lock(&gp_lock);
    bool good = !gp_is_stopped();
    if (good && gp_task && !gp_destructors) {
        bool is_new = gp_task->alarm[0] < 0;
        if (is_new && pipe(gp_task->alarm)) gp_panic(gp_site, "trop de fichiers ou de connexions ouverts");
        for (int i = 0; i < 2 && is_new; i++) {
            fcntl(gp_task->alarm[i], F_SETFD, FD_CLOEXEC);
            fcntl(gp_task->alarm[i], F_SETFL, O_NONBLOCK);
        }
        *alarm = gp_task->alarm[0];
    }
    if (good) {
        gp_awake--;
        if (gp_most_awake) gp_launch();
    }
    pthread_mutex_unlock(&gp_lock);
    return good;
}
static void gp_resume(void) {
    pthread_mutex_lock(&gp_lock);
    gp_awake++;
    pthread_mutex_unlock(&gp_lock);
}

static void gp_try_sleep(double seconds) {
    fflush(stdout);
    if (!(seconds > 0)) seconds = 0;
    gp_queue nobody = {0};
    pthread_mutex_lock(&gp_lock);
    double end = gp_clock() + seconds, left = seconds;
    while (left > 0 && !(gp_is_stopped())) {
        gp_rest(&nobody, left, "sleep", false);
        left = end - gp_clock();
    }
    pthread_mutex_unlock(&gp_lock);
    gp_try_stop();
}

// --- Lancer une tâche et attendre sa fin ---

static void gp_task_forget(GpTask *t) { // plus personne ne la désigne, et elle est finie
    if (t->error && t->error != &gp_stopped && !t->is_seen) { // sinon, personne ne saurait qu'elle a échoué
        gp_thrown = t->error;
        gp_report_uncaught("une tâche", NULL);
        gp_stop(101);
    }
    gp_release(t->error);
    gp_release(t->result);
    for (int i = 0; i < 2; i++) if (t->alarm[i] >= 0) close(t->alarm[i]);
    free(t);
}

static void gp_task_free(GpTask *t) {
    pthread_mutex_lock(&gp_lock);
    bool is_last = --t->refs == 0;
    pthread_mutex_unlock(&gp_lock);
    if (is_last) gp_task_forget(t);
}

static void *gp_share_GpTask(void *task) {
    pthread_mutex_lock(&gp_lock);
    ((GpTask *)task)->refs++;
    pthread_mutex_unlock(&gp_lock);
    return task;
}

// Un fil : il fait le travail de cette tâche, puis celui de la prochaine s'il y en a une.
static void *gp_run_task(void *first) {
    for (GpTask *t = first; t;) {
        gp_task = t;
        gp_site = t->where;
        gp_random_ready = false;
        if (t->has_seed) gp_seed_random(t->seed);
        if (t->statics) gp_statics_install(t->statics);
        if (!gp_is_stopped()) ((void (*)(gp_func *))t->job->code)(t->job);
        else gp_thrown = &gp_stopped;
        t->error = gp_thrown;
        gp_thrown = NULL;
        gp_release(t->job);     // ce qu'elle garde disparaît avant qu'on la dise finie
        gp_statics_end();
        gp_clean();
        pthread_mutex_lock(&gp_lock);
        t->is_done = true;
        gp_wake_all(&t->waiting);
        bool is_last = --t->refs == 0;
        pthread_mutex_unlock(&gp_lock);
        if (is_last) gp_task_forget(t);
        gp_task = NULL;

        pthread_mutex_lock(&gp_lock);
        if (--gp_unfinished == 0) gp_wake_all(&gp_ending);
        t = gp_awake <= gp_most_awake ? gp_next_task : NULL;
        if (t) gp_next_task = t->next;
        else {
            gp_awake--;
            gp_alive--;
            gp_check_stuck();
        }
        pthread_mutex_unlock(&gp_lock);
    }
    return NULL;
}

// Lance cette fonction, qui range ce qu'elle renvoie dans le tableau `result`. La tâche reçoit une copie des deux.
static GpTask *gp_task_start(void *job, void *result, bool has_statics) {
    GpTask *t = calloc(1, sizeof *t);
    if (!t) gp_panic(gp_site, "mémoire insuffisante");
    gp_copier c = {0};
    t->job = gp_copy_object(&c, job);
    t->result = gp_copy_object(&c, result);
    if (has_statics) t->statics = gp_statics_copy(&c);
    gp_copy_end(&c);
    gp_release(job);
    gp_release(result);
    t->refs = 2;
    t->alarm[0] = t->alarm[1] = -1;
    t->where = gp_site;
    t->has_seed = gp_random_ready;
    if (t->has_seed) t->seed = (int64_t)gp_random();
    pthread_mutex_lock(&gp_lock);
    gp_prepare();
    if (gp_next_task) gp_last_task->next = t; else gp_next_task = t;
    gp_last_task = t;
    gp_unfinished++;
    gp_launch();
    pthread_mutex_unlock(&gp_lock);
    return t;
}

static bool gp_task_is_done(GpTask *t) {
    pthread_mutex_lock(&gp_lock);
    bool done = t->is_done;
    pthread_mutex_unlock(&gp_lock);
    return done;
}

// Attend sa fin, au plus `seconds`, ou sans limite si c'est négatif. Si une erreur l'a arrêtée, elle sort d'ici à son tour.
static bool gp_try_wait(GpTask *t, double seconds) {
    if (isnan(seconds)) seconds = 0;
    if (!gp_task_is_done(t)) fflush(stdout); // ce qui est déjà affiché doit se voir pendant l'attente
    double end = gp_clock() + seconds, left = seconds;
    pthread_mutex_lock(&gp_lock);
    if (t == gp_task && !t->is_done) gp_panic(gp_site, "une tâche ne peut pas attendre sa propre fin");
    while (!t->is_done && !gp_is_stopped() && (seconds < 0 || left > 0)) {
        gp_rest(&t->waiting, left, "wait", false);
        if (seconds >= 0) left = end - gp_clock();
    }
    bool done = t->is_done;
    if (done && t->error) t->is_seen = true;
    pthread_mutex_unlock(&gp_lock);
    if (!done) gp_try_stop();
    else if (t->error && t->error != &gp_stopped) gp_thrown = gp_twin(t->error);
    return done;
}

// L'arrête, et attend sa fin quoi qu'il arrive. Pour les tâches du langage lui-même, qui ne tardent jamais.
static void gp_task_end(GpTask *t) {
    pthread_mutex_lock(&gp_lock);
    gp_cancel_locked(t);
    while (!t->is_done) gp_rest(&t->waiting, -1, "wait", true);
    t->is_seen = true;
    pthread_mutex_unlock(&gp_lock);
}

// Une fois finie : l'a-t-on arrêtée en route ?
static bool gp_task_was_stopped(GpTask *t) { return t->error == &gp_stopped; }

// Le tableau qu'elle a rempli. S'il ne reste qu'une Task pour la désigner, il change de main ; sinon, chacune a sa copie.
static GpObject *gp_task_result(GpTask *t) {
    pthread_mutex_lock(&gp_lock);
    bool is_alone = t->refs == 1;
    pthread_mutex_unlock(&gp_lock);
    if (!is_alone) return gp_twin(t->result);
    void *result = t->result;
    t->result = NULL;
    return result;
}

// Le programme principal est terminé : il attend ses tâches.
static void gp_tasks_finish(void) {
    fflush(stdout);
    gp_site = NULL;
    pthread_mutex_lock(&gp_lock);
    while (gp_unfinished) gp_rest(&gp_ending, -1, "end", true);
    pthread_mutex_unlock(&gp_lock);
}

// --- Canaux ---

typedef struct GpChannel {
    int refs;
    bool is_closed;
    int64_t most;                   // messages en attente au plus ; 0 : sans limite
    void **messages;                // en rond : le premier à sortir est à la place `first`
    size_t first, count, cap;
    gp_queue receivers, senders;
} GpChannel;

static GpChannel *gp_channel_new(int64_t most) {
    GpChannel *c = calloc(1, sizeof *c);
    if (!c) gp_panic(gp_site, "mémoire insuffisante");
    c->refs = 1;
    c->most = most;
    return c;
}

static void *gp_share_GpChannel(void *channel) {
    pthread_mutex_lock(&gp_lock);
    ((GpChannel *)channel)->refs++;
    pthread_mutex_unlock(&gp_lock);
    return channel;
}

static void gp_channel_free(GpChannel *c) {
    pthread_mutex_lock(&gp_lock);
    bool is_last = --c->refs == 0;
    pthread_mutex_unlock(&gp_lock);
    if (!is_last) return;
    for (size_t i = 0; i < c->count; i++) gp_release(c->messages[(c->first + i) & (c->cap - 1)]);
    free(c->messages);
    free(c);
}

// Envoie une copie de ce message, un tableau d'un élément. Faux si le canal est fermé.
static bool gp_try_send(GpChannel *c, void *message) {
    void *copy = gp_twin(message);
    gp_release(message);
    pthread_mutex_lock(&gp_lock);
    while (!c->is_closed && c->most && c->count >= (size_t)c->most && !gp_is_stopped()) gp_rest(&c->senders, -1, "send", false);
    bool is_full = !c->is_closed && c->most && c->count >= (size_t)c->most;     // on arrête cette tâche
    bool good = !c->is_closed && !is_full;
    if (good) {
        if (c->count == c->cap) {
            size_t cap = c->cap ? c->cap * 2 : 16;
            void **messages = malloc(cap * sizeof *messages);
            if (!messages) gp_panic(gp_site, "mémoire insuffisante");
            for (size_t i = 0; i < c->count; i++) messages[i] = c->messages[(c->first + i) & (c->cap - 1)];
            free(c->messages);
            c->messages = messages;
            c->first = 0;
            c->cap = cap;
        }
        c->messages[(c->first + c->count++) & (c->cap - 1)] = copy;
        if (c->receivers.first) gp_wake(c->receivers.first, true);
    }
    pthread_mutex_unlock(&gp_lock);
    if (!good) gp_release(copy);
    if (is_full) gp_try_stop();
    return good;
}

// Le prochain message, ou NULL si le canal est fermé et vide, ou si le délai est passé.
static GpObject *gp_try_receive(GpChannel *c, double seconds) {
    if (gp_try_stop()) return NULL;
    if (isnan(seconds)) seconds = 0;
    pthread_mutex_lock(&gp_lock);
    if (!c->count && !c->is_closed && seconds) { // ce qui est déjà affiché doit se voir pendant l'attente
        pthread_mutex_unlock(&gp_lock);
        fflush(stdout);
        pthread_mutex_lock(&gp_lock);
    }
    double end = seconds > 0 ? gp_clock() + seconds : 0, left = seconds;
    while (!c->count && !c->is_closed && !gp_is_stopped() && (seconds < 0 || left > 0)) {
        gp_rest(&c->receivers, left, "receive", false);
        if (seconds >= 0) left = end - gp_clock();
    }
    void *message = NULL;
    if (c->count) {
        message = c->messages[c->first];
        c->first = (c->first + 1) & (c->cap - 1);
        c->count--;
        if (c->senders.first) gp_wake(c->senders.first, true);
    }
    pthread_mutex_unlock(&gp_lock);
    if (!message) gp_try_stop();
    return message;
}

static void gp_channel_close(GpChannel *c) {
    pthread_mutex_lock(&gp_lock);
    c->is_closed = true;
    gp_wake_all(&c->receivers);
    gp_wake_all(&c->senders);
    pthread_mutex_unlock(&gp_lock);
}

// De même, et les messages déjà envoyés sont perdus.
static void gp_channel_drop(GpChannel *c) {
    gp_channel_close(c);
    for (;;) {
        pthread_mutex_lock(&gp_lock);
        void *message = c->count ? c->messages[c->first] : NULL;
        if (message) {
            c->first = (c->first + 1) & (c->cap - 1);
            c->count--;
        }
        pthread_mutex_unlock(&gp_lock);
        if (!message) return;
        gp_release(message);
    }
}

// --- Partager un tableau entre plusieurs tâches ---

// Pour parallelMap : chaque tâche prend les prochains éléments quand elle a fini les siens. Elle les recopie elle-même, pendant
// que celle qui possède le tableau attend.
typedef struct GpShare {
    int refs;
    gp_array *items;
    int64_t next;                   // le prochain élément à donner
    int64_t failed;                 // le premier pour lequel une erreur est sortie, ou -1
    GpTask *failer;                 // la tâche qui s'en occupait
    int64_t workers;
    bool has_seed;
    uint64_t seed;
} GpShare;

static _Thread_local int64_t gp_share_place; // le rang du premier élément reçu en dernier

static GpShare *gp_share_new(void *items) {
    GpShare *s = calloc(1, sizeof *s);
    if (!s) gp_panic(gp_site, "mémoire insuffisante");
    int64_t len = ((gp_array *)items)->len, most = gp_processors();
    *s = (GpShare){.refs = 1, .items = items, .failed = -1, .workers = len < most ? len : most, .has_seed = gp_random_ready};
    if (s->has_seed) s->seed = gp_random();
    return s;
}

static void *gp_share_GpShare(void *share) {
    pthread_mutex_lock(&gp_lock);
    ((GpShare *)share)->refs++;
    pthread_mutex_unlock(&gp_lock);
    return share;
}

static void gp_share_free(GpShare *s) { // celle qui possède le tableau est toujours la dernière
    pthread_mutex_lock(&gp_lock);
    bool is_last = --s->refs == 0;
    pthread_mutex_unlock(&gp_lock);
    if (!is_last) return;
    gp_release(s->items);
    free(s);
}

static int64_t gp_share_workers(GpShare *s) { return s->workers; }

// Les prochains éléments : beaucoup d'abord, puis de moins en moins pour que toutes finissent ensemble. Aucun s'il n'y en a plus.
static GpObject *gp_share_next(GpShare *s) {
    pthread_mutex_lock(&gp_lock);
    int64_t left = s->items->len - s->next, n = left / (s->workers * 4);
    if (n < 1) n = 1;
    if (n > 1024) n = 1024;
    if (n > left || gp_is_stopped()) n = 0;
    int64_t from = gp_share_place = s->next;
    s->next += n;
    pthread_mutex_unlock(&gp_lock);
    gp_type *type = s->items->head.type;
    char *data = n ? (char *)s->items->data + (size_t)from * type->item : NULL;
    gp_array part = {{1, 1, type}, n, n, data};
    if (!type->is_deep || n < 2) return gp_twin(&part);
    // Chaque élément est recopié à part : s'il s'agit deux fois du même objet, ce sont toujours deux copies.
    part.len = 0;
    gp_array *all = gp_twin(&part);
    free(all->data);
    if (!(all->data = malloc((size_t)n * type->item))) gp_panic(gp_site, "mémoire insuffisante");
    all->cap = n;
    part.len = part.cap = 1;
    for (; all->len < n; all->len++) {
        part.data = data + (size_t)all->len * type->item;
        gp_array *one = gp_twin(&part);
        memcpy((char *)all->data + (size_t)all->len * type->item, one->data, type->item);
        one->len = 0;
        gp_release(one);
    }
    return &all->head;
}
static int64_t gp_share_first(void) { return gp_share_place; }

// Avec seedRandom, les tirages ne dépendent que du rang de l'élément, et non de la tâche qui s'en occupe.
static void gp_share_seed(GpShare *s, int64_t i) { if (s->has_seed) gp_seed_random((int64_t)(s->seed + (uint64_t)i * 0x9E3779B97F4A7C15u)); }

// Une erreur est sortie pour cet élément : on ne donne plus les suivants.
static void gp_share_fail(GpShare *s, int64_t i) {
    pthread_mutex_lock(&gp_lock);
    s->next = s->items->len;
    if (s->failed < 0 || i < s->failed) {
        s->failed = i;
        s->failer = gp_task;
    }
    pthread_mutex_unlock(&gp_lock);
}
static bool gp_share_failed(GpShare *s, GpTask *t) { return s->failer == t; }

// Attend la fin de cette tâche sans rien en dire. Tant qu'elle travaille, elle lit le tableau : on ne part donc jamais avant elle.
// Si l'on arrête celle qui attend, l'autre s'arrête aussi.
static void gp_share_join(GpShare *s, GpTask *t) {
    pthread_mutex_lock(&gp_lock);
    while (!t->is_done) {
        if (gp_is_stopped()) {
            s->next = s->items->len;
            gp_cancel_locked(t);
        }
        gp_rest(&t->waiting, -1, "wait", gp_is_stopped());
    }
    t->is_seen = true;
    pthread_mutex_unlock(&gp_lock);
}
