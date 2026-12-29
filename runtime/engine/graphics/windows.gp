// --- Fenêtres -------------------------------------------------------------------------------------------------
// Ce qu'une fenêtre retient, et ce que le programme y voit. linux/window.gp la demande à SDL, windows/window.gp directement à Windows.

private let CANVAS = 0;                     // l'image de l'objet Gallop, qui vit plus longtemps qu'elle
private let HANDLE = 8;                     // celle du système ; 0 une fois fermée
private let WINDOW_ID = 16;
private let IS_CLOSING = 24;
private let IS_FULL = 32;
private let IS_FAR = 40;                    // reçue par une autre tâche, qui ne peut rien y dessiner
private let LEFT = 48;                      // où commence le dessin, en pixels de l'écran : la fenêtre n'a pas toujours ses proportions
private let TOP = 56;
private let MOUSE_X = 64;                   // là où le programme voit la souris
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
private let PLACE = 1056;                   // sa place d'avant le plein écran, si c'est à nous de la retenir
private let NEXT_X = 1072;                  // là où il la verra à l'image suivante : l'endroit d'un clic, même si elle a bougé depuis
private let NEXT_Y = 1080;
private let LAST_X = 1088;                  // là où elle est vraiment
private let LAST_Y = 1096;
private let TRULY_DOWN = 1104;              // les boutons vraiment enfoncés, un bit chacun
private let LATER = 1112;                 // les gestes qui attendent l'image suivante : leur nombre, puis bouton, sens, clics de suite, x et y
private let MOST_LATER = 8;
private let WINDOW_SIZE = 1440;

private let KEYS = 32;
private let PRESSED = 0;
private let TYPED = 256;                    // un texte, ou 0
private let WHEEL = 264;                    // un double
private let CLICKED = 272;
private let RELEASED = 280;
private let CLICKS = 288;                   // du bouton gauche, de suite au même endroit
private let INPUTS_SIZE = 336;

