// --- Fenêtres et sons -----------------------------------------------------------------------------------------
// SDL3 s'en charge ; elle n'est chargée que si une fenêtre ou un son sert vraiment.

private let SDL_FUNCTIONS = ["SDL_Init", "SDL_GetError", "SDL_SetHint", "SDL_SetAppMetadata", "SDL_CreateWindow", "SDL_DestroyWindow", "SDL_GetWindowID",
    "SDL_GetWindowSize", "SDL_GetWindowSizeInPixels", "SDL_SetWindowFullscreen", "SDL_SetWindowTitle", "SDL_GetWindowSurface", "SDL_UpdateWindowSurface",
    "SDL_CreateSurfaceFrom", "SDL_DestroySurface", "SDL_SetSurfaceBlendMode", "SDL_BlitSurface", "SDL_FillSurfaceRect", "SDL_StartTextInput", "SDL_PollEvent",
    "SDL_GetClipboardText", "SDL_free", "SDL_WaitEventTimeout", "SDL_SetClipboardText", "SDL_ShowOpenFileDialog", "SDL_ShowSaveFileDialog",
    "SDL_ShowOpenFolderDialog", "SDL_GetPrimaryDisplay", "SDL_GetDisplayUsableBounds", "SDL_LoadWAV", "SDL_OpenAudioDevice", "SDL_CreateAudioStream",
    "SDL_DestroyAudioStream", "SDL_BindAudioStream", "SDL_PutAudioStreamData", "SDL_FlushAudioStream", "SDL_GetAudioStreamAvailable", "SDL_SetAudioStreamGain",
    "SDL_SetAudioStreamGetCallback"];
private let SDL_START = 0;                  // leur place dans cette liste
private let SDL_ERROR = 1;
private let SDL_HINT = 2;
private let SDL_ABOUT = 3;
private let SDL_WINDOW = 4;
private let SDL_END_WINDOW = 5;
private let SDL_WINDOW_ID = 6;
private let SDL_WINDOW_SIZE = 7;
private let SDL_WINDOW_PIXELS = 8;
private let SDL_FULL_SCREEN = 9;
private let SDL_TITLE = 10;
private let SDL_SCREEN = 11;
private let SDL_SHOW_SCREEN = 12;
private let SDL_SURFACE = 13;
private let SDL_END_SURFACE = 14;
private let SDL_BLEND = 15;
private let SDL_COPY_SURFACE = 16;
private let SDL_FILL_SURFACE = 17;
private let SDL_TYPING = 18;
private let SDL_EVENT = 19;
private let SDL_CLIPBOARD = 20;
private let SDL_FREE = 21;
private let SDL_WAIT_EVENT = 22;
private let SDL_COPY_TEXT = 23;
private let SDL_ASK_FILE = 24;              // puis où écrire, puis un dossier
private let SDL_DISPLAY = 27;
private let SDL_DISPLAY_ROOM = 28;
private let SDL_WAV = 29;
private let SDL_AUDIO = 30;
private let SDL_STREAM = 31;
private let SDL_END_STREAM = 32;
private let SDL_BIND_STREAM = 33;
private let SDL_FEED_STREAM = 34;
private let SDL_FLUSH_STREAM = 35;
private let SDL_LEFT_IN_STREAM = 36;
private let SDL_VOLUME = 37;
private let SDL_WHEN_HUNGRY = 38;

private method(int) sdl(which: int, a: int, b: int, c: int, d: int) { return callC(peek(Shared.sdl + which * 8), a, b, c, d); }
private method(bool) sdlTrue(which: int, a: int, b: int, c: int, d: int) { return sdl(which, a, b, c, d) & 255 != 0; }
private method(string) sdlError(most: int) { return startOfText(sdl(SDL_ERROR, 0, 0, 0, 0), most); }

private method(bool) loadSdl() {
    lock(SECRETS);
    if (Shared.sdl == 0) {
        let table = openFunctions(["libSDL3.so.0", "libSDL3.so"], SDL_FUNCTIONS.copy(),
            "les fenêtres et les sons demandent SDL3, qui n'est pas installée (sudo apt install libsdl3-0)", "SDL3");
        Shared.sdl = table;
        // Ctrl+C dans le terminal arrête le programme, comme d'habitude.
        if (table != 0) { sdl(SDL_HINT, addressOf("SDL_NO_SIGNAL_HANDLERS") + 40, addressOf("1") + 40, 0, 0); }
    }
    unlock(SECRETS);
    return Shared.sdl != 0;
}

