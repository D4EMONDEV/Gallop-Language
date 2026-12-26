// --- Tâches ----------------------------------------------------------------------------------------------
// Chaque tâche est faite par un fil de Linux, qui a sa propre mémoire. Ce qu'elle reçoit est recopié, et ce qu'elle renvoie change de main quand
// elle est finie : deux fils ne touchent donc jamais au même objet du programme. Ce qu'ils ont en commun, les tâches et les canaux, ne se
// lit et ne s'écrit que dans ce fichier, en tenant toujours le même verrou.
//
// runtime/tasks.gp, qui voit de vrais objets et non des adresses, annonce ces méthodes sous un autre nom : gp_task_start y est taskStart.

// --- Verrous ---
// 0 : libre ; 1 : pris ; 2 : pris, et quelqu'un attend peut-être.

private method lock(which: int) {
    let at = common() + which;
    if (exchange(at, 1) == 0) { return; }
    while (exchange(at, 2) != 0) { systemLong(202, at, 128, 2, 0, 0, 0); }      // futex : dort tant que ces 4 octets valent 2
}

private method unlock(which: int) {
    if (exchange(common() + which, 0) == 2) { system(202, common() + which, 129, 1); }       // en réveille un
}

// --- Ce que l'on sait d'une tâche ---

private let REFS = 0;                       // les Task du programme qui la désignent, plus une tant qu'elle n'est pas finie
private let IS_DONE = 8;
private let IS_CANCELLED = 16;
private let IS_SEEN = 24;                   // l'erreur qui l'a arrêtée est sortie de wait
private let JOB = 32;                       // la fonction qu'elle doit faire
private let RESULT = 40;                    // le tableau où elle range ce qu'elle renvoie
private let STATICS = 48;
private let ERROR = 56;
private let HAS_SEED = 64;
private let SEED = 72;
private let STARTED_AT = 80;                // la ligne qui l'a lancée
private let WAITING = 88;                   // la file de ceux qui attendent sa fin
private let RESTING = 104;                  // où elle attend, si on peut l'interrompre
private let NEXT_TASK = 112;                // derrière elle, parmi celles qui attendent leur tour
private let ALARM = 120;                    // un fichier où sonne son arrêt, plus 1 ; 0 s'il n'existe pas encore
private let TASK_SIZE = 128;

// Un fil qui attend. Une file contient l'adresse du premier, puis celle du dernier.
private let BELL = 0;                       // 1 une fois réveillé
private let IS_GOOD = 8;                    // et par ce qu'il attendait
private let HAS_LIMIT = 16;                 // il se réveillera de toute façon
private let WAITS_AT = 24;                  // la ligne où il attend, et ce qu'il attend : pour dire ce qui bloque le programme
private let WAITS_FOR = 32;
private let QUEUE = 40;
private let BEFORE = 48;                    // dans cette file
private let AFTER = 56;
private let OLDER = 64;                     // parmi tous ceux qui attendent
private let NEWER = 72;
private let WAITER_SIZE = 80;

private let RECEIVE = 0;
private let SEND = 1;
private let WAIT = 2;
private let SLEEP = 3;
private let FINISH = 4;

private method(string?) lineAt(where: int) { return if (where == 0) null else sharedText(where); }
private method(string?) siteText() { return lineAt(Engine.site); }

private method(int) processors() {
    let size = system(204, 0, 128, room() + SCRATCH - 32);      // un bit par processeur que ce programme peut utiliser
    var count = 0;
    for (let i in 0..<size / 8) { count += countOnes(peek(room() + SCRATCH - 32 + i * 8)); }
    return max(count, 1);
}

// --- Les fils ---
// Chacun a une pile, puis ce que le programme principal a dans l'exécutable : voir compiler/m_elf.gp. Au début :

private let OWN_ADDRESS = 0;
private let OWN_SIZE = 8;
private let OWN_LIFE = 16;                  // 0 quand Linux a fini de le faire disparaître
private let OWN_TASK = 24;                  // la première à faire
private let OWN_NEXT = 32;                  // parmi les places libres

