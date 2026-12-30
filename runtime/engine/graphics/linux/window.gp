// --- Fenêtres et sons, sous Linux -----------------------------------------------------------------------------------------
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
        if (table != 0) { sdl(SDL_HINT, addressOf("SDL_NO_SIGNAL_HANDLERS") + TEXT, addressOf("1") + TEXT, 0, 0); }
    }
    unlock(SECRETS);
    return Shared.sdl != 0;
}

// --- Fenêtres ---

private method(bool) prepareScreen(title: int) {
    if (!loadSdl()) { return false; }
    if (Drawing.windows != 0) { return true; }
    sdl(SDL_ABOUT, title + TEXT, 0, 0, 0);
    if (sdlTrue(SDL_START, 0x20, 0, 0, 0)) { return true; }
    drawFail("impossible d'ouvrir une fenêtre : ${sdlError(300)} ; ce programme a-t-il un écran ?");
    return false;
}

// La place libre de l'écran, rangée en `at` : x, y, largeur et hauteur, sur 4 octets chacun.
private method(bool) screenRoom(at: int) {
    poke(at + 8, 0);
    return sdlTrue(SDL_DISPLAY_ROOM, sdl(SDL_DISPLAY, 0, 0, 0, 0), at, 0, 0);
}

private method(int) openFrame(title: int, width: int, height: int) {
    let handle = sdl(SDL_WINDOW, title + TEXT, width, height, 0x20 | 0x2000);
    if (handle == 0) { return drawFail("impossible d'ouvrir une fenêtre : ${sdlError(300)}"); }
    sdl(SDL_TYPING, handle, 0, 0, 0);
    return handle;
}
private method(int) idOf(handle: int) { return sdl(SDL_WINDOW_ID, handle, 0, 0, 0) & 0xFFFFFFFF; }
private method closeFrame(handle: int) { sdl(SDL_END_WINDOW, handle, 0, 0, 0); }
private method renameFrame(handle: int, title: int) { sdl(SDL_TITLE, handle, title + TEXT, 0, 0); }
private method fillScreen(w: int, isFull: bool) { sdl(SDL_FULL_SCREEN, peek(w + HANDLE), if (isFull) 1 else 0, 0, 0); }

// Une taille de cette fenêtre, d'abord en largeur puis en hauteur, rangée dans room() ; faux si SDL ne la connaît pas.
private method(bool) measure(w: int, inPixels: bool) {
    let at = room() + SCRATCH;
    poke(at, 0x100000001);
    return sdlTrue(if (inPixels) SDL_WINDOW_PIXELS else SDL_WINDOW_SIZE, peek(w + HANDLE), at, at + 4, 0) && peek4(at) << 32 > 0 && peek4(at + 4) << 32 > 0;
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

private method(double) floatAt(at: int) { return shortRealOf(peek4(at)); }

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
    match (kind) {
        0x210 => poke(w + IS_CLOSING, 1);
        0x20F => noteLeft(w);
        0x300, 0x301 => noteKey(w, plainKey(peek4(e + EVENT_KEY)), kind == 0x300, peek1(e + EVENT_REPEAT) != 0);
        0x303 => noteText(w, textAt(textFromC(peek(e + EVENT_TEXT))));
        0x400 => aimMouse(w, floatAt(e + EVENT_X), floatAt(e + EVENT_X + 4));
        0x401, 0x402 => {
            aimMouse(w, floatAt(e + EVENT_X), floatAt(e + EVENT_X + 4));
            let button = peek1(e + EVENT_BUTTON);
            if (button <= 5) { noteButton(w, button, kind == 0x401, peek1(e + EVENT_CLICKS)); }
        }
        0x403 => noteWheel(w, floatAt(e + EVENT_WHEEL));
        else => {}
    }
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

private method(int) windowClipboard(w: int) {
    let at = if (peek(w + HANDLE) == 0) 0 else sdl(SDL_CLIPBOARD, 0, 0, 0, 0);
    if (at == 0) { return textOf(0, 0); }
    let text = textFromC(at);
    sdl(SDL_FREE, at, 0, 0, 0);
    return text;
}
private method windowCopy(w: int, text: int) { if (peek(w + HANDLE) != 0) { sdl(SDL_COPY_TEXT, text + TEXT, 0, 0, 0); } }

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
    let size = lengthOfC(text + TEXT) + 1;
    let at = take(size);
    copyBytes(at, text + TEXT, size);
    return at;
}

private method dropRequest(q: int) {
    let free = callLibc(C_DLSYM, 0, addressOf("free") + TEXT, 0, 0);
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

private method(int) askForFile(w: int, kind: int, name: int, endings: int, label: int) {
    dropAnswered();
    let q = newBlock(REQUEST_SIZE);
    poke(q + COPY_TEXT, callLibc(C_DLSYM, 0, addressOf("strdup") + TEXT, 0, 0));
    poke(q + CHOICE_NAME, copyForC(name));
    poke(q + CHOICE_FILTER, copyForC(label));
    poke(q + CHOICE_FILTER + 8, copyForC(endings));
    let handle = peek(w + HANDLE);
    let place = if (textSize(name) == 0) 0 else peek(q + CHOICE_NAME);
    let hasFilter = kind == 0 && textSize(endings) > 0;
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
    return chosen;
}