// --- Fenêtres ---

private let CANVAS = 0;                     // l'image de l'objet Gallop, qui vit plus longtemps qu'elle
private let HANDLE = 8;                     // celle de SDL ; 0 une fois fermée
private let WINDOW_ID = 16;
private let IS_CLOSING = 24;
private let IS_FULL = 32;
private let IS_FAR = 40;                    // reçue par une autre tâche, qui ne peut rien y dessiner
private let LEFT = 48;                      // où commence le dessin, en pixels de l'écran : la fenêtre n'a pas toujours ses proportions
private let TOP = 56;
private let MOUSE_X = 64;
private let MOUSE_Y = 72;
private let MOUSE_DOWN = 80;                // un bit par bouton
private let QUIET = 88;                     // les images montrées depuis le dernier geste de l'utilisateur
private let SHOWN = 96;                     // l'heure de la dernière image, et celle de la prochaine
private let NEXT_SHOW = 104;
private let TITLE = 112;                    // un texte
private let NEXT_WINDOW = 120;
private let KEYS_DOWN = 128;                // les touches enfoncées, 0 pour une place libre
private let NOW = 384;                      // ce que l'utilisateur a fait depuis l'image d'avant : un bloc d'INPUTS_SIZE
private let COMING = 720;                   // et ce qu'une autre fenêtre a lu entre-temps, pour la prochaine
private let WINDOW_SIZE = 1056;

private let KEYS = 32;
private let PRESSED = 0;
private let TYPED = 256;                    // un texte, ou 0
private let WHEEL = 264;                    // un double
private let CLICKED = 272;
private let RELEASED = 280;
private let CLICKS = 288;                   // du bouton gauche, de suite au même endroit
private let INPUTS_SIZE = 336;

private method(double) floatAt(at: int) { return shortRealOf(peek4(at)); }

// Ce qui attendait devient ce que voit le programme.
private method takeInputs(w: int) {
    release(peek(w + NOW + TYPED));
    copyWords(w + NOW, w + COMING, INPUTS_SIZE);
    fillBytes(w + COMING, 0, INPUTS_SIZE);
}

private method(int) keyPlace(keys: int, key: int) {
    for (let i in 0..<KEYS) { if (peek(keys + i * 8) == key) { return keys + i * 8; } }
    return 0;
}
private method setKey(keys: int, key: int, isIn: bool) {
    let known = keyPlace(keys, key);
    if ((known != 0) == isIn) { return; }
    let place = if (isIn) keyPlace(keys, 0) else known;
    if (place != 0) { poke(place, if (isIn) key else 0); }
}

// Le pavé numérique, et les touches qui existent en double, comptent comme les autres.
private method(int) plainKey(key: int) {
    if (key >= 65 && key <= 90) { return key + 32; }
    if (key >= 0x40000059 && key <= 0x40000061) { return key - 0x40000059 + 49; }
    return match (key) {
        0x40000062 => 48;
        0x40000058 => 13;
        0x400000E4 => 0x400000E0;
        0x400000E5 => 0x400000E1;
        0x400000E6 => 0x400000E2;
        else => key;
    };
}

// Une taille de cette fenêtre, d'abord en largeur puis en hauteur, rangée dans room() ; faux si SDL ne la connaît pas.
private method(bool) askSize(w: int, which: int) {
    let at = room() + SCRATCH;
    poke(at, 0x100000001);
    return sdlTrue(which, peek(w + HANDLE), at, at + 4, 0) && peek4(at) << 32 > 0 && peek4(at + 4) << 32 > 0;
}