private let STACK = 8_388_608;
private let GUARD = 65536;                  // personne n'y touche : une récursion infinie s'y arrête, au lieu d'abîmer le reste
private let KEPT_PLACES = 64;

private method(int) wholePages(size: int) { return size + 4095 & -4096; }

private method(bool) startThread(t: int) {
    let size = peek(ownPlace() + OWN_SIZE);
    let stack = if (Shared.libc != 0) 0 else STACK;
    var place = Shared.places;
    if (place != 0) {
        Shared.places = peek(place + OWN_NEXT);
        Shared.placeCount--;
        while (true) {                      // son fil a rendu sa place juste avant de disparaître
            let life = peek4(place + OWN_LIFE);
            if (life == 0) { break; }
            systemLong(202, place + OWN_LIFE, 0, life, 0, 0, 0);
        }
        fillBytes(place, 0, size);
    } else {
        let at = systemLong(9, 0, stack + wholePages(size), 3, 0x4022, -1, 0);
        if (at < 0 && at > -4096) { return false; }
        if (stack > 0) { system(10, at, GUARD, 0); }
        place = at + stack;
    }
    poke(place + OWN_ADDRESS, place);
    poke(place + OWN_SIZE, size);
    poke(place + OWN_TASK, t);
    var isStarted = false;
    if (stack == 0) { isStarted = startWithC(place); }
    else {
        poke4(place + OWN_LIFE, 1);
        isStarted = spawn(place, place + OWN_LIFE, codeOf("workInThread"), place, stack + wholePages(size)) > 0;
    }
    if (!isStarted) { system(11, place - stack, stack + wholePages(size), 0); }
    return isStarted;
}

// Un programme qui se sert de bibliothèques laisse celle du C lancer ses fils : elles ont aussi ce qu'il leur faut.
private method(bool) startWithC(place: int) {
    return callLibc(C_THREAD, room() + SCRATCH, common() + THREADS, codeOf("workInThread"), place) << 32 == 0;
}

// Par où commence un fil. Renvoie la mémoire à rendre à Linux, ou 0.
private method(int) workInThread(place: int) {
    system(158, 0x1001, place, 0);          // gs : à partir d'ici, il retrouve ce qui lui appartient
    doTasks(peek(place + OWN_TASK));
    leaveMemory();
    let whole = wholePages(peek(place + OWN_SIZE));
    lock(TASKS);
    let isKept = Shared.placeCount < KEPT_PLACES;
    if (isKept) {
        poke(place + OWN_NEXT, Shared.places);
        Shared.places = place;
        Shared.placeCount++;
    }
    unlock(TASKS);
    if (isKept) { return 0; }
    if (Shared.libc == 0) { return place - STACK; }
    system(11, place, whole, 0);
    return 0;
}

private method prepareThreads() {           // une seule fois, avec la première tâche
    if (Shared.mostAwake > 0) { return; }
    Shared.mostAwake = max(4 * processors(), 32);
    if (Shared.libc == 0) { return; }
    callLibc(C_THREAD_START, common() + THREADS, 0, 0, 0);
    callLibc(C_THREAD_STACK, common() + THREADS, STACK, 0, 0);
    callLibc(C_THREAD_ALONE, common() + THREADS, 1, 0, 0);
}

// --- Attendre ---

// Lance les tâches qui attendent leur tour, sans dépasser le nombre de fils qui travaillent. Celles qui dorment ou attendent ne comptent
// pas. Dix mille tâches qui lisent chacune un fichier n'en ouvrent donc que quelques-uns à la fois.
private method launchTasks() {
    while (Shared.nextTask != 0 && Shared.awake < Shared.mostAwake) {
        let t = Shared.nextTask;
        if (!startThread(t)) {              // la prochaine finie la prendra
            if (Shared.awake == 0) {
                panic("impossible de lancer cette tâche : trop de tâches ou de programmes en cours", lineAt(peek(t + STARTED_AT)));
            }
            return;
        }
        Shared.nextTask = peek(t + NEXT_TASK);
        Shared.awake++;
        Shared.alive++;
    }
}

