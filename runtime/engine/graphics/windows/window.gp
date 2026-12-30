// --- Fenêtres, sous Windows -----------------------------------------------------------------------------------
// Rien à installer : on parle directement à Windows. Il appelle windowEvent pour chaque chose qui arrive à une fenêtre.

private let FRAMED = 0xCF0000;              // une fenêtre avec un cadre, que l'on peut agrandir
private let BARE = 0x90000000;              // et sans cadre, pour le plein écran

private class Frames {
    static var name: int = 0;               // le nom de notre sorte de fenêtre
    static var hasEvent: bool = false;      // l'utilisateur vient de faire quelque chose
    static var half: int = 0;               // la première moitié d'un caractère que Windows donne en deux fois
    static var clickTime: int = 0;          // le dernier clic, pour reconnaître un double-clic
    static var clickX: int = 0;
    static var clickY: int = 0;
    static var clicks: int = 0;
}

private method(int) user4(at: int, i: int) { return peek4(at + i * 4) << 32 >> 32; }        // un nombre de 4 octets, avec son signe

private method(bool) prepareScreen(title: int) {
    if (Frames.name != 0) { return true; }
    ask("user32.SetProcessDpiAwarenessContext", [-4]);      // c'est nous qui tenons compte des écrans à petits pixels
    Frames.name = wideOf(cText("Gallop"));
    let about = newBlock(80);
    poke4(about, 80);
    poke4(about + 4, 0x20);
    poke(about + 8, calledByWindows("windowEvent"));
    poke(about + 24, ask("GetModuleHandleW", [0]));
    poke(about + 32, ask("user32.LoadIconW", [0, 32512]));
    poke(about + 40, ask("user32.LoadCursorW", [0, 32512]));
    poke(about + 64, Frames.name);
    askShort("user32.RegisterClassExW", [about]);
    give(about, 80);
    return true;
}

// Ce que le cadre ajoute autour d'une fenêtre de cette taille : le rectangle entier, rangé en `at`.
private method frameAround(at: int, width: int, height: int) {
    poke(at, 0);
    poke4(at + 8, width);
    poke4(at + 12, height);
    askShort("user32.AdjustWindowRectExForDpi", [at, FRAMED, 0, 0, askShort("user32.GetDpiForSystem", [])]);
}

// La place libre de l'écran, rangée en `at` : x, y, largeur et hauteur, sur 4 octets chacun. Comme le reste du moteur, en unités d'un écran
// ordinaire : une fenêtre garde ainsi la même taille apparente que les autres.
private method(bool) screenRoom(at: int) {
    let screen = at + 16;
    if (askShort("user32.SystemParametersInfoW", [0x30, 0, screen, 0]) == 0) { return false; }
    let wide = user4(screen, 2) - user4(screen, 0);
    let tall = user4(screen, 3) - user4(screen, 1);
    let dpi = askShort("user32.GetDpiForSystem", []);
    frameAround(at + 32, 0, 0);
    poke(at, 0);
    poke4(at + 8, (wide - user4(at + 32, 2) + user4(at + 32, 0)) * 96 / dpi);
    poke4(at + 12, (tall - user4(at + 32, 3) + user4(at + 32, 1)) * 96 / dpi);
    return true;
}

private method(int) openFrame(title: int, width: int, height: int) {
    let at = room() + SCRATCH;
    let dpi = askShort("user32.GetDpiForSystem", []);
    askShort("user32.SystemParametersInfoW", [0x30, 0, at, 0]);
    let screen = [user4(at, 0), user4(at, 1), user4(at, 2), user4(at, 3)];
    frameAround(at, width * dpi / 96, height * dpi / 96);
    let wide = user4(at, 2) - user4(at, 0);
    let tall = user4(at, 3) - user4(at, 1);
    let left = max((screen[0] + screen[2] - wide) / 2, screen[0]);
    let top = max((screen[1] + screen[3] - tall) / 2, screen[1]);
    let name = wideOf(title + TEXT);
    let handle = ask("user32.CreateWindowExW", [0, Frames.name, name, FRAMED, left, top, wide, tall, 0, 0, ask("GetModuleHandleW", [0]), 0]);
    let error = lastError();
    dropWide(name);
    if (handle == 0) { return drawFail("impossible d'ouvrir une fenêtre : erreur ${error} de Windows ; ce programme a-t-il un écran ?"); }
    askShort("user32.ShowWindow", [handle, 1]);
    return handle;
}
private method(int) idOf(handle: int) { return handle; }
private method closeFrame(handle: int) { askShort("user32.DestroyWindow", [handle]); }
private method renameFrame(handle: int, title: int) {
    let name = wideOf(title + TEXT);
    askShort("user32.SetWindowTextW", [handle, name]);
    dropWide(name);
}