// Donne au dessin la taille de la fenêtre, en gardant ses proportions.
private method fitWindow(w: int) {
    if (!askSize(w, SDL_WINDOW_PIXELS)) { return; }
    let wide = peek4(room() + SCRATCH);
    let tall = peek4(room() + SCRATCH + 4);
    let c = peek(w + CANVAS);
    let scale = min(double(wide) / double(peek(c + SEEN_WIDE)), double(tall) / double(peek(c + SEEN_TALL)));
    let width = max(round(double(peek(c + SEEN_WIDE)) * scale), 1);
    let height = max(round(double(peek(c + SEEN_TALL)) * scale), 1);
    if (width > LARGEST || height > LARGEST) { return; }
    resizeImage(c, width, height);
    poke(w + LEFT, (wide - width) >> 1);
    poke(w + TOP, (tall - height) >> 1);
}

private method aimMouse(w: int, x: double, y: double) {
    let at = room() + SCRATCH;
    askSize(w, SDL_WINDOW_SIZE);
    let wide = double(peek4(at));
    let tall = double(peek4(at + 4));
    askSize(w, SDL_WINDOW_PIXELS);
    let scale = densityOf(peek(w + CANVAS));
    poke(w + MOUSE_X, floor((x * double(peek4(at)) / wide - double(peek(w + LEFT))) / scale));
    poke(w + MOUSE_Y, floor((y * double(peek4(at + 4)) / tall - double(peek(w + TOP))) / scale));
}

// Un événement de SDL_events.h : 128 octets, dont l'arrangement dépend de sa sorte.
private let EVENT_WINDOW = 16;
private let EVENT_KEY = 28;
private let EVENT_REPEAT = 37;
private let EVENT_TEXT = 24;
private let EVENT_X = 28;
private let EVENT_WHEEL = 28;
private let EVENT_BUTTON = 24;
private let EVENT_CLICKS = 26;
private let EVENT_SIZE = 256;

// Lit tout ce que l'utilisateur vient de faire. S'il n'a rien fait, attend son prochain geste, au plus `wait` millisecondes.
private method(bool) readEvents(wait: int) {
    let e = newBlock(EVENT_SIZE);
    var any = false;
    while (if (wait > 0 && !any) sdlTrue(SDL_WAIT_EVENT, e, wait, 0, 0) else sdlTrue(SDL_EVENT, e, 0, 0, 0)) {
        any = true;
        let kind = peek4(e);
        let id = peek4(e + EVENT_WINDOW);
        var target = 0;
        var w = Drawing.windows;
        while (w != 0) {
            poke(w + QUIET, 0);
            if (kind == 0x100) { poke(w + IS_CLOSING, 1); }
            if (peek(w + WINDOW_ID) == id && target == 0) { target = w; }
            w = peek(w + NEXT_WINDOW);
        }
        if (target != 0 && peek(target + HANDLE) != 0) { noteEvent(target, kind, e); }
    }
    give(e, EVENT_SIZE);
    return any;
}

private method noteEvent(w: int, kind: int, e: int) {
    let coming = w + COMING;
    match (kind) {
        0x210 => poke(w + IS_CLOSING, 1);
        0x20F => { fillBytes(w + KEYS_DOWN, 0, KEYS * 8); poke(w + MOUSE_DOWN, 0); }       // elle n'est plus au premier plan
        0x300, 0x301 => {
            let key = plainKey(peek4(e + EVENT_KEY));
            let isRepeated = peek1(e + EVENT_REPEAT) != 0;
            if (kind == 0x300) { setKey(coming + PRESSED, if (isRepeated) key | 0x20000000 else key, true); }      // l'autre bit, pour wasTyped
            setKey(w + KEYS_DOWN, key, kind == 0x300);
        }
        0x303 => {
            let before = peek(coming + TYPED);
            let text = (if (before == 0) "" else textAt(before)) + textAt(textFromC(peek(e + EVENT_TEXT)));
            poke(coming + TYPED, again(addressOf(text)));
        }
        0x400 => aimMouse(w, floatAt(e + EVENT_X), floatAt(e + EVENT_X + 4));
        0x401, 0x402 => {
            aimMouse(w, floatAt(e + EVENT_X), floatAt(e + EVENT_X + 4));
            let button = peek1(e + EVENT_BUTTON);
            if (button > 5) { return; }
            let bit = 1 << button;
            if (kind == 0x401) {
                if (button == 1) { poke(coming + CLICKS, peek1(e + EVENT_CLICKS)); }
                poke(w + MOUSE_DOWN, peek(w + MOUSE_DOWN) | bit);
                poke(coming + CLICKED, peek(coming + CLICKED) | bit);
            } else {
                poke(w + MOUSE_DOWN, peek(w + MOUSE_DOWN) & ~bit);
                poke(coming + RELEASED, peek(coming + RELEASED) | bit);
            }
        }
        0x403 => poke(coming + WHEEL, bitsOf(realOf(peek(coming + WHEEL)) + floatAt(e + EVENT_WHEEL)));
        else => {}
    }
}