private method(string) nameOfWait(what: int) {
    return match (what) { RECEIVE => "receive"; SEND => "send"; WAIT => "wait"; SLEEP => "sleep"; else => "end"; };
}

// Plus personne ne travaille : ceux qui attendent attendraient toujours.
private method checkStuck() {
    if (Shared.alive > 0 || Shared.newest == 0) { return; }
    var main = 0;
    for (let what in RECEIVE..WAIT) {
        if (main != 0) { break; }
        var w = Shared.newest;
        while (w != 0) {
            if (peek(w + WAITS_AT) != 0 && peek(w + WAITS_FOR) == what) { main = w; }
            w = peek(w + OLDER);
        }
    }
    let why = if (main == 0) "ses tâches attendent toujours" else match (peek(main + WAITS_FOR)) {
        RECEIVE => "ce message n'arrivera jamais, car plus personne ne peut l'envoyer ; quand il n'y a plus rien à envoyer, fermez le canal avec close()";
        SEND => "ce canal est plein, et plus personne ne peut y recevoir";
        else => "cette tâche attend la fin d'une autre, qui attend toujours";
    };
    var others = "";
    var count = 0;
    var w = Shared.newest;
    while (w != 0 && count < 5) {
        if (w != main && peek(w + WAITS_AT) != 0) {
            others += "${if (count > 0) ", " else "\n    attendent aussi : "}${sharedText(peek(w + WAITS_AT))} (${nameOfWait(peek(w + WAITS_FOR))})";
            count++;
        }
        w = peek(w + OLDER);
    }
    panic("le programme est bloqué : ${why}${others}", if (main == 0) null else lineAt(peek(main + WAITS_AT)));
}

// Un destructeur va au bout de son travail, même si l'on arrête sa tâche.
private method(bool) isStopped() { return Engine.task != 0 && Engine.destructors == 0 && peekFresh(Engine.task + IS_CANCELLED) != 0; }

private method leaveQueue(w: int) {
    let before = peek(w + BEFORE); let after = peek(w + AFTER); let queue = peek(w + QUEUE);
    if (before != 0) { poke(before + AFTER, after); } else { poke(queue, after); }
    if (after != 0) { poke(after + BEFORE, before); } else { poke(queue + 8, before); }
    let older = peek(w + OLDER); let newer = peek(w + NEWER);
    if (newer != 0) { poke(newer + OLDER, older); } else { Shared.newest = older; }
    if (older != 0) { poke(older + NEWER, newer); }
    Shared.awake++;
    if (peek(w + HAS_LIMIT) == 0) { Shared.alive++; }
}

// Réveille ce fil, qui repart dès que le verrou est rendu. Il compte aussitôt parmi ceux qui travaillent : le programme n'a ainsi jamais l'air
// bloqué à tort.
private method wake(w: int, isGood: bool) {
    leaveQueue(w);
    poke(w + IS_GOOD, if (isGood) 1 else 0);
    poke4(w + BELL, 1);
    system(202, w + BELL, 129, 1);
}
private method wakeAll(queue: int) { while (peek(queue) != 0) { wake(peek(queue), true); } }