private method fillScreen(w: int, isFull: bool) {
    let handle = peek(w + HANDLE);
    let about = newBlock(40);
    if (isFull) {
        askShort("user32.GetWindowRect", [handle, w + PLACE]);
        poke4(about, 40);
        askShort("user32.GetMonitorInfoW", [ask("user32.MonitorFromWindow", [handle, 2]), about]);
    } else { copyWords(about + 4, w + PLACE, 16); }
    ask("user32.SetWindowLongPtrW", [handle, -16, if (isFull) BARE else FRAMED | 0x10000000]);
    let left = user4(about, 1);
    let top = user4(about, 2);
    askShort("user32.SetWindowPos", [handle, 0, left, top, user4(about, 3) - left, user4(about, 4) - top, 0x220]);
    give(about, 40);
}

// Une taille de cette fenêtre, d'abord en largeur puis en hauteur, rangée dans room() ; faux si elle n'en a pas, comme une fenêtre réduite.
private method(bool) measure(w: int, inPixels: bool) {
    let at = room() + SCRATCH;
    let isKnown = askShort("user32.GetClientRect", [peek(w + HANDLE), at + 16]) != 0 && user4(at + 16, 2) > 0 && user4(at + 16, 3) > 0;
    poke(at, if (isKnown) peek(at + 24) else 0x100000001);
    return isKnown;
}

// Montre le dessin : l'image peut être plus petite que la fenêtre, avec du noir de chaque côté.
private method paintWindow(w: int) {
    let handle = peek(w + HANDLE);
    if (handle == 0 || !measure(w, true)) { return; }
    let wide = peek4(room() + SCRATCH);
    let tall = peek4(room() + SCRATCH + 4);
    let c = peek(w + CANVAS);
    let left = peek(w + LEFT);
    let top = peek(w + TOP);
    let right = left + peek(c + WIDE);
    let bottom = top + peek(c + TALL);
    let screen = ask("user32.GetDC", [handle]);
    let about = newBlock(40);
    poke4(about, 40);
    poke4(about + 4, peek(c + WIDE));
    poke4(about + 8, -peek(c + TALL));      // la première ligne est en haut
    poke4(about + 12, 32 << 16 | 1);
    askShort("gdi32.SetDIBitsToDevice", [screen, left, top, peek(c + WIDE), peek(c + TALL), 0, 0, 0, peek(c + TALL), peek(c + PIXELS), about, 0]);
    give(about, 40);
    blacken(screen, 0, 0, wide, top);
    blacken(screen, 0, bottom, wide, tall - bottom);
    blacken(screen, 0, top, left, bottom - top);
    blacken(screen, right, top, wide - right, bottom - top);
    askShort("user32.ReleaseDC", [handle, screen]);
}
private method blacken(screen: int, x: int, y: int, wide: int, tall: int) {
    if (wide > 0 && tall > 0) { askShort("gdi32.PatBlt", [screen, x, y, wide, tall, 0x42]); }
}

// --- Ce que fait l'utilisateur ---

// Lit tout ce que l'utilisateur vient de faire. S'il n'a rien fait, attend son prochain geste, au plus `wait` millisecondes.
private method(bool) readEvents(wait: int) {
    let message = newBlock(48);
    let end = seconds() + double(wait) / 1000.0;
    var left = wait;
    Frames.hasEvent = false;
    while (true) {
        if (left > 0) { askShort("user32.MsgWaitForMultipleObjectsEx", [0, 0, left, 0x4FF, 4]); }
        while (askShort("user32.PeekMessageW", [message, 0, 0, 0, 1]) != 0) {
            askShort("user32.TranslateMessage", [message]);
            ask("user32.DispatchMessageW", [message]);
        }
        left = if (wait > 0) ceil((end - seconds()) * 1000.0) else 0;
        if (Frames.hasEvent || left <= 0) { break; }        // Windows a aussi ses propres messages, qui ne regardent personne
    }
    give(message, 48);
    if (Frames.hasEvent) {
        var w = Drawing.windows;
        while (w != 0) { poke(w + QUIET, 0); w = peek(w + NEXT_WINDOW); }
    }
    return Frames.hasEvent;
}