private method windowClose(w: int) {
    if (peek(w + HANDLE) == 0) { return; }
    sdl(SDL_END_WINDOW, peek(w + HANDLE), 0, 0, 0);
    poke(w + HANDLE, 0);
}

private method windowFree(w: int) {
    if (w == 0) { return; }
    windowClose(w);
    if (Drawing.windows == w) { Drawing.windows = peek(w + NEXT_WINDOW); }
    var other = Drawing.windows;
    while (other != 0) {
        if (peek(other + NEXT_WINDOW) == w) { poke(other + NEXT_WINDOW, peek(w + NEXT_WINDOW)); }
        other = peek(other + NEXT_WINDOW);
    }
    release(peek(w + NOW + TYPED));
    release(peek(w + COMING + TYPED));
    release(peek(w + TITLE));
    give(w, WINDOW_SIZE);
}

// Une autre tâche n'en reçoit que les mesures.
private method(int) holdWindow(w: int) {
    if (w == 0) { return 0; }
    let far = newBlock(WINDOW_SIZE);
    poke(far + CANVAS, peek(w + CANVAS));
    poke(far + IS_FAR, 1);
    return far;
}

// Montre le dessin : l'image peut être plus petite que la fenêtre, avec du noir de chaque côté.
private method paintWindow(w: int) {
    let c = peek(w + CANVAS);
    let screen = sdl(SDL_SCREEN, peek(w + HANDLE), 0, 0, 0);
    if (screen == 0) { return; }
    let drawing = callFar(peek(Shared.sdl + SDL_SURFACE * 8), peek(c + WIDE), peek(c + TALL), 0x16161804, peek(c + PIXELS), peek(c + WIDE) * 4, 0, 0);
    if (drawing == 0) { return; }
    let place = room() + SCRATCH;
    poke4(place, peek(w + LEFT));
    poke4(place + 4, peek(w + TOP));
    poke4(place + 8, peek(c + WIDE));
    poke4(place + 12, peek(c + TALL));
    if (peek(w + LEFT) > 0 || peek(w + TOP) > 0) { sdl(SDL_FILL_SURFACE, screen, 0, 0, 0); }
    sdl(SDL_BLEND, drawing, 0, 0, 0);
    sdl(SDL_COPY_SURFACE, drawing, 0, screen, place);
    sdl(SDL_END_SURFACE, drawing, 0, 0, 0);
    sdl(SDL_SHOW_SCREEN, peek(w + HANDLE), 0, 0, 0);
}

private method(int) windowOpen(canvas: int, title: int) {
    if (hasTasks() && Engine.task != 0) { return drawFail("une fenêtre s'ouvre dans le programme principal, pas dans une tâche"); }
    if (!loadSdl()) { return 0; }
    if (Drawing.windows == 0) {
        sdl(SDL_ABOUT, title + 40, 0, 0, 0);
        if (!sdlTrue(SDL_START, 0x20, 0, 0, 0)) { return drawFail("impossible d'ouvrir une fenêtre : ${sdlError(300)} ; ce programme a-t-il un écran ?"); }
    }
    let wide = double(peek(canvas + SEEN_WIDE));
    let tall = double(peek(canvas + SEEN_TALL));
    var fit = 1.0;
    let at = room() + SCRATCH;
    poke(at + 8, 0);
    if (sdlTrue(SDL_DISPLAY_ROOM, sdl(SDL_DISPLAY, 0, 0, 0, 0), at, 0, 0) && peek4(at + 8) << 32 > 0 && peek4(at + 12) << 32 > 0) {
        fit = min(1.0, min(double(peek4(at + 8)) / wide, double(peek4(at + 12)) / tall));       // plus grande que l'écran, elle en sortirait
    }
    let handle = sdl(SDL_WINDOW, title + 40, max(int(wide * fit), 1), max(int(tall * fit), 1), 0x20 | 0x2000);
    if (handle == 0) { return drawFail("impossible d'ouvrir une fenêtre : ${sdlError(300)}"); }
    let w = newBlock(WINDOW_SIZE);
    poke(w + CANVAS, canvas);
    poke(w + HANDLE, handle);
    poke(w + WINDOW_ID, sdl(SDL_WINDOW_ID, handle, 0, 0, 0) & 0xFFFFFFFF);
    poke(w + TITLE, again(title));
    poke(w + MOUSE_X, -1);
    poke(w + MOUSE_Y, -1);
    poke(w + NEXT_WINDOW, Drawing.windows);
    Drawing.windows = w;
    sdl(SDL_TYPING, handle, 0, 0, 0);
    fitWindow(w);
    readEvents(0);
    return w;
}