// Attend dans cette file d'être réveillé, au plus `limit` secondes, ou sans limite si c'est négatif. Le verrou est tenu, sauf pendant l'attente.
// Faux si le délai est passé, ou si l'on arrête cette tâche. `isFirm` : rien ne l'interrompt.
private method(bool) rest(queue: int, limit: double, what: int, isFirm: bool) {
    let isAlone = isFirm || Engine.task == 0 || Engine.destructors > 0;
    if (!isAlone && isStopped()) { return false; }
    prepareThreads();
    let hasLimit = limit >= 0.0;
    let me = take(WAITER_SIZE);
    fillBytes(me, 0, WAITER_SIZE);
    poke(me + HAS_LIMIT, if (hasLimit) 1 else 0);
    poke(me + WAITS_AT, Engine.site);
    poke(me + WAITS_FOR, what);
    poke(me + QUEUE, queue);
    poke(me + BEFORE, peek(queue + 8));
    poke(me + OLDER, Shared.newest);
    if (peek(queue + 8) != 0) { poke(peek(queue + 8) + AFTER, me); } else { poke(queue, me); }
    poke(queue + 8, me);
    if (Shared.newest != 0) { poke(Shared.newest + NEWER, me); }
    Shared.newest = me;
    if (!isAlone) { poke(Engine.task + RESTING, me); }
    Shared.awake--;
    if (!hasLimit) { Shared.alive--; }
    launchTasks();
    checkStuck();
    let end = seconds() + min(limit, 1e9);
    var isLate = false;
    while (peek4(me + BELL) == 0 && !isLate) {
        unlock(TASKS);
        var time = 0;
        if (hasLimit) {
            let left = max(end - seconds(), 0.0);
            time = room() + SCRATCH;
            poke(time, int(left));
            poke(time + 8, min(ceil((left - double(int(left))) * 1e9), 999_999_999));
        }
        isLate = systemLong(202, me + BELL, 128, 0, time, 0, 0) == -110;
        lock(TASKS);
    }
    if (peek4(me + BELL) == 0) { leaveQueue(me); }
    if (!isAlone) { poke(Engine.task + RESTING, 0); }
    let isGood = peek(me + IS_GOOD) != 0;
    give(me, WAITER_SIZE);
    return isGood;
}

// --- Arrêter une tâche ---

// Si l'on a demandé à cette tâche de s'arrêter, elle quitte ici ce qu'elle faisait, comme avec une erreur que rien n'attrape.
private method(bool) tryStop() {
    if (!isStopped()) { return false; }
    if (Engine.thrown == 0) { Engine.thrown = stoppedError(); }
    return true;
}

private method cancelLocked(t: int) {
    if (peek(t + IS_DONE) != 0) { return; }
    poke4(t + IS_CANCELLED, 1);
    if (peek(t + RESTING) != 0) { wake(peek(t + RESTING), false); }
    if (peek(t + ALARM) != 0) {
        poke(room() + SCRATCH, 1);
        system(1, peek(t + ALARM) - 1, room() + SCRATCH, 8);
    }
}

private method taskCancel(t: int) {
    lock(TASKS);
    cancelLocked(t);
    unlock(TASKS);
}

// Autour d'une attente du système, comme celle du réseau : d'autres tâches peuvent travailler pendant ce temps. Renvoie le fichier à surveiller en
// même temps, ou -1 s'il n'y en a pas ; -2 si l'on arrête déjà cette tâche.
private method(int) pauseTask() {
    if (!hasTasks()) { return -1; }
    let t = if (Engine.destructors > 0) 0 else Engine.task;
    lock(TASKS);
    if (isStopped()) { unlock(TASKS); return -2; }
    if (t != 0 && peek(t + ALARM) == 0) {
        let file = system(290, 0, 0x80800, 0);
        if (file < 0) { panic("trop de fichiers ou de connexions ouverts", siteText()); }
        poke(t + ALARM, file + 1);
    }
    Shared.awake--;
    if (Shared.mostAwake > 0) { launchTasks(); }
    unlock(TASKS);
    return if (t == 0) -1 else peek(t + ALARM) - 1;
}
private method resumeTask() {
    if (!hasTasks()) { return; }
    lock(TASKS);
    Shared.awake++;
    unlock(TASKS);
}

private method trySleep(duration: double) {
    flushOutput();
    let wanted = if (duration > 0.0) duration else 0.0;
    let end = seconds() + wanted;
    var left = wanted;
    let nobody = take(16);
    fillBytes(nobody, 0, 16);
    lock(TASKS);
    while (left > 0.0 && !isStopped()) {
        rest(nobody, left, SLEEP, false);
        left = end - seconds();
    }
    unlock(TASKS);
    give(nobody, 16);
    tryStop();
}

// --- Lancer une tâche et attendre sa fin ---

private method(int) newBlock(size: int) {
    let at = take(size);
    fillBytes(at, 0, size);
    return at;
}

