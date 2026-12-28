// Les tâches. Ce fichier s'ajoute à un programme qui utilise l'un de ces noms. Ce qui suit est fait par runtime/engine/tasks.gp : gp_task_start y
// devient taskStart.
//
// Le compilateur donne à deux fonctions un sens qu'elles n'ont qu'ici : gp_give(x) passe un objet au moteur, qui en devient propriétaire, et gp_take<T>(objet) le reprend.
// gp_send(canal, message) y range une copie du message ; gp_receive<T?>(canal, secondes) en sort un, ou null ; gp_next(canal, t) le met dans t.

extern "engine" {
    private class GpObject;
    private class GpTask;
    private class GpChannel;
    private class GpShare;
    private method(GpTask) gp_task_start(job: GpObject, result: GpObject, hasStatics: bool);
    private method gp_task_free(t: GpTask);
    private method(bool) gp_task_is_done(t: GpTask);
    private method(bool) gp_try_wait(t: GpTask, seconds: double);
    private method(bool) gp_task_was_stopped(t: GpTask);
    private method(GpObject) gp_task_result(t: GpTask);
    private method gp_task_cancel(t: GpTask);
    private method gp_task_end(t: GpTask);
    private method(bool) gp_is_stopped();
    private method(bool) gp_try_stop();
    private method gp_try_sleep(seconds: double);
    private method(GpChannel) gp_channel_new(most: int, example: GpObject);
    private method gp_channel_free(c: GpChannel);
    private method gp_channel_close(c: GpChannel);
    private method gp_channel_drop(c: GpChannel);
    private method(bool) gp_channel_is_done(c: GpChannel);
    private method(GpShare) gp_share_new(items: GpObject);
    private method gp_share_free(s: GpShare);
    private method(int) gp_share_workers(s: GpShare);
    private method(GpTask) gp_share_start(job: GpObject, result: GpObject);
    private method(GpObject) gp_share_next(s: GpShare);
    private method(int) gp_share_first();
    private method gp_share_seed(s: GpShare, i: int);
    private method gp_share_fail(s: GpShare, i: int);
    private method(bool) gp_share_failed(s: GpShare, t: GpTask);
    private method gp_share_join(s: GpShare, t: GpTask);
}

private let FOREVER = -1.0;

// Ce que lance wait() quand on a arrêté la tâche avec cancel() : elle n'a rien renvoyé.
exception TaskCancelled { }

// Une tâche qui renvoie un T, lancée par start.
class Task<T> {
    private let task: GpTask;
    private let found: T[] = [];    // ce qu'elle a renvoyé, une fois connu

    constructor(task: GpTask) { this.task = task; }

    // Attend sa fin, et donne ce qu'elle a renvoyé. Si une erreur l'a arrêtée, cette erreur sort d'ici.
    method(T) wait() {
        if (found.length == 0) {
            gp_try_wait(task, FOREVER);
            take();
        }
        return found[0];
    }

    // Attend sa fin au plus ce nombre de secondes, et donne ce qu'elle a renvoyé ; null si elle n'est pas finie.
    method(T?) wait(seconds: double) {
        if (found.length == 0) {
            if (!gp_try_wait(task, max(seconds, 0))) { return null; }
            take();
        }
        return found[0];
    }

    private method take() {
        if (gp_task_was_stopped(task)) { throw TaskCancelled { }; }
        for (let x in gp_take<T[]>(gp_task_result(task))) { found.push(x); }
    }

    // Est-elle finie ? Répond tout de suite.
    method(bool) isDone() { return gp_task_is_done(task); }

    // Lui demande de s'arrêter. Elle le fait à sa prochaine attente, ou d'elle-même en regardant isCancelled().
    method cancel() { gp_task_cancel(task); }

    destructor() { gp_task_free(task); }
}

// Une tâche qui ne renvoie rien. Le programme l'écrit « Task ».
private class VoidTask {
    private let task: GpTask;

    constructor(task: GpTask) { this.task = task; }

    // Attend sa fin. Si une erreur l'a arrêtée, cette erreur sort d'ici.
    method wait() {
        gp_try_wait(task, FOREVER);
        if (gp_task_was_stopped(task)) { throw TaskCancelled { }; }
    }

    // Attend sa fin au plus ce nombre de secondes ; false si elle n'est pas finie.
    method(bool) wait(seconds: double) {
        if (!gp_try_wait(task, max(seconds, 0))) { return false; }
        if (gp_task_was_stopped(task)) { throw TaskCancelled { }; }
        return true;
    }

    // Est-elle finie ? Répond tout de suite.
    method(bool) isDone() { return gp_task_is_done(task); }

    // Lui demande de s'arrêter. Elle le fait à sa prochaine attente, ou d'elle-même en regardant isCancelled().
    method cancel() { gp_task_cancel(task); }

    destructor() { gp_task_free(task); }
}

// Lance cette fonction pendant que le programme continue. Elle travaille sur une copie de tout ce qu'elle utilise.
method(Task<T>) start<T>(work: () => T) {
    let found: T[] = [];
    let job = () => { found.push(work()); };
    return Task<T>(gp_task_start(gp_give(job), gp_give(found), true));
}