private method(int) windowEvent(handle: int, sent: int, a: int, b: int) {
    let message = sent & 0xFFFFFFFF;
    if (message == 0x24) {                  // une fenêtre peut être plus petite que Windows ne le voudrait
        poke(b + 24, 0x100000001);
        return 0;
    }
    var w = Drawing.windows;
    while (w != 0 && peek(w + HANDLE) != handle) { w = peek(w + NEXT_WINDOW); }
    if (Shared.isEnding) { w = 0; }
    let answer = if (w == 0) null else answerTo(w, message, a, b);
    if (w != 0 && message >= 5 && message <= 0x10 && message != 0x0F || answer != null && message >= 0x100) { Frames.hasEvent = true; }
    return answer ?? ask("user32.DefWindowProcW", [handle, message, a, b]);
}

private method(int) shortAt(b: int, bit: int) { return b >> bit << 48 >> 48; }      // 16 bits de ce nombre, avec leur signe

// Ce qu'il faut répondre à Windows ; null pour qu'il s'en occupe comme d'habitude.
private method(int?) answerTo(w: int, message: int, a: int, b: int) {
    let handle = peek(w + HANDLE);
    match (message) {
        0x05 => {                           // elle change de taille ; pendant que l'utilisateur la tire, le programme, lui, attend
            fitWindow(w);
            paintWindow(w);
            return 0;
        }
        0x08 => { noteLeft(w); return null; }
        0x0F => {                           // elle vient de réapparaître
            paintWindow(w);
            askShort("user32.ValidateRect", [handle, 0]);
            return 0;
        }
        0x10 => { poke(w + IS_CLOSING, 1); return 0; }
        0x14 => return 1;                   // rien à effacer : tout sera redessiné
        0x100, 0x101, 0x104, 0x105 => {
            if (!isAltGraph(handle, message, a, b)) { noteKey(w, keyOf(a), message & 1 == 0, message & 1 == 0 && b >> 30 & 1 != 0); }
            return if (message >= 0x104 && a == 0x73) null else 0;          // Alt+F4 la ferme
        }
        0x102 => { noteChar(w, a & 0xFFFF); return 0; }
        0x106 => return if (a == 32) null else 0;       // Alt+Espace ouvre son menu ; les autres feraient un bruit
        0x112 => return if ((a & 0xFFF0) == 0xF100 && b == 0) 0 else null;     // Alt tout seul arrêterait le programme
        0x200 => { aimMouse(w, double(shortAt(b, 0)), double(shortAt(b, 16))); return 0; }
        0x201, 0x202, 0x204, 0x205, 0x207, 0x208, 0x20B, 0x20C => {
            let button = match (message) { 0x201, 0x202 => 1; 0x207, 0x208 => 2; 0x204, 0x205 => 3; else => 3 + (a >> 16 & 3); };
            let isDown = message == 0x201 || message == 0x204 || message == 0x207 || message == 0x20B;
            aimMouse(w, double(shortAt(b, 0)), double(shortAt(b, 16)));
            noteButton(w, button, isDown, if (isDown && button == 1) countClicks(shortAt(b, 0), shortAt(b, 16)) else 1);
            // Un bouton enfoncé reste à elle, même si la souris en sort.
            if (peek(w + TRULY_DOWN) != 0) { ask("user32.SetCapture", [handle]); } else { askShort("user32.ReleaseCapture", []); }
            return if (message >= 0x20B) 1 else 0;
        }
        0x20A => { noteWheel(w, double(shortAt(a, 16)) / 120.0); return 0; }
        0x2E0 => {                          // passée sur un écran aux pixels plus petits ou plus grands
            askShort("user32.SetWindowPos", [handle, 0, user4(b, 0), user4(b, 1), user4(b, 2) - user4(b, 0), user4(b, 3) - user4(b, 1), 0x14]);
            return 0;
        }
        else => return null;
    }
}

// La touche AltGr arrive précédée d'un Ctrl que personne n'a enfoncé.
private method(bool) isAltGraph(handle: int, message: int, a: int, b: int) {
    if (a != 0x11 || b >> 24 & 1 != 0) { return false; }
    let next = newBlock(48);
    let isNext = askShort("user32.PeekMessageW", [next, handle, 0x100, 0x105, 0]) != 0 && peek(next + 16) == 0x12 && peek(next + 24) >> 24 & 1 != 0
        && peek4(next + 32) == askShort("user32.GetMessageTime", []) & 0xFFFFFFFF;
    give(next, 48);
    return isNext;
}