private method forgetTask(t: int) {         // plus personne ne la désigne, et elle est finie
    let error = peek(t + ERROR);
    if (error != 0 && error != stoppedError() && peek(t + IS_SEEN) == 0) {      // sinon, personne ne saurait qu'elle a échoué
        Engine.thrown = error;
        reportUncaught("une tâche");
        exitWith(101);
    }
    release(error);
    release(peek(t + RESULT));
    if (peek(t + ALARM) != 0) { system(3, peek(t + ALARM) - 1, 0, 0); }
    give(t, TASK_SIZE);
}

private method taskFree(t: int) {
    lock(TASKS);
    let left = peek(t) - 1;
    poke(t, left);
    unlock(TASKS);
    if (left == 0) { forgetTask(t); }
}

// Une copie de l'objet qui la désigne, pour une autre tâche.
private method(int) holdTask(t: int) {
    if (t == 0) { return 0; }
    lock(TASKS);
    poke(t, peek(t) + 1);
    unlock(TASKS);
    return t;
}
private method(int) holdChannel(c: int) { return holdTask(c); }
private method(int) holdShare(s: int) { return holdTask(s); }

// Ce que fait un fil : le travail de cette tâche, puis celui de la prochaine s'il y en a une.
private method doTasks(first: int) {
    var t = first;
    while (t != 0) {
        Engine.task = t;
        Engine.site = peek(t + STARTED_AT);
        Engine.isRandomReady = false;
        if (peek(t + HAS_SEED) != 0) { startRandom(peek(t + SEED)); }
        let hasStatics = peek(t + STATICS) != 0;
        if (hasStatics) { placeStatics(peek(t + STATICS)); }
        let job = peek(t + JOB);
        if (isStopped()) { Engine.thrown = stoppedError(); } else { callWith(peek(job + 16), job); }
        poke(t + ERROR, Engine.thrown);
        Engine.thrown = 0;
        release(job);                       // ce qu'elle garde disparaît avant qu'on la dise finie
        if (hasStatics) { endStatics(); }
        lock(TASKS);
        poke(t + IS_DONE, 1);
        wakeAll(t + WAITING);
        let left = peek(t) - 1;
        poke(t, left);
        unlock(TASKS);
        if (left == 0) { forgetTask(t); }
        Engine.task = 0;
        if (isCounting()) { endCaches(); }  // --leak-check : le programme peut compter ses objets dès que la dernière tâche est finie

        lock(TASKS);
        Shared.unfinished--;
        if (Shared.unfinished == 0) { wakeAll(common() + ENDING); }
        t = if (Shared.awake <= Shared.mostAwake) Shared.nextTask else 0;
        if (t != 0) { Shared.nextTask = peek(t + NEXT_TASK); }
        else {
            Shared.awake--;
            Shared.alive--;
            checkStuck();
        }
        unlock(TASKS);
    }
}

// Lance cette fonction, qui range ce qu'elle renvoie dans le tableau `result`. La tâche reçoit une copie des deux.
private method(int) taskStart(job: int, result: int, hasStatics: bool) {
    let t = newBlock(TASK_SIZE);
    poke(t + JOB, copyObject(job));
    poke(t + RESULT, copyObject(result));
    if (hasStatics) { poke(t + STATICS, copyStatics()); }
    finishCopies();
    release(job);
    release(result);
    poke(t, 2);
    poke(t + STARTED_AT, Engine.site);
    if (Engine.isRandomReady) {
        poke(t + HAS_SEED, 1);
        poke(t + SEED, nextRandom());
    }
    lock(TASKS);
    prepareThreads();
    if (Shared.nextTask != 0) { poke(Shared.lastTask + NEXT_TASK, t); } else { Shared.nextTask = t; }
    Shared.lastTask = t;
    Shared.unfinished++;
    launchTasks();
    unlock(TASKS);
    return t;
}

private method(bool) taskIsDone(t: int) {
    lock(TASKS);
    let isDone = peek(t + IS_DONE) != 0;
    unlock(TASKS);
    return isDone;
}