// De même, pour une fonction qui ne renvoie rien.
private method(VoidTask) startVoid(work: () => void) {
    let found: bool[] = [];
    return VoidTask(gp_task_start(gp_give(work), gp_give(found), true));
}

private class Worker {
    let task: GpTask;
    destructor() { gp_task_free(task); }
}

// Une tâche du langage lui-même. Elle n'utilise pas les champs « static » du programme, et n'en reçoit donc pas de copie.
private method(Worker) startInside(work: () => void) {
    let found: bool[] = [];
    return Worker { task: gp_task_start(gp_give(work), gp_give(found), false) };
}

// A-t-on demandé à cette tâche de s'arrêter, avec cancel() ?
method(bool) isCancelled() { return gp_is_stopped(); }

// sleep, dans un programme qui lance des tâches.
private method pause(seconds: double) { gp_try_sleep(seconds); }

// Avant une panne du réseau : c'est peut-être que l'on arrête cette tâche.
private method stopHere() { gp_try_stop(); }

// --- Canaux ---

// Une file de messages, par laquelle des tâches se parlent. Chaque message est une copie, et n'arrive qu'à une seule d'entre elles.
class Channel<T> {
    let channel: GpChannel;

    // Un canal qui garde autant de messages qu'il en arrive.
    constructor() { let messages: T[] = []; channel = gp_channel_new(0, gp_give(messages)); }

    // Un canal qui garde au plus ce nombre de messages : quand il est plein, send attend.
    constructor(size: int) { let messages: T[] = []; channel = gp_channel_new(max(size, 1), gp_give(messages)); }

    // Envoie une copie de ce message ; false si le canal est fermé.
    method(bool) send(message: T) {
        if (gp_send(channel, message)) { return true; }
        gp_try_stop();
        return false;
    }

    // Attend le prochain message ; null si le canal est fermé et vide.
    method(T?) receive() { return receiveIn(FOREVER); }

    // Attend le prochain message au plus ce nombre de secondes ; null s'il n'est rien arrivé.
    method(T?) receive(seconds: double) { return receiveIn(max(seconds, 0)); }

    private method(T?) receiveIn(seconds: double) {
        let message = gp_receive<T?>(channel, seconds);
        if (message == null) { gp_try_stop(); }
        return message;
    }

    // Remplace le contenu de ce tableau par le prochain message ; false s'il n'y en aura plus : for (let m in canal).
    private method(bool) next(found: T[]) {
        if (found.length > 0) { found.pop(); }
        if (gp_next(channel, found)) { return true; }
        gp_try_stop();
        return false;
    }

    // Plus rien ne sera envoyé. Les messages déjà envoyés arrivent encore.
    method close() { gp_channel_close(channel); }

    // N'y a-t-il plus rien à en attendre ? Il est vide, et fermé ou abandonné par toutes les autres tâches. Répond tout de suite.
    method(bool) isDone() { return gp_channel_is_done(channel); }

    destructor() { gp_channel_free(channel); }
}

// --- Tout un tableau à la fois ---

private class Share {
    let share: GpShare;
    destructor() { gp_share_free(share); }
}

// Ce qu'une tâche a calculé : pour chaque suite d'éléments reçue, le rang du premier, puis les résultats de toutes, à la suite.
private class Part<R> {
    let starts: int[] = [];
    let counts: int[] = [];
    let values: R[] = [];
    var used: int = 0;
}

// photos.parallelMap(p => reduis(p)) : comme map, avec tous les processeurs. S'il sort plusieurs erreurs, c'est celle de map qui
// sort d'ici : la première dans l'ordre du tableau.
private method(R[]) parallelMap<T, R>(items: T[], work: (T) => R) {
    let all: R[] = [];
    let share = Share { share: gp_share_new(gp_give(items)) };
    let workers: Worker[] = [];
    for (let i in 0..<gp_share_workers(share.share)) {
        let found: Part<R>[] = [];
        let job = () => { found.push(workOn(share, work)); };
        workers.push(Worker { task: gp_share_start(gp_give(job), gp_give(found)) });
    }
    for (let w in workers) { gp_share_join(share.share, w.task); }
    gp_try_stop();
    for (let w in workers) { if (gp_share_failed(share.share, w.task)) { gp_try_wait(w.task, FOREVER); } }
    let parts = workers.map(w => gp_take<Part<R>[]>(gp_task_result(w.task))[0]);
    let owners: int[int] = [];
    for (let i, p in parts) { for (let s in p.starts) { owners[s] = i; } }
    while (all.length < items.length) {
        let p = parts[owners.get(all.length, 0)];
        for (let i in 0..<p.counts[p.starts.indexOf(all.length)!]) {
            all.push(p.values[p.used]);
            p.used++;
        }
    }
    return all;
}

private method(Part<R>) workOn<T, R>(share: Share, work: (T) => R) {
    let part = Part<R> { };
    while (true) {
        let items = gp_take<T[]>(gp_share_next(share.share));
        if (items.length == 0) { return part; }
        let first = gp_share_first();
        part.starts.push(first);
        part.counts.push(items.length);
        for (let i, x in items) {
            gp_share_seed(share.share, first + i);
            var isDone = false;
            try {
                part.values.push(work(x));
                isDone = true;
            } finally {
                if (!isDone) { gp_share_fail(share.share, first + i); }
            }
        }
    }
}