// Montre l'image, attend le moment de la suivante, puis lit le clavier et la souris. Donne les secondes passées depuis l'image d'avant.
private method(double) windowShow(w: int, title: int, isFull: bool) {
    if (peek(w + IS_FAR) != 0) { panic("une fenêtre ne se dessine que dans le programme principal ; cette tâche n'en a qu'une copie", siteText()); }
    flushOutput();
    let handle = peek(w + HANDLE);
    if (handle != 0) {
        if (!sameText(title, peek(w + TITLE))) {
            release(peek(w + TITLE));
            poke(w + TITLE, again(title));
            sdl(SDL_TITLE, handle, title + 40, 0, 0);
        }
        if ((peek(w + IS_FULL) != 0) != isFull) {
            poke(w + IS_FULL, if (isFull) 1 else 0);
            sdl(SDL_FULL_SCREEN, handle, peek(w + IS_FULL), 0, 0);
        }
        paintWindow(w);
    }
    var now = seconds();
    let next = realOf(peek(w + NEXT_SHOW));
    if (next > now) {
        waitFor(min(next - now, 0.1));
        now = seconds();
    }
    poke(w + NEXT_SHOW, bitsOf(max(next + 1.0 / 60.0, now + 1.0 / 120.0)));     // en retard, on repart d'ici au lieu de courir après
    let shown = realOf(peek(w + SHOWN));
    poke(w + SHOWN, bitsOf(now));
    if (handle != 0) {
        poke(w + QUIET, peek(w + QUIET) + 1);
        readEvents(0);
        fitWindow(w);
    }
    takeInputs(w);
    return if (shown > 0.0) min(now - shown, 0.1) else 0.0;
}

// Dort jusqu'au prochain geste de l'utilisateur, au plus `seconds`. Un geste peut changer l'image suivante et celle d'après : tant
// qu'elles ne sont pas montrées, il n'y a pas à attendre.
private method(bool) windowWait(w: int, seconds: double) {
    if (peek(w + HANDLE) == 0 || peek(w + IS_FAR) != 0 || peek(w + IS_CLOSING) != 0 || peek(w + QUIET) < 3 || !(seconds > 0.0)) { return false; }
    flushOutput();
    if (!readEvents(if (seconds < 1e6) ceil(seconds * 1000.0) else 1_000_000_000)) { return false; }
    fitWindow(w);
    takeInputs(w);
    return true;
}

private method(bool) windowIsOpen(w: int) { return peek(w + HANDLE) != 0 && peek(w + IS_CLOSING) == 0; }
private method(bool) windowIsDown(w: int, key: int) { return keyPlace(w + KEYS_DOWN, key) != 0; }
private method(bool) windowWasPressed(w: int, key: int) { return keyPlace(w + NOW + PRESSED, key) != 0; }
private method(int) windowTyped(w: int) { return if (peek(w + NOW + TYPED) == 0) textOf(0, 0) else again(peek(w + NOW + TYPED)); }
private method(int) windowMouseX(w: int) { return peek(w + MOUSE_X); }
private method(int) windowMouseY(w: int) { return peek(w + MOUSE_Y); }
private method(double) windowWheel(w: int) { return realOf(peek(w + NOW + WHEEL)); }
private method(int) windowClicks(w: int) { return peek(w + NOW + CLICKS); }