// Attend sa fin, au plus `limit` secondes, ou sans limite si c'est négatif. Si une erreur l'a arrêtée, elle sort d'ici à son tour.
private method(bool) tryWait(t: int, limit: double) {
    let wanted = if (limit != limit) 0.0 else limit;
    if (!taskIsDone(t)) { flushOutput(); }  // ce qui est déjà affiché doit se voir pendant l'attente
    let end = seconds() + wanted;
    var left = wanted;
    lock(TASKS);
    if (t == Engine.task && peek(t + IS_DONE) == 0) { panic("une tâche ne peut pas attendre sa propre fin", siteText()); }
    while (peek(t + IS_DONE) == 0 && !isStopped() && (wanted < 0.0 || left > 0.0)) {
        rest(t + WAITING, left, WAIT, false);
        if (wanted >= 0.0) { left = end - seconds(); }
    }
    let isDone = peek(t + IS_DONE) != 0;
    let error = peek(t + ERROR);
    if (isDone && error != 0) { poke(t + IS_SEEN, 1); }
    unlock(TASKS);
    if (!isDone) { tryStop(); }
    else if (error != 0 && error != stoppedError()) { Engine.thrown = twin(error); }
    return isDone;
}

// L'arrête, et attend sa fin quoi qu'il arrive. Pour les tâches du langage lui-même, qui ne tardent jamais.
private method taskEnd(t: int) {
    lock(TASKS);
    cancelLocked(t);
    while (peek(t + IS_DONE) == 0) { rest(t + WAITING, -1.0, WAIT, true); }
    poke(t + IS_SEEN, 1);
    unlock(TASKS);
}

// Une fois finie : l'a-t-on arrêtée en route ?
private method(bool) taskWasStopped(t: int) { return peek(t + ERROR) == stoppedError(); }

// Le tableau qu'elle a rempli. S'il ne reste qu'une Task pour la désigner, il change de main ; sinon, chacune a sa copie.
private method(int) taskResult(t: int) {
    lock(TASKS);
    let isAlone = peek(t) == 1;
    unlock(TASKS);
    let result = peek(t + RESULT);
    if (!isAlone) { return twin(result); }
    poke(t + RESULT, 0);
    return result;
}

// Le programme principal est terminé : il attend ses tâches.
private method finishTasks() {
    flushOutput();
    Engine.site = 0;
    lock(TASKS);
    while (Shared.unfinished > 0) { rest(common() + ENDING, -1.0, FINISH, true); }
    unlock(TASKS);
}

// --- Canaux ---

// Comme une tâche, un canal et un partage commencent par le nombre de ceux qui les désignent.
private let IS_CLOSED = 8;
private let MOST = 16;                      // messages en attente au plus ; 0 : sans limite
private let MESSAGES = 24;                  // en rond : le premier à sortir est à la place FIRST
private let FIRST = 32;
private let COUNT = 40;
private let ROOM = 48;
private let RECEIVERS = 56;
private let SENDERS = 72;
private let CHANNEL_SIZE = 88;

private method(int) channelNew(most: int) {
    let c = newBlock(CHANNEL_SIZE);
    poke(c, 1);
    poke(c + MOST, most);
    return c;
}

// La place du message de rang i.
private method(int) placeOfMessage(c: int, i: int) { return peek(c + MESSAGES) + (peek(c + FIRST) + i & peek(c + ROOM) - 1) * 8; }

private method(int) takeMessage(c: int) {
    if (peek(c + COUNT) == 0) { return 0; }
    let message = peek(placeOfMessage(c, 0));
    poke(c + FIRST, peek(c + FIRST) + 1 & peek(c + ROOM) - 1);
    poke(c + COUNT, peek(c + COUNT) - 1);
    return message;
}

private method channelFree(c: int) {
    lock(TASKS);
    let left = peek(c) - 1;
    poke(c, left);
    unlock(TASKS);
    if (left > 0) { return; }
    while (peek(c + COUNT) > 0) { release(takeMessage(c)); }
    if (peek(c + ROOM) > 0) { give(peek(c + MESSAGES), peek(c + ROOM) * 8); }
    give(c, CHANNEL_SIZE);
}

