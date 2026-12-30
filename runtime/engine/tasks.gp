// --- Tâches ----------------------------------------------------------------------------------------------
// Chaque tâche est faite par un fil du système, qui a sa propre mémoire. Ce qu'elle reçoit est recopié, et ce qu'elle renvoie change de main quand
// elle est finie : deux fils ne touchent donc jamais au même objet du programme. Ce qu'ils ont en commun, les tâches et les canaux, ne se
// lit et ne s'écrit que dans ce fichier, en tenant toujours le même verrou.
//
// runtime/tasks.gp, qui voit de vrais objets et non des adresses, annonce ces méthodes sous un autre nom : gp_task_start y est taskStart.

// --- Verrous ---
// 0 : libre ; 1 : pris ; 2 : pris, et quelqu'un attend peut-être.

private method lock(which: int) { lockAt(common() + which); }
private method unlock(which: int) { unlockAt(common() + which); }

private method lockAt(at: int) {
    var old = exchange(at, 1);
    if (old == 0) { return; }
    // Il est presque toujours rendu aussitôt : inutile de s'endormir tout de suite. Mais écrire 1 à la place de 2 fait oublier ceux qui dorment :
    // il faut alors le prendre en écrivant 2, pour que le rendre en réveille un.
    var mark = old;
    for (let i in 0..<Shared.watch) {
        if (peekFresh(at) != 0) { linger(); continue; }
        old = exchange(at, mark);
        if (old == 0) { return; }
        mark = max(mark, old);
    }
    while (exchange(at, 2) != 0) { waitWhile(at, 2); }
}

private method unlockAt(at: int) { if (exchange(at, 0) == 2) { wakeOne(at); } }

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

// --- Les fils ---
// Chacun a sa propre place pour ce que le programme principal a dans l'exécutable : voir compiler/m_elf.gp. Au début :

private let OWN_ADDRESS = 0;
private let OWN_SIZE = 8;
private let OWN_LIFE = 16;                  // 0 quand Linux a fini de le faire disparaître ; sous Windows, ce qui permet de l'attendre
private let OWN_TASK = 24;                  // la première à faire
private let OWN_NEXT = 32;                  // parmi les places libres

private let KEPT_PLACES = 64;
private let WATCH = 200;                    // à peu près deux millionièmes de seconde avec linger ; inutile avec un seul processeur
private let LINGER = 32;

private method(int) wholePages(size: int) { return size + 4095 & -4096; }

// --- Attendre ---