// Le numéro de cette touche pour runtime/graphics.gp.
private method(int) keyOf(key: int) {
    if (key >= 0x41 && key <= 0x5A) { return key + 32; }
    if (key >= 0x60 && key <= 0x69) { return key - 0x60 + 48; }         // le pavé numérique
    if (key >= 0x70 && key <= 0x7B) { return 1 << 30 | key - 0x70 + 58; }
    let special = match (key) {
        0x10 => 225;
        0x11 => 224;
        0x12 => 226;
        0x21 => 75;
        0x22 => 78;
        0x23 => 77;
        0x24 => 74;
        0x25 => 80;
        0x26 => 82;
        0x27 => 79;
        0x28 => 81;
        0x2D => 73;
        else => 0;
    };
    return if (special != 0) 1 << 30 | special else if (key == 0x2E) 127 else if (key < 0x3A) key else 1 << 28 | key;
}

// Le texte tapé arrive par groupes de 16 bits.
private method noteChar(w: int, unit: int) {
    if (unit >= 0xD800 && unit < 0xDC00) { Frames.half = unit; return; }
    let code = if (unit >= 0xDC00 && unit < 0xE000) 0x10000 + (Frames.half - 0xD800 << 10) + unit - 0xDC00 else unit;
    if (code < 32 || code >= 127 && code < 160 || code > 0x10FFFF) { return; }
    let start = Engine.textTop;
    addChar(code);
    noteText(w, textAt(endText(start)));
}

private method(int) countClicks(x: int, y: int) {
    let time = askShort("user32.GetMessageTime", []);
    let isNear = abs(x - Frames.clickX) <= 4 && abs(y - Frames.clickY) <= 4;
    let isSoon = (time - Frames.clickTime) & 0xFFFFFFFF <= askShort("user32.GetDoubleClickTime", []);
    Frames.clicks = if (isNear && isSoon) Frames.clicks + 1 else 1;
    Frames.clickTime = time;
    Frames.clickX = x;
    Frames.clickY = y;
    return Frames.clicks;
}

// --- Le presse-papiers ---

// Un seul programme à la fois peut l'ouvrir, et celui qui en garde l'historique le fait juste après chaque copie : on insiste, un quart de seconde au plus.
private method(bool) openClipboard(w: int) {
    if (peek(w + HANDLE) == 0) { return false; }
    for (let i in 1..25) {
        if (askShort("user32.OpenClipboard", [peek(w + HANDLE)]) != 0) { return true; }
        ask("Sleep", [10]);
    }
    return false;
}

private method(int) windowClipboard(w: int) {
    if (!openClipboard(w)) { return textOf(0, 0); }
    let data = ask("user32.GetClipboardData", [13]);
    let at = if (data == 0) 0 else ask("GlobalLock", [data]);
    let start = Engine.textTop;
    if (at != 0) {
        addWide(at, wideLength(at));
        askShort("GlobalUnlock", [data]);
    }
    let text = endText(start);
    askShort("user32.CloseClipboard", []);
    return again(addressOf(textAt(text).replace("\r\n", "\n")));
}
private method windowCopy(w: int, text: int) {
    if (!openClipboard(w)) { return; }
    askShort("user32.EmptyClipboard", []);
    let lines = sharedText(text).replace("\r\n", "\n").replace("\n", "\r\n");
    let wide = wideOf(addressOf(lines) + TEXT);
    let size = wideLength(wide) * 2 + 2;
    let data = ask("GlobalAlloc", [2, size]);
    if (data != 0) {
        copyBytes(ask("GlobalLock", [data]), wide, size);
        askShort("GlobalUnlock", [data]);
        ask("user32.SetClipboardData", [13, data]);         // il est maintenant à Windows
    }
    dropWide(wide);
    askShort("user32.CloseClipboard", []);
}

// --- Le choix d'un fichier ---
// La fenêtre de Windows est un objet : la première place contient l'adresse d'un tableau de ses méthodes.