// Envoie une copie de ce message, un tableau d'un élément. Faux si le canal est fermé.
private method(bool) trySend(c: int, message: int) {
    let copy = twin(message);
    release(message);
    lock(TASKS);
    let isFull = () => peek(c + IS_CLOSED) == 0 && peek(c + MOST) > 0 && peek(c + COUNT) >= peek(c + MOST);
    while (isFull() && !isStopped()) { rest(c + SENDERS, -1.0, SEND, false); }
    let isLeft = isFull();                  // on arrête cette tâche
    let isGood = peek(c + IS_CLOSED) == 0 && !isLeft;
    if (isGood) {
        if (peek(c + COUNT) == peek(c + ROOM)) { widenChannel(c); }
        poke(placeOfMessage(c, peek(c + COUNT)), copy);
        poke(c + COUNT, peek(c + COUNT) + 1);
        if (peek(c + RECEIVERS) != 0) { wake(peek(c + RECEIVERS), true); }
    }
    unlock(TASKS);
    if (!isGood) { release(copy); }
    if (isLeft) { tryStop(); }
    return isGood;
}

private method widenChannel(c: int) {
    let count = peek(c + COUNT);
    let wanted = max(2 * count, 16);
    let messages = take(wanted * 8);
    for (let i in 0..<count) { poke(messages + i * 8, peek(placeOfMessage(c, i))); }
    if (count > 0) { give(peek(c + MESSAGES), count * 8); }
    poke(c + MESSAGES, messages);
    poke(c + FIRST, 0);
    poke(c + ROOM, wanted);
}

// Le prochain message, ou 0 si le canal est fermé et vide, ou si le délai est passé.
private method(int) tryReceive(c: int, limit: double) {
    if (tryStop()) { return 0; }
    let wanted = if (limit != limit) 0.0 else limit;
    let isEmpty = () => peek(c + COUNT) == 0 && peek(c + IS_CLOSED) == 0;
    lock(TASKS);
    if (isEmpty() && wanted != 0.0) {       // ce qui est déjà affiché doit se voir pendant l'attente
        unlock(TASKS);
        flushOutput();
        lock(TASKS);
    }
    let end = if (wanted > 0.0) seconds() + wanted else 0.0;
    var left = wanted;
    while (isEmpty() && !isStopped() && (wanted < 0.0 || left > 0.0)) {
        rest(c + RECEIVERS, left, RECEIVE, false);
        if (wanted >= 0.0) { left = end - seconds(); }
    }
    let message = takeMessage(c);
    if (message != 0 && peek(c + SENDERS) != 0) { wake(peek(c + SENDERS), true); }
    unlock(TASKS);
    if (message == 0) { tryStop(); }
    return message;
}

private method channelClose(c: int) {
    lock(TASKS);
    poke(c + IS_CLOSED, 1);
    wakeAll(c + RECEIVERS);
    wakeAll(c + SENDERS);
    unlock(TASKS);
}

// De même, et les messages déjà envoyés sont perdus.
private method channelDrop(c: int) {
    channelClose(c);
    while (true) {
        lock(TASKS);
        let message = takeMessage(c);
        unlock(TASKS);
        if (message == 0) { return; }
        release(message);
    }
}

// --- Partager un tableau entre plusieurs tâches ---
// Pour parallelMap : chaque tâche prend les prochains éléments quand elle a fini les siens. Elle les recopie elle-même, pendant que celle qui
// possède le tableau attend.

private let ITEMS = 8;
private let NEXT_ITEM = 16;
private let FAILED_ITEM = 24;               // le premier pour lequel une erreur est sortie, ou -1
private let FAILED_TASK = 32;               // la tâche qui s'en occupait
private let WORKERS = 40;
private let SHARE_HAS_SEED = 48;
private let SHARE_SEED = 56;
private let SHARE_SIZE = 64;