// what : 0, ce bouton est enfoncé ; 1, il vient de l'être ; 2, il vient d'être relâché.
private method(bool) windowMouse(w: int, button: int, what: int) {
    return peek(w + (if (what == 0) MOUSE_DOWN else if (what == 1) NOW + CLICKED else NOW + RELEASED)) >> button & 1 != 0;
}

private method(int) windowClipboard(w: int) {
    let at = if (peek(w + HANDLE) == 0) 0 else sdl(SDL_CLIPBOARD, 0, 0, 0, 0);
    if (at == 0) { return textOf(0, 0); }
    let text = textFromC(at);
    sdl(SDL_FREE, at, 0, 0, 0);
    return text;
}
private method windowCopy(w: int, text: int) { if (peek(w + HANDLE) != 0) { sdl(SDL_COPY_TEXT, text + 40, 0, 0, 0); } }

// Le choix d'un fichier. Le système répond quand il veut, souvent depuis un fil à lui, qui n'a rien de ce qu'il faut à Gallop : answerRequest ne se sert
// donc que de la bibliothèque du C. Une demande que le programme a cessé d'attendre reste là jusqu'à sa réponse.
private let ANSWERED = 0;                   // 4 octets : 1 quand la réponse est là
private let CHOSEN = 8;                     // le chemin, donné par strdup ; 0 : ce choix n'a pas pu s'ouvrir
private let CHOICE_ERROR = 16;
private let COPY_TEXT = 24;                 // strdup
private let CHOICE_NAME = 32;               // des textes du C, lus par SDL jusqu'à la réponse
private let CHOICE_FILTER = 40;             // SDL_DialogFileFilter : le nom des sortes de fichiers, puis leurs fins
private let NEXT_REQUEST = 56;
private let REQUEST_SIZE = 64;

private method answerRequest(request: int, files: int, filter: int) {
    let isFailed = files == 0;
    let first = if (isFailed) sdl(SDL_ERROR, 0, 0, 0, 0) else peek(files);
    let text = if (first == 0) request + NEXT_REQUEST else first;       // l'utilisateur a renoncé : un texte vide
    poke(request + (if (isFailed) CHOICE_ERROR else CHOSEN), callC(peek(request + COPY_TEXT), text, 0, 0, 0));
    exchange(request + ANSWERED, 1);
}

private method(int) copyForC(text: int) {
    let size = lengthOfC(text + 40) + 1;
    let at = take(size);
    copyBytes(at, text + 40, size);
    return at;
}

private method dropRequest(q: int) {
    let free = callLibc(C_DLSYM, 0, addressOf("free") + 40, 0, 0);
    callC(free, peek(q + CHOSEN), 0, 0, 0);
    callC(free, peek(q + CHOICE_ERROR), 0, 0, 0);
    for (let part in [CHOICE_NAME, CHOICE_FILTER, CHOICE_FILTER + 8]) { let at = peek(q + part); give(at, lengthOfC(at) + 1); }
    give(q, REQUEST_SIZE);
}

// Oublie les demandes abandonnées qui ont fini par avoir une réponse.
private method dropAnswered() {
    var kept = 0;
    var q = Drawing.requests;
    while (q != 0) {
        let next = peek(q + NEXT_REQUEST);
        if (peek4(q + ANSWERED) != 0) { poke(q + NEXT_REQUEST, 0); dropRequest(q); }
        else { poke(q + NEXT_REQUEST, kept); kept = q; }
        q = next;
    }
    Drawing.requests = kept;
}