private method(int) tell(object: int, which: int, args: int[]) {
    let all = [object, 0, 0, 0, 0];
    for (let i, a in args) { all[i + 1] = a; }
    return askAt(peek(peek(object) + which * 8), [all[0], all[1], all[2], all[3], all[4]]) << 32 >> 32;
}
private let RELEASE = 2;                    // la place de ces méthodes
private let SHOW = 3;
private let SET_KINDS = 4;
private let SET_OPTIONS = 9;
private let GET_OPTIONS = 10;
private let SET_FOLDER = 12;
private let SET_NAME = 15;
private let GET_RESULT = 20;
private let GET_PATH = 5;
private let GIVEN_UP = 0x800704C7;

// Donne "" si l'utilisateur renonce, 0 si rien ne s'ouvre. Notre fenêtre reste dessinée pendant ce temps : Windows appelle windowEvent.
private method(int) askForFile(w: int, kind: int, name: int, endings: int, label: int) {
    askShort("ole32.CoInitializeEx", [0, 6]);
    let at = newBlock(80);
    poke(at, if (kind == 1) 0x4773BA21C0B4E2F3 else 0x4DDEE88ADC1C5A9C);
    poke(at + 8, if (kind == 1) -0x7414B936A1CC4573 else -0x851DFD5079F5E5B);
    poke(at + 16, if (kind == 1) 0x4CDB5FDE84BCCD23 else 0x4768D4ADD57C7288);
    poke(at + 24, if (kind == 1) -0x5487C2479B505B52 else 0x60D93295969D02BE);
    var error = askShort("ole32.CoCreateInstance", [at, 0, 1, at + 16, at + 32]);
    let box = peek(at + 32);
    if (error == 0) {
        tell(box, GET_OPTIONS, [at + 40]);
        tell(box, SET_OPTIONS, [peek4(at + 40) | (if (kind == 2) 0x20 else 0) | 0x48]);         // un vrai chemin, et sans changer de dossier
        startThere(box, at, sharedText(name), kind);
        var title = 0;
        var wanted = 0;
        if (kind == 0 && textSize(endings) > 0) {
            title = wideOf(label + TEXT);
            let kinds = sharedText(endings).split(';').map(e => "*.${e}").join(";");
            wanted = wideOf(addressOf(kinds) + TEXT);
            poke(at + 48, title);
            poke(at + 56, wanted);
            tell(box, SET_KINDS, [1, at + 48]);
        }
        error = tell(box, SHOW, [peek(w + HANDLE)]);
        dropWide(title);
        dropWide(wanted);
    }
    var chosen = 0;
    if (error == 0) {
        tell(box, GET_RESULT, [at + 64]);
        let item = peek(at + 64);
        tell(item, GET_PATH, [0x80058000, at + 72]);
        let start = Engine.textTop;
        addWidePath(peek(at + 72), wideLength(peek(at + 72)));
        chosen = endText(start);
        ask("ole32.CoTaskMemFree", [peek(at + 72)]);
        tell(item, RELEASE, []);
    } else if (error & 0xFFFFFFFF == GIVEN_UP) { chosen = textOf(0, 0); }
    else { drawFail("impossible d'ouvrir le choix d'un fichier : erreur ${(error & 0xFFFFFFFF).toHex()} de Windows"); }
    if (box != 0) { tell(box, RELEASE, []); }
    give(at, 80);
    ask("ole32.CoUninitialize", []);
    return chosen;
}

// `name` : un dossier où commencer, un nom à proposer, ou les deux à la suite.
private method startThere(box: int, at: int, name: string, kind: int) {
    if (name == "") { return; }
    let whole = fullPath(name);
    var slash = -1;
    for (let i, c in name) { if (c == '/') { slash = i; } }
    let folder = if (whole != null && folderExists(whole)) whole else fullPath(if (slash < 0) "." else name.substring(0, slash + 1));
    if (folder != null) {
        poke(at + 48, 0x42EEE71843826D1E);
        poke(at + 56, -0x1843C9E1D5EAA44);
        let plain = folder.replace("/", "\\");        // un chemin tel que l'écrit l'Explorateur
        let wide = wideOf(addressOf(plain) + TEXT);
        if (askShort("shell32.SHCreateItemFromParsingName", [wide, 0, at + 48, at + 64]) == 0) {
            tell(box, SET_FOLDER, [peek(at + 64)]);
            tell(peek(at + 64), RELEASE, []);
        }
        dropWide(wide);
    }
    if (kind != 2 && (whole == null || !folderExists(whole))) {
        let last = name.substring(slash + 1);
        let wide = wideOf(addressOf(last) + TEXT);
        tell(box, SET_NAME, [wide]);
        dropWide(wide);
    }
}