private method(int) shareNew(items: int) {
    let s = newBlock(SHARE_SIZE);
    poke(s, 1);
    poke(s + ITEMS, items);
    poke(s + FAILED_ITEM, -1);
    poke(s + WORKERS, min(peek(items + 16), processors()));
    if (Engine.isRandomReady) {
        poke(s + SHARE_HAS_SEED, 1);
        poke(s + SHARE_SEED, nextRandom());
    }
    return s;
}

private method shareFree(s: int) {          // celle qui possède le tableau est toujours la dernière
    lock(TASKS);
    let left = peek(s) - 1;
    poke(s, left);
    unlock(TASKS);
    if (left > 0) { return; }
    release(peek(s + ITEMS));
    give(s, SHARE_SIZE);
}

private method(int) shareWorkers(s: int) { return peek(s + WORKERS); }

// Les prochains éléments : beaucoup d'abord, puis de moins en moins pour que toutes finissent ensemble. Aucun s'il n'y en a plus.
private method(int) shareNext(s: int) {
    let items = peek(s + ITEMS);
    lock(TASKS);
    let first = peek(s + NEXT_ITEM);
    let left = peek(items + 16) - first;
    let count = if (left == 0 || isStopped()) 0 else min(max(left / (peek(s + WORKERS) * 4), 1), 1024);
    poke(s + NEXT_ITEM, first + count);
    unlock(TASKS);
    Engine.firstItem = first;
    let type = peek(items + 8);
    let size = peek(type + 104);
    let from = peek(items + 32) + first * size;
    if (peek(type + 112) == 0 || count < 2) { return twinOfPart(type, from, count); }
    // Chaque élément est recopié à part : s'il s'agit deux fois du même objet, ce sont toujours deux copies.
    let all = newList(type, count, size);
    for (let i in 0..<count) {
        let one = twinOfPart(type, from + i * size, 1);
        copyWords(peek(all + 32) + i * size, peek(one + 32), size);
        poke(one + 16, 0);
        release(one);
    }
    return all;
}

// Une copie de ces éléments, comme s'ils formaient un tableau.
private method(int) twinOfPart(type: int, from: int, count: int) {
    let part = newBlock(40);
    poke(part, 1 | ONE_WEAK << 32);
    poke(part + 8, type);
    poke(part + 16, count);
    poke(part + 24, count);
    poke(part + 32, from);
    let copy = twin(part);
    give(part, 40);
    return copy;
}
private method(int) shareFirst() { return Engine.firstItem; }

// Avec seedRandom, les tirages ne dépendent que du rang de l'élément, et non de la tâche qui s'en occupe.
private method shareSeed(s: int, i: int) { if (peek(s + SHARE_HAS_SEED) != 0) { startRandom(peek(s + SHARE_SEED) + i * SCATTER); } }

// Une erreur est sortie pour cet élément : on ne donne plus les suivants.
private method shareFail(s: int, i: int) {
    lock(TASKS);
    poke(s + NEXT_ITEM, peek(peek(s + ITEMS) + 16));
    if (peek(s + FAILED_ITEM) < 0 || i < peek(s + FAILED_ITEM)) {
        poke(s + FAILED_ITEM, i);
        poke(s + FAILED_TASK, Engine.task);
    }
    unlock(TASKS);
}
private method(bool) shareFailed(s: int, t: int) { return peek(s + FAILED_TASK) == t; }

// Attend la fin de cette tâche sans rien en dire. Tant qu'elle travaille, elle lit le tableau : on ne part donc jamais avant elle. Si l'on arrête
// celle qui attend, l'autre s'arrête aussi.
private method shareJoin(s: int, t: int) {
    lock(TASKS);
    while (peek(t + IS_DONE) == 0) {
        if (isStopped()) {
            poke(s + NEXT_ITEM, peek(peek(s + ITEMS) + 16));
            cancelLocked(t);
        }
        rest(t + WAITING, -1.0, WAIT, isStopped());
    }
    poke(t + IS_SEEN, 1);
    unlock(TASKS);
}