// kind : 0, un fichier qui existe ; 1, un fichier à écrire ; 2, un dossier. Donne "" si l'utilisateur renonce, 0 si rien ne s'ouvre.
private method(int) windowChoose(w: int, kind: int, name: int, endings: int, label: int) {
    if (peek(w + IS_FAR) != 0) { panic("un fichier ne se choisit que dans le programme principal ; cette tâche n'a qu'une copie de la fenêtre", siteText()); }
    if (!windowIsOpen(w)) { return textOf(0, 0); }
    flushOutput();
    dropAnswered();
    let q = newBlock(REQUEST_SIZE);
    poke(q + COPY_TEXT, callLibc(C_DLSYM, 0, addressOf("strdup") + 40, 0, 0));
    poke(q + CHOICE_NAME, copyForC(name));
    poke(q + CHOICE_FILTER, copyForC(label));
    poke(q + CHOICE_FILTER + 8, copyForC(endings));
    let handle = peek(w + HANDLE);
    let place = if (peek(name + 16) == 0) 0 else peek(q + CHOICE_NAME);
    let hasFilter = kind == 0 && peek(endings + 16) > 0;
    let code = peek(Shared.sdl + (SDL_ASK_FILE + kind) * 8);
    let answer = codeOf("answerRequest");
    if (kind == 2) { callFar(code, answer, q, handle, place, 0, 0, 0); }
    else { callFar(code, answer, q, handle, if (hasFilter) q + CHOICE_FILTER else 0, if (hasFilter) 1 else 0, place, 0); }
    while (peek4(q + ANSWERED) == 0 && peek(w + IS_CLOSING) == 0) {     // la fenêtre reste dessinée pendant ce temps
        readEvents(30);
        fitWindow(w);
        paintWindow(w);
    }
    var chosen = 0;
    if (exchange(q + ANSWERED, 0) != 0) {
        if (peek(q + CHOSEN) != 0) { chosen = textFromC(peek(q + CHOSEN)); }
        else { drawFail("impossible d'ouvrir le choix d'un fichier : ${startOfText(peek(q + CHOICE_ERROR), 190)}"); }
        dropRequest(q);
    } else {
        chosen = textOf(0, 0);
        poke(q + NEXT_REQUEST, Drawing.requests);
        Drawing.requests = q;
    }
    // Ce que l'utilisateur a tapé et cliqué pendant ce choix ne s'adressait pas au programme.
    takeInputs(w);
    takeInputs(w);
    fillBytes(w + KEYS_DOWN, 0, KEYS * 8);
    poke(w + MOUSE_DOWN, 0);
    poke(w + QUIET, 0);
    poke(w + SHOWN, 0);
    return chosen;
}

// --- Sons ---
// La carte son sert à toutes les tâches : on n'y touche qu'en tenant le verrou SECRETS.

private let OWNERS = 0;                     // les objets Gallop qui le désignent
private let USES = 8;                       // eux, et chaque lecture en cours
private let SOUND_KIND = 16;                // SDL_AudioSpec : 12 octets
private let SOUND_DATA = 32;
private let SOUND_BYTES = 40;
private let SOUND_SIZE = 48;

private let PLAY_STREAM = 0;                // une lecture en cours
private let PLAYED = 8;
private let IS_LOOP = 16;
private let NEXT_PLAY = 24;
private let PLAY_SIZE = 32;

private method forgetSound(s: int) {
    poke(s + USES, peek(s + USES) - 1);
    if (peek(s + USES) > 0) { return; }
    sdl(SDL_FREE, peek(s + SOUND_DATA), 0, 0, 0);
    give(s, SOUND_SIZE);
}

// Oublie les lectures finies, et celles de `stopped`.
private method sweepSounds(stopped: int, onlyLoops: bool) {
    var before = 0;
    var play = Shared.plays;
    while (play != 0) {
        let next = peek(play + NEXT_PLAY);
        let isLoop = peek(play + IS_LOOP) != 0;
        let stream = peek(play + PLAY_STREAM);
        let isStopped = peek(play + PLAYED) == stopped && (isLoop || !onlyLoops);
        if (!isStopped && (isLoop || sdl(SDL_LEFT_IN_STREAM, stream, 0, 0, 0) << 32 > 0)) { before = play; play = next; continue; }
        if (before == 0) { Shared.plays = next; } else { poke(before + NEXT_PLAY, next); }
        sdl(SDL_END_STREAM, stream, 0, 0, 0);
        forgetSound(peek(play + PLAYED));
        give(play, PLAY_SIZE);
        play = next;
    }
}