// Lance les tâches qui attendent leur tour, sans dépasser le nombre de fils qui travaillent. Celles qui dorment ou attendent ne comptent
// pas. Dix mille tâches qui lisent chacune un fichier n'en ouvrent donc que quelques-uns à la fois.
private method launchTasks() {
    while (Shared.nextTask != 0 && Shared.awake < Shared.mostAwake) {
        let t = Shared.nextTask;
        if (!startThread(t)) {              // la prochaine finie la prendra
            if (Shared.awake == 0) {
                panic("Je n'arrive pas à lancer cette tâche.\nPourquoi : trop de tâches ou de programmes tournent déjà.", lineAt(peek(t + STARTED_AT)));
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
    let wait = if (main == 0) -1 else peek(main + WAITS_FOR);
    let phrase = match (wait) {
        RECEIVE => "ce message n'arrivera jamais";
        SEND => "ce canal est plein";
        WAIT => "cette tâche attend la fin d'une autre, qui attend aussi";
        else => "ses tâches s'attendent les unes les autres";
    };
    let why = match (wait) {
        RECEIVE => "\nPourquoi : plus personne ne peut l'envoyer.\nSolution : quand il n'y a plus rien à envoyer, ferme le canal avec « close() ».";
        SEND => "\nPourquoi : plus personne ne peut y recevoir.";
        else => "";
    };
    var others = "";
    var count = 0;
    var w = Shared.newest;
    while (w != 0 && count < 5) {
        if (w != main && peek(w + WAITS_AT) != 0) {
            others += "${if (count > 0) ", " else "\nAttendent aussi : "}${placeOnly(sharedText(peek(w + WAITS_AT)))} (${nameOfWait(peek(w + WAITS_FOR))})";
            count++;
        }
        w = peek(w + OLDER);
    }
    panic("Le programme est bloqué : ${phrase}.${others}${why}", if (main == 0) null else lineAt(peek(main + WAITS_AT)));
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
    wakeOne(w + BELL);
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
        if (hasLimit) { isLate = waitAtMost(me + BELL, 0, max(end - seconds(), 0.0)); } else { waitWhile(me + BELL, 0); }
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
    if (peek(t + ALARM) != 0) { ringAlarm(peek(t + ALARM) - 1); }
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
        let file = openAlarm();
        if (file < 0) { panic("Trop de fichiers ou de connexions sont ouverts.\nSolution : ferme ceux dont tu ne te sers plus.", siteText()); }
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
    if (peek(t + ALARM) != 0) { dropAlarm(peek(t + ALARM) - 1); }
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
        dropMarks();                        // un autre fil peut recevoir ses textes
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
    let t = taskNew(job, result, hasStatics);
    if (Engine.isRandomReady) {
        poke(t + HAS_SEED, 1);
        poke(t + SEED, nextRandom());
    }
    return queueTask(t);
}

private method(int) taskNew(job: int, result: int, hasStatics: bool) {
    let t = newBlock(TASK_SIZE);
    poke(t + JOB, copyObject(job));
    poke(t + RESULT, copyObject(result));
    if (hasStatics) { poke(t + STATICS, copyStatics()); }
    finishCopies();
    release(job);
    release(result);
    poke(t, 2);
    poke(t + STARTED_AT, Engine.site);
    return t;
}

private method(int) queueTask(t: int) {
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
    if (t == Engine.task && peek(t + IS_DONE) == 0) { panic("Une tâche ne peut pas attendre sa propre fin.", siteText()); }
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
// Un canal a deux verrous à lui, pour que celui qui envoie et celui qui reçoit ne s'attendent pas l'un l'autre. Celui des tâches ne sert que si
// quelqu'un dort. Qui en prend plusieurs prend d'abord celui des tâches, puis SEND_GATE, puis RECEIVE_GATE.
// Chacun lit donc le compte de l'autre sans tenir son verrou : inOrder() fait que l'on ne voie jamais ce compte avant les messages qu'il annonce.
private let MOST = 8;                       // messages en attente au plus ; 0 : sans limite
private let LIST_TYPE = 16;                 // le type d'un tableau de tels messages
private let MESSAGES = 24;                  // en rond, rangés comme dans un tableau ; change en tenant les deux verrous, comme les deux suivants
private let ROOM = 32;
private let IS_CLOSED = 40;
private let HAS_RECEIVERS = 48;             // quelqu'un dort dans cette file ; change en tenant le verrou des tâches, comme les files
private let HAS_SENDERS = 56;
private let RECEIVERS = 64;
private let SENDERS = 80;
// Loin l'un de l'autre et du reste : deux processeurs se gênent dès qu'ils écrivent à moins de 64 octets.
private let SEND_GATE = 160;
private let SENT = 168;                     // le nombre de messages envoyés depuis le début : le prochain ira à la place SENT, en rond
private let KNOWN_TAKEN = 176;              // TAKEN, la dernière fois que celui qui envoie l'a regardé
private let RECEIVE_GATE = 248;
private let TAKEN = 256;                    // le nombre de messages reçus
private let KNOWN_SENT = 264;
private let CHANNEL_SIZE = 336;

private method(int) channelNew(most: int, example: int) {
    let c = newBlock(CHANNEL_SIZE);
    poke(c, 1);
    poke(c + MOST, most);
    poke(c + LIST_TYPE, peek(example + 8));
    release(example);
    return c;
}

private method(int) sizeOfMessage(c: int) { return peek(peek(c + LIST_TYPE) + 104); }
private method(int) placeOfMessage(c: int, n: int, size: int) { return peek(c + MESSAGES) + (n & peek(c + ROOM) - 1) * size; }

// Un tableau où ranger un message dont personne ne veut plus : le relâcher relâche aussi le message.
private method(int) basket(c: int) { return newList(peek(c + LIST_TYPE), 1, sizeOfMessage(c)); }

private method channelFree(c: int) {
    lock(TASKS);
    let left = peek(c) - 1;
    poke(c, left);
    unlock(TASKS);
    if (left > 0) { return; }
    let size = sizeOfMessage(c);
    if (peek(peek(c + LIST_TYPE) + 112) != 0) {
        for (let n in peek(c + TAKEN)..<peek(c + SENT)) {
            let lost = basket(c);
            copyWords(peek(lost + 32), placeOfMessage(c, n, size), size);
            release(lost);
        }
    }
    if (peek(c + ROOM) > 0) { give(peek(c + MESSAGES), peek(c + ROOM) * size); }
    give(c, CHANNEL_SIZE);
}

// En tenant SEND_GATE. L'autre côté n'est regardé que si ce que l'on en sait ne suffit pas.
private method(bool) isFull(c: int, most: int) {
    if (peek(c + SENT) - peek(c + KNOWN_TAKEN) < most) { return false; }
    poke(c + KNOWN_TAKEN, peek(c + TAKEN));
    inOrder();
    return peek(c + SENT) - peek(c + KNOWN_TAKEN) >= most;
}
private method(bool) mustWait(c: int) { return peek(c + MOST) > 0 && isFull(c, peek(c + MOST)) && peek(c + IS_CLOSED) == 0; }

// En tenant RECEIVE_GATE.
private method(bool) hasMessage(c: int) {
    if (peek(c + KNOWN_SENT) != peek(c + TAKEN)) { return true; }
    poke(c + KNOWN_SENT, peek(c + SENT));
    inOrder();
    return peek(c + KNOWN_SENT) != peek(c + TAKEN);
}

// Envoie une copie du message rangé à cette adresse, où l'on peut écrire. Faux si le canal est fermé, ou si l'on arrête cette tâche.
private method(bool) sendMessage(c: int, at: int) {
    let type = peek(c + LIST_TYPE);
    let size = peek(type + 104);
    let kind = peek(type + 112);
    if (kind == ONE_OBJECT) { poke(at, twin(peek(at))); }
    else if (kind != 0) {
        let copy = twinOfPart(type, at, 1);
        copyWords(at, peek(copy + 32), size);
        poke(copy + 16, 0);                 // son contenu est maintenant ici
        release(copy);
    }
    lockAt(c + SEND_GATE);
    if (mustWait(c)) { waitForRoom(c); }
    let isGood = peek(c + IS_CLOSED) == 0 && !mustWait(c);
    if (isGood) {
        if (isFull(c, peek(c + ROOM))) { widenChannel(c, size); }
        copyWords(placeOfMessage(c, peek(c + SENT), size), at, size);
        inOrder();
        poke(c + SENT, peek(c + SENT) + 1);
    }
    unlockAt(c + SEND_GATE);
    // Regarder après avoir rendu le verrou, et non avant : qui s'endort le dit d'abord, puis regarde une dernière fois s'il y a un message.
    if (isGood && peek(c + HAS_RECEIVERS) != 0) { wakeFirst(c + RECEIVERS, c + HAS_RECEIVERS); }
    if (!isGood && kind != 0) {
        let lost = basket(c);
        copyWords(peek(lost + 32), at, size);
        release(lost);
    }
    return isGood;
}

private method widenChannel(c: int, size: int) {
    lockAt(c + RECEIVE_GATE);
    let room = peek(c + ROOM);
    let first = peek(c + TAKEN);
    let count = peek(c + SENT) - first;
    let wanted = max(2 * room, 16);
    let messages = take(timesSize(wanted, size));
    for (let i in 0..<count) { copyWords(messages + i * size, placeOfMessage(c, first + i, size), size); }
    if (room > 0) { give(peek(c + MESSAGES), room * size); }
    poke(c + MESSAGES, messages);
    poke(c + ROOM, wanted);
    poke(c + TAKEN, 0);                     // on compte à nouveau depuis le début
    poke(c + KNOWN_TAKEN, 0);
    poke(c + SENT, count);
    poke(c + KNOWN_SENT, count);
    unlockAt(c + RECEIVE_GATE);
}

// Range à cette adresse le prochain message. Faux si le canal est fermé et vide, si le délai est passé ou si l'on arrête cette tâche.
private method(bool) receiveMessage(c: int, to: int, limit: double) {
    if (isStopped()) { return false; }
    lockAt(c + RECEIVE_GATE);
    if (!hasMessage(c) && peek(c + IS_CLOSED) == 0 && limit != 0.0) { waitForMessage(c, if (limit != limit) 0.0 else limit); }
    let isGood = takeMessage(c, to);
    unlockAt(c + RECEIVE_GATE);
    if (isGood && peek(c + HAS_SENDERS) != 0) { wakeFirst(c + SENDERS, c + HAS_SENDERS); }
    return isGood;
}
private method(bool) takeMessage(c: int, to: int) {
    if (!hasMessage(c)) { return false; }
    let size = sizeOfMessage(c);
    copyWords(to, placeOfMessage(c, peek(c + TAKEN), size), size);
    inOrder();
    poke(c + TAKEN, peek(c + TAKEN) + 1);
    return true;
}

// De même pour un T?, rangé sur `room` octets qui valent 0 : s'il reste de la place après un T, elle dit qu'il y en a un.
private method receiveValue(c: int, to: int, room: int, limit: double) {
    let size = sizeOfMessage(c);
    if (receiveMessage(c, to, limit) && size < room) { poke1(to + size, 1); }
}

// Le prochain message devient le seul élément de ce tableau vide.
private method(bool) receiveNext(c: int, list: int) {
    if (peek(list + 24) == 0) { widenList(list, 1, sizeOfMessage(c)); }
    if (!receiveMessage(c, peek(list + 32), -1.0)) { return false; }
    poke(list + 16, 1);
    return true;
}

// Attend qu'il y ait de la place. Commence et finit en tenant SEND_GATE.
private method waitForRoom(c: int) {
    unlockAt(c + SEND_GATE);
    lock(TASKS);
    lockAt(c + SEND_GATE);
    while (true) {
        poke(c + HAS_SENDERS, 1);
        addTogether(c + HAS_SENDERS, 0);    // les autres processeurs le voient, avant que l'on regarde
        if (!mustWait(c) || isStopped()) { break; }
        unlockAt(c + SEND_GATE);
        rest(c + SENDERS, -1.0, SEND, false);
        lockAt(c + SEND_GATE);
    }
    unlock(TASKS);
}

// Attend un message. Commence et finit en tenant RECEIVE_GATE.
private method waitForMessage(c: int, limit: double) {
    unlockAt(c + RECEIVE_GATE);
    flushOutput();                          // ce qui est déjà affiché doit se voir pendant l'attente
    let end = if (limit > 0.0) seconds() + limit else 0.0;
    var left = limit;
    // Il arrive souvent aussitôt : s'endormir puis se réveiller prendrait plus de temps.
    var turns = if (Shared.awake > 1) Shared.watch else 0;
    while (turns > 0 && peekFresh(c + SENT) == peekFresh(c + TAKEN) && peekFresh(c + IS_CLOSED) == 0) {
        linger();
        turns--;
    }
    lock(TASKS);
    lockAt(c + RECEIVE_GATE);
    while (true) {
        poke(c + HAS_RECEIVERS, 1);
        addTogether(c + HAS_RECEIVERS, 0);
        if (hasMessage(c) || peek(c + IS_CLOSED) != 0 || isStopped() || limit >= 0.0 && left <= 0.0) { break; }
        unlockAt(c + RECEIVE_GATE);
        rest(c + RECEIVERS, left, RECEIVE, false);
        if (limit >= 0.0) { left = end - seconds(); }
        lockAt(c + RECEIVE_GATE);
    }
    unlock(TASKS);
}

// Regarder sans cesse ce qu'un autre processeur écrit le ralentit : un instant sans rien demander à personne.
private method linger() { for (let i in 0..<LINGER) { if (peekFresh(room()) == i - LINGER) { return; } } }

// Il y a un message de plus, ou une place de plus : un seul de ceux qui dorment peut s'en servir.
private method wakeFirst(queue: int, sign: int) {
    lock(TASKS);
    if (peek(queue) != 0) { wake(peek(queue), true); }
    if (peek(queue) == 0) { poke(sign, 0); }
    unlock(TASKS);
}

private method channelClose(c: int) {
    lock(TASKS);
    lockAt(c + SEND_GATE);
    lockAt(c + RECEIVE_GATE);
    poke(c + IS_CLOSED, 1);
    unlockAt(c + RECEIVE_GATE);
    unlockAt(c + SEND_GATE);
    wakeAll(c + RECEIVERS);
    wakeAll(c + SENDERS);
    unlock(TASKS);
}

// Plus rien à recevoir, et plus personne pour envoyer ? Une tâche finie, ou arrêtée en route, a déjà rendu le canal.
private method(bool) channelIsDone(c: int) {
    if (peekFresh(c + IS_CLOSED) == 0) {
        lock(TASKS);
        let isShared = peek(c) > 1;
        unlock(TASKS);
        if (isShared) { return false; }
    }
    lockAt(c + RECEIVE_GATE);
    let isEmpty = !hasMessage(c);
    unlockAt(c + RECEIVE_GATE);
    return isEmpty;
}

// Ferme le canal, et les messages déjà envoyés sont perdus.
private method channelDrop(c: int) {
    channelClose(c);
    while (true) {
        let lost = basket(c);
        lockAt(c + RECEIVE_GATE);
        let isGood = takeMessage(c, peek(lost + 32));
        unlockAt(c + RECEIVE_GATE);
        if (!isGood) { poke(lost + 16, 0); }
        release(lost);
        if (!isGood) { return; }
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
// Une de ces tâches. Elle ne tire pas de nombre au hasard pour partir, car il y en a plus ou moins selon l'ordinateur : voir shareSeed.
private method(int) shareStart(job: int, result: int) { return queueTask(taskNew(job, result, true)); }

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
    let part = newBlock(48);
    poke(part, 1 | (ONE_WEAK + kindOf(48)) << 32);
    poke(part + 8, type);
    poke(part + 16, count);
    poke(part + 24, count);
    poke(part + 32, from);
    let copy = twin(part);
    give(part, 48);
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