// Ce qui attendait devient ce que voit le programme.
private method takeInputs(w: int) {
    release(peek(w + NOW + TYPED));
    copyWords(w + NOW, w + COMING, INPUTS_SIZE);
    fillBytes(w + COMING, 0, INPUTS_SIZE);
    copyWords(w + MOUSE_X, w + NEXT_X, 16);
    copyWords(w + NEXT_X, w + LAST_X, 16);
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

// Donne au dessin la taille de la fenêtre, en gardant ses proportions.
private method fitWindow(w: int) {
    if (!measure(w, true)) { return; }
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
    measure(w, false);
    let wide = double(peek4(at));
    let tall = double(peek4(at + 4));
    measure(w, true);
    let scale = densityOf(peek(w + CANVAS));
    poke(w + LAST_X, floor((x * double(peek4(at)) / wide - double(peek(w + LEFT))) / scale));
    poke(w + LAST_Y, floor((y * double(peek4(at + 4)) / tall - double(peek(w + TOP))) / scale));
    // Un bouton vient d'être enfoncé ou relâché : ce que le programme en fera vaut pour cet endroit, et non pour la suite du geste.
    if (!hasPressed(w) && peek(w + LATER) == 0) { copyWords(w + NEXT_X, w + LAST_X, 16); }
}

// Ce que l'utilisateur vient de faire dans cette fenêtre.
private method noteKey(w: int, key: int, isDown: bool, isRepeated: bool) {
    if (isDown) { setKey(w + COMING + PRESSED, if (isRepeated) key | 0x20000000 else key, true); }      // l'autre bit, pour wasTyped
    setKey(w + KEYS_DOWN, key, isDown);
}
private method noteText(w: int, text: string) {
    let before = peek(w + COMING + TYPED);
    let whole = (if (before == 0) "" else textAt(before)) + text;
    poke(w + COMING + TYPED, again(addressOf(whole)));
}
private method(bool) hasPressed(w: int) { return (peek(w + COMING + CLICKED) | peek(w + COMING + RELEASED)) != 0; }

// Là où est la souris. Une image ne montre qu'un endroit : enfoncé ici et relâché là-bas, même très vite, ce sont deux images.
private method noteButton(w: int, button: int, isDown: bool, clicks: int) {
    let bit = 1 << button;
    poke(w + TRULY_DOWN, if (isDown) peek(w + TRULY_DOWN) | bit else peek(w + TRULY_DOWN) & ~bit);
    let count = peek(w + LATER);
    let isHere = peek(w + NEXT_X) == peek(w + LAST_X) && peek(w + NEXT_Y) == peek(w + LAST_Y);
    if (count == 0 && (isHere || !hasPressed(w))) { press(w, button, isDown, clicks); return; }
    if (count == MOST_LATER) { return; }
    let place = w + LATER + 8 + count * 40;
    poke(place, button);
    poke(place + 8, if (isDown) 1 else 0);
    poke(place + 16, clicks);
    copyWords(place + 24, w + LAST_X, 16);
    poke(w + LATER, count + 1);
}
// Ceux qui attendaient, et qui se sont faits au même endroit.
private method takeWaiting(w: int) {
    let count = peek(w + LATER);
    if (count == 0) { return; }
    poke(w + QUIET, 0);
    if (hasPressed(w)) { return; }          // une autre fenêtre a déjà lu ceux de cette image
    let first = w + LATER + 8;
    copyWords(w + NEXT_X, first + 24, 16);
    var done = 0;
    while (done < count) {
        let place = first + done * 40;
        if (peek(place + 24) != peek(w + NEXT_X) || peek(place + 32) != peek(w + NEXT_Y)) { break; }
        press(w, peek(place), peek(place + 8) != 0, peek(place + 16));
        done++;
    }
    for (let at in 0..<(count - done) * 40 by 8) { poke(first + at, peek(first + done * 40 + at)); }
    poke(w + LATER, count - done);
    if (done == count) { poke(w + MOUSE_DOWN, peek(w + TRULY_DOWN)); }      // même si l'on a cliqué plus de fois qu'il n'y a de place
}
private method press(w: int, button: int, isDown: bool, clicks: int) {
    let coming = w + COMING;
    let bit = 1 << button;
    if (isDown) {
        if (button == 1) { poke(coming + CLICKS, clicks); }
        poke(w + MOUSE_DOWN, peek(w + MOUSE_DOWN) | bit);
        poke(coming + CLICKED, peek(coming + CLICKED) | bit);
    } else {
        poke(w + MOUSE_DOWN, peek(w + MOUSE_DOWN) & ~bit);
        poke(coming + RELEASED, peek(coming + RELEASED) | bit);
    }
}
private method noteWheel(w: int, steps: double) { poke(w + COMING + WHEEL, bitsOf(realOf(peek(w + COMING + WHEEL)) + steps)); }
private method noteLeft(w: int) {           // elle n'est plus au premier plan
    fillBytes(w + KEYS_DOWN, 0, KEYS * 8);
    letGo(w);
}
private method letGo(w: int) {
    poke(w + MOUSE_DOWN, 0);
    poke(w + TRULY_DOWN, 0);
    poke(w + LATER, 0);
}

private method windowClose(w: int) {
    if (peek(w + HANDLE) == 0) { return; }
    let handle = peek(w + HANDLE);
    poke(w + HANDLE, 0);
    closeFrame(handle);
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

private method(int) windowOpen(canvas: int, title: int) {
    if (hasTasks() && Engine.task != 0) { return drawFail("une fenêtre s'ouvre dans le programme principal, pas dans une tâche"); }
    if (!prepareScreen(title)) { return 0; }
    let wide = double(peek(canvas + SEEN_WIDE));
    let tall = double(peek(canvas + SEEN_TALL));
    var fit = 1.0;
    let at = room() + SCRATCH;
    if (screenRoom(at) && peek4(at + 8) << 32 > 0 && peek4(at + 12) << 32 > 0) {
        fit = min(1.0, min(double(peek4(at + 8)) / wide, double(peek4(at + 12)) / tall));       // plus grande que l'écran, elle en sortirait
    }
    let handle = openFrame(title, max(int(wide * fit), 1), max(int(tall * fit), 1));
    if (handle == 0) { return 0; }
    let w = newBlock(WINDOW_SIZE);
    poke(w + CANVAS, canvas);
    poke(w + HANDLE, handle);
    poke(w + WINDOW_ID, idOf(handle));
    poke(w + TITLE, again(title));
    for (let at in MOUSE_X..MOUSE_Y by 8) { poke(w + at, -1); }
    for (let at in NEXT_X..LAST_Y by 8) { poke(w + at, -1); }
    poke(w + NEXT_WINDOW, Drawing.windows);
    Drawing.windows = w;
    fitWindow(w);
    readEvents(0);
    return w;
}

// Montre l'image, attend le moment de la suivante, puis lit le clavier et la souris. Donne les secondes passées depuis l'image d'avant.
private method(double) windowShow(w: int, title: int, isFull: bool) {
    if (peek(w + IS_FAR) != 0) { panic("Une fenêtre ne se dessine que dans le programme principal.\nPourquoi : cette tâche n'en a qu'une copie.", siteText()); }
    flushOutput();
    let handle = peek(w + HANDLE);
    if (handle != 0) {
        if (!sameText(title, peek(w + TITLE))) {
            release(peek(w + TITLE));
            poke(w + TITLE, again(title));
            renameFrame(handle, title);
        }
        if ((peek(w + IS_FULL) != 0) != isFull) {
            poke(w + IS_FULL, if (isFull) 1 else 0);
            fillScreen(w, isFull);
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
        takeWaiting(w);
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

// kind : 0, un fichier qui existe ; 1, un fichier à écrire ; 2, un dossier. Donne "" si l'utilisateur renonce, 0 si rien ne s'ouvre.
private method(int) windowChoose(w: int, kind: int, name: int, endings: int, label: int) {
    if (peek(w + IS_FAR) != 0) { panic("Un fichier ne se choisit que dans le programme principal.\nPourquoi : cette tâche n'a qu'une copie de la fenêtre.", siteText()); }
    if (!windowIsOpen(w)) { return textOf(0, 0); }
    flushOutput();
    let chosen = askForFile(w, kind, name, endings, label);
    // Ce que l'utilisateur a tapé et cliqué pendant ce choix ne s'adressait pas au programme.
    takeInputs(w);
    takeInputs(w);
    fillBytes(w + KEYS_DOWN, 0, KEYS * 8);
    letGo(w);
    poke(w + QUIET, 0);
    poke(w + SHOWN, 0);
    return chosen;
}