private method(int) soundRead(path: int) {
    if (!loadSdl()) { return 0; }
    let error = system(21, path + 40, 4, 0);
    if (error < 0) { return drawFail("impossible de lire le son « ${sharedText(path)} » : ${whyUnread(error)}"); }
    let s = newBlock(SOUND_SIZE);
    if (!sdlTrue(SDL_WAV, path + 40, s + SOUND_KIND, s + SOUND_DATA, s + SOUND_BYTES) || peek4(s + SOUND_BYTES) >= 1 << 31) {
        sdl(SDL_FREE, peek(s + SOUND_DATA), 0, 0, 0);
        give(s, SOUND_SIZE);
        return drawFail("« ${sharedText(path)} » n'est pas un son .wav : ${sdlError(150)}");
    }
    poke(s + OWNERS, 1);
    poke(s + USES, 1);
    return s;
}

private method(int) holdSound(s: int) {
    if (s == 0) { return 0; }
    lock(SECRETS);
    poke(s + USES, peek(s + USES) + 1);
    poke(s + OWNERS, peek(s + OWNERS) + 1);
    unlock(SECRETS);
    return s;
}

private method soundFree(s: int) {
    if (s == 0) { return; }
    lock(SECRETS);
    poke(s + OWNERS, peek(s + OWNERS) - 1);
    if (peek(s + OWNERS) == 0) { sweepSounds(s, true); }        // un son qui tourne en boucle s'arrête avec l'objet ; les autres finissent
    forgetSound(s);
    unlock(SECRETS);
}

// SDL redemande de quoi jouer, depuis un fil à elle : rien ici ne doit toucher à la mémoire de Gallop.
private method soundAgain(s: int, stream: int, more: int, total: int) {
    let size = peek(s + SOUND_BYTES);
    var left = more << 32 >> 32;
    while (left > 0 && size > 0) {
        sdl(SDL_FEED_STREAM, stream, peek(s + SOUND_DATA), size, 0);
        left -= size;
    }
}

private method soundPlay(s: int, volume: double, isLoop: bool) {
    lock(SECRETS);
    startSound(s, volume, isLoop);
    unlock(SECRETS);
}
private method startSound(s: int, volume: double, isLoop: bool) {
    sweepSounds(if (isLoop) s else 0, true);
    if (Shared.audio == 0 && !Shared.isSilent && sdlTrue(SDL_START, 0x10, 0, 0, 0)) { Shared.audio = sdl(SDL_AUDIO, 0xFFFFFFFF, 0, 0, 0) & 0xFFFFFFFF; }
    if (Shared.audio == 0) {                // un jeu reste jouable sans le son
        if (!Shared.isSilent) { eprintln("pas de son : ${sdlError(300)}"); }
        Shared.isSilent = true;
        return;
    }
    let stream = sdl(SDL_STREAM, s + SOUND_KIND, s + SOUND_KIND, 0, 0);
    if (stream == 0) { panic(TOO_BIG, null); }
    let play = take(PLAY_SIZE);
    poke(play + PLAY_STREAM, stream);
    poke(play + PLAYED, s);
    poke(play + IS_LOOP, if (isLoop) 1 else 0);
    poke(play + NEXT_PLAY, Shared.plays);
    Shared.plays = play;
    poke(s + USES, peek(s + USES) + 1);
    callReal(peek(Shared.sdl + SDL_VOLUME * 8), stream, min(max(volume, 0.0), 10.0));
    if (isLoop) { sdl(SDL_WHEN_HUNGRY, stream, codeOf("soundAgain"), s, 0); }
    else {
        sdl(SDL_FEED_STREAM, stream, peek(s + SOUND_DATA), peek(s + SOUND_BYTES), 0);
        sdl(SDL_FLUSH_STREAM, stream, 0, 0, 0);
    }
    sdl(SDL_BIND_STREAM, Shared.audio, stream, 0, 0);
}

private method soundStop(s: int) {
    lock(SECRETS);
    sweepSounds(s, false);
    unlock(SECRETS);
}

private method(bool) soundIsPlaying(s: int) {
    lock(SECRETS);
    sweepSounds(0, true);
    var play = Shared.plays;
    while (play != 0 && peek(play + PLAYED) != s) { play = peek(play + NEXT_PLAY); }
    unlock(SECRETS);
    return play != 0;
}
