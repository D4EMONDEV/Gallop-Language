// Fenêtres, dessins, images et sons. Ce fichier s'ajoute à un programme qui utilise l'un de ces noms. Ce qui suit est fait par
// runtime/engine/graphics : gp_image_new y devient imageNew.

extern "engine" {
    private class GpImage;
    private method(string) gp_draw_problem();
    private method(GpImage?) gp_image_new(width: int, height: int);
    private method(GpImage?) gp_image_read(path: string);
    private method(GpImage?) gp_image_read_within(path: string, width: int, height: int);
    private method(GpImage?) gp_image_part(i: GpImage, x: int, y: int, width: int, height: int);
    private method(bool) gp_image_save(i: GpImage, path: string);
    private method gp_image_free(i: GpImage);
    private method(int) gp_image_width(i: GpImage);
    private method(int) gp_image_height(i: GpImage);
    private method(int) gp_image_color(i: GpImage, x: int, y: int);
    private method gp_image_pixels(i: GpImage, to: int[]);
    private method(bool) gp_draw_pixels(c: GpImage, colors: int[], width: int, height: int);
    private method(int) gp_image_real_width(i: GpImage);
    private method(int) gp_image_real_height(i: GpImage);
    private method gp_draw_clear(c: GpImage, color: int);
    private method gp_draw_point(c: GpImage, x: int, y: int, color: int);
    private method gp_draw_box(c: GpImage, x: double, y: double, width: double, height: double, color: int);
    private method gp_draw_round_box(c: GpImage, x: double, y: double, width: double, height: double, radius: double, thickness: double, color: int);
    private method gp_draw_ellipse(c: GpImage, x: double, y: double, rx: double, ry: double, thickness: double, color: int);
    private method gp_draw_line(c: GpImage, x1: double, y1: double, x2: double, y2: double, thickness: double, color: int);
    private method gp_draw_polygon(c: GpImage, points: double[], count: int, thickness: double, color: int);
    private method gp_draw_image(c: GpImage, i: GpImage, x: double, y: double, width: double, height: double, angle: double, isSmooth: bool);
    private method(bool) gp_canvas_text(c: GpImage, x: double, y: double, text: string, size: double, font: string?, color: int);
    private method(double) gp_text_width(text: string, size: double, font: string?);
    private method(double) gp_text_height(size: double, font: string?);
}

extern "engine" {
    private class GpWindow;
    private class GpSound;
    private method(GpWindow?) gp_window_open(canvas: GpImage, title: string);
    private method(double) gp_window_show(w: GpWindow, title: string, isFull: bool);
    private method(bool) gp_window_wait(w: GpWindow, seconds: double);
    private method(bool) gp_window_is_open(w: GpWindow);
    private method gp_window_close(w: GpWindow);
    private method gp_window_free(w: GpWindow);
    private method(bool) gp_window_is_down(w: GpWindow, key: int);
    private method(bool) gp_window_was_pressed(w: GpWindow, key: int);
    private method(string) gp_window_typed(w: GpWindow);
    private method(int) gp_window_mouse_x(w: GpWindow);
    private method(int) gp_window_mouse_y(w: GpWindow);
    private method(double) gp_window_wheel(w: GpWindow);
    private method(bool) gp_window_mouse(w: GpWindow, button: int, what: int);
    private method(int) gp_window_clicks(w: GpWindow);
    private method(string) gp_window_clipboard(w: GpWindow);
    private method gp_window_copy(w: GpWindow, text: string);
    private method(string?) gp_window_choose(w: GpWindow, kind: int, name: string, endings: string, label: string);
    private method(GpSound?) gp_sound_read(path: string);
    private method gp_sound_free(s: GpSound);
    private method gp_sound_play(s: GpSound, volume: double, isLoop: bool);
    private method gp_sound_stop(s: GpSound);
    private method(bool) gp_sound_is_playing(s: GpSound);
}

// Une fenêtre qui ne s'ouvre pas, une image ou un son illisible... « message » en donne la raison.
exception MediaError { message: string; }

// --- Couleurs ---

// Une couleur : Color.Red, ou rgb(120, 190, 255).
enum Color {
    Black, White, Gray, LightGray, DarkGray, Red, DarkRed, Orange, Gold, Yellow, Beige, Brown,
    Green, LightGreen, DarkGreen, Cyan, LightBlue, Blue, DarkBlue, Purple, Magenta, Pink,
    Rgb(red: int, green: int, blue: int, alpha: int)

    // Sa part de rouge, de 0 à 255.
    method(int) red() { return colorCode(this) >> 24; }

    // Sa part de vert, de 0 à 255.
    method(int) green() { return colorCode(this) >> 16 & 0xFF; }

    // Sa part de bleu, de 0 à 255.
    method(int) blue() { return colorCode(this) >> 8 & 0xFF; }

    // Son opacité, de 0 à 255 : 0 pour une couleur invisible.
    method(int) alpha() { return colorCode(this) & 0xFF; }
}

// Une couleur faite de rouge, de vert et de bleu, de 0 à 255.
method(Color) rgb(red: int, green: int, blue: int) { return rgb(red, green, blue, 255); }

// Une couleur de rouge, de vert et de bleu, à moitié transparente si `alpha` vaut 128, et invisible s'il vaut 0.
method(Color) rgb(red: int, green: int, blue: int, alpha: int) {
    return Color.Rgb(colorPart(red), colorPart(green), colorPart(blue), colorPart(alpha));
}

private method(int) colorPart(n: int) { return max(0, min(n, 255)); }

// 0xRRGGBBAA
private method(int) colorCode(color: Color) {
    return match (color) {
        Black => 0x000000FF;
        White => 0xFFFFFFFF;
        Gray => solid(130, 130, 130);
        LightGray => solid(200, 200, 200);
        DarkGray => solid(80, 80, 80);
        Red => solid(230, 41, 55);
        DarkRed => solid(140, 20, 30);
        Orange => solid(255, 161, 0);
        Gold => solid(255, 203, 0);
        Yellow => solid(253, 249, 0);
        Beige => solid(211, 176, 131);
        Brown => solid(127, 86, 59);
        Green => solid(0, 158, 47);
        LightGreen => solid(110, 220, 90);
        DarkGreen => solid(0, 100, 40);
        Cyan => solid(0, 200, 220);
        LightBlue => solid(102, 191, 255);
        Blue => solid(0, 110, 230);
        DarkBlue => solid(0, 60, 150);
        Purple => solid(135, 60, 190);
        Magenta => solid(230, 0, 200);
        Pink => solid(255, 130, 180);
        Rgb(r, g, b, a) => colorPart(r) << 24 | colorPart(g) << 16 | colorPart(b) << 8 | colorPart(a);
    };
}

private method(int) solid(r: int, g: int, b: int) { return r << 24 | g << 16 | b << 8 | 0xFF; }

// --- Images et dessins ---

private method(GpImage) readyImage(raw: GpImage?) {
    if (raw == null) { throw MediaError { message: gp_draw_problem() }; }
    return raw;
}

private method(GpWindow) readyWindow(raw: GpWindow?) {
    if (raw == null) { throw MediaError { message: gp_draw_problem() }; }
    return raw;
}

private method(GpSound) readySound(raw: GpSound?) {
    if (raw == null) { throw MediaError { message: gp_draw_problem() }; }
    return raw;
}

private method needText(good: bool) { if (!good) { throw MediaError { message: gp_draw_problem() }; } }

// Une image lue par loadImage, ou faite par un programme.
class Image {
    protected let raw: GpImage;
    let width: int;                     // sa largeur, en pixels
    let height: int;                    // sa hauteur
    var isSmooth: bool = true;          // adoucie quand on l'agrandit ; false : ses pixels restent des carrés bien nets

    constructor(raw: GpImage) {
        this.raw = raw;
        width = gp_image_width(raw);
        height = gp_image_height(raw);
    }

    // La couleur de ce pixel. En dehors de l'image, une couleur invisible.
    method(Color) colorAt(x: int, y: int) {
        let c = gp_image_color(raw, x, y);
        return Color.Rgb(c >> 24, c >> 16 & 0xFF, c >> 8 & 0xFF, c & 0xFF);
    }

    // Tous ses pixels, ligne après ligne, un nombre chacun : 0xFFE62937, l'opacité, puis le rouge, le vert et le bleu. Bien plus rapide que colorAt.
    method(int[]) pixels() {
        let all: int[] = [];
        gp_image_pixels(raw, all);
        return all;
    }

    // Un morceau de cette image, dans une nouvelle : une case d'une planche de personnages.
    method(Image) part(x: int, y: int, width: int, height: int) {
        let piece = Image(readyImage(gp_image_part(raw, x, y, width, height)));
        piece.isSmooth = isSmooth;
        return piece;
    }

    // Écrit l'image dans un fichier .png.
    method save(path: string) { needText(gp_image_save(raw, path)); }

    destructor() { gp_image_free(raw); }
}

// L'image de ce fichier .png, .jpg...
method(Image) loadImage(path: string) { return Image(readyImage(gp_image_read(path))); }

// La même, réduite au besoin pour tenir dans cette largeur et cette hauteur, sans la déformer : bien moins de mémoire pour une photo.
method(Image) loadImage(path: string, width: int, height: int) { return Image(readyImage(gp_image_read_within(path, width, height))); }

// Une surface où dessiner, sans fenêtre. Elle est d'abord transparente. (0, 0) est le coin en haut à gauche.
class Canvas extends Image {
    var font: string? = null;           // un fichier .ttf ; null : la police habituelle

    // Une surface de cette taille, en pixels.
    constructor(width: int, height: int) { super(readyImage(gp_image_new(width, height))); }

    // Remplit tout de cette couleur.
    method clear(color: Color) { gp_draw_clear(raw, colorCode(color)); }

    // Un seul pixel.
    method point(x: int, y: int, color: Color) { gp_draw_point(raw, x, y, colorCode(color)); }

    // Remplace tout le dessin d'un coup. Il faut un nombre par pixel, ligne après ligne, écrit comme ceux de pixels().
    method setPixels(colors: int[]) { setPixels(colors, width, height); }

    // De même avec une image de cette taille, étirée pour tout remplir.
    method setPixels(colors: int[], width: int, height: int) { needText(gp_draw_pixels(raw, colors, width, height)); }

    // Combien de pixels de l'écran elle occupe en largeur : plus que `width` si l'écran est très fin, ou si l'utilisateur a agrandi la fenêtre.
    method(int) realWidth() { return gp_image_real_width(raw); }

    // Et en hauteur. Une image de cette taille donnée à setPixels est la plus nette possible.
    method(int) realHeight() { return gp_image_real_height(raw); }

    // Un trait, d'un point à l'autre.
    method line(x1: double, y1: double, x2: double, y2: double, thickness: double, color: Color) {
        gp_draw_line(raw, x1, y1, x2, y2, thickness, colorCode(color));
    }

    // Un rectangle plein, dont (x, y) est le coin en haut à gauche.
    method rect(x: double, y: double, width: double, height: double, color: Color) {
        gp_draw_box(raw, x, y, width, height, colorCode(color));
    }

    // Le tour d'un rectangle.
    method rect(x: double, y: double, width: double, height: double, thickness: double, color: Color) {
        gp_draw_round_box(raw, x, y, width, height, 0, thickness, colorCode(color));
    }

    // Un rectangle plein, aux coins ronds.
    method roundRect(x: double, y: double, width: double, height: double, radius: double, color: Color) {
        gp_draw_round_box(raw, x, y, width, height, radius, 0, colorCode(color));
    }

    // Un cercle plein, dont (x, y) est le centre.
    method circle(x: double, y: double, radius: double, color: Color) { gp_draw_ellipse(raw, x, y, radius, radius, 0, colorCode(color)); }

    // Le tour d'un cercle.
    method circle(x: double, y: double, radius: double, thickness: double, color: Color) {
        if (thickness > 0) { gp_draw_ellipse(raw, x, y, radius, radius, thickness, colorCode(color)); }
    }

    // Une ellipse pleine, dont (x, y) est le centre.
    method ellipse(x: double, y: double, radiusX: double, radiusY: double, color: Color) {
        gp_draw_ellipse(raw, x, y, radiusX, radiusY, 0, colorCode(color));
    }

    // La forme pleine qui passe par ces points : [x1, y1, x2, y2, x3, y3...].
    method polygon(points: double[], color: Color) { gp_draw_polygon(raw, points, points.length, 0, colorCode(color)); }

    // Le tour de cette forme.
    method polygon(points: double[], thickness: double, color: Color) {
        if (thickness > 0) { gp_draw_polygon(raw, points, points.length, thickness, colorCode(color)); }
    }

    // Un texte, dont (x, y) est le coin en haut à gauche. Il peut avoir plusieurs lignes.
    method text(x: double, y: double, text: string, size: double, color: Color) {
        needText(gp_canvas_text(raw, x, y, text, size, font, colorCode(color)));
    }

    // La largeur qu'aurait ce texte, pour le centrer par exemple.
    method(double) textWidth(text: string, size: double) {
        let width = gp_text_width(text, size, font);
        needText(width >= 0);
        return width;
    }

    // La hauteur d'une ligne de texte, pour la centrer par exemple.
    method(double) textHeight(size: double) {
        let height = gp_text_height(size, font);
        needText(height >= 0);
        return height;
    }

    // Une image, dont (x, y) est le coin en haut à gauche.
    method image(image: Image, x: double, y: double) { drawImage(image, x, y, image.width, image.height, 0); }

    // Une image à cette taille, dont (x, y) est le coin en haut à gauche.
    method image(image: Image, x: double, y: double, width: double, height: double) { drawImage(image, x, y, width, height, 0); }

    // Une image à cette taille, tournée autour de son centre de cet angle, en degrés, dans le sens d'une montre.
    method image(image: Image, x: double, y: double, width: double, height: double, angle: double) {
        drawImage(image, x, y, width, height, angle);
    }

    private method drawImage(image: Image, x: double, y: double, width: double, height: double, angle: double) {
        gp_draw_image(raw, image.raw, x, y, width, height, angle, image.isSmooth);
    }
}

// --- Fenêtres ---

// Une touche du clavier. Une lettre est celle que montre la touche : Key.Z est bien « Z » sur un clavier français.
enum Key {
    A, B, C, D, E, F, G, H, I, J, K, L, M, N, O, P, Q, R, S, T, U, V, W, X, Y, Z,
    Digit0, Digit1, Digit2, Digit3, Digit4, Digit5, Digit6, Digit7, Digit8, Digit9,
    Left, Right, Up, Down, Space, Enter, Escape, Tab, Backspace, Delete, Insert, Home, End, PageUp, PageDown,
    Shift, Control, Alt, F1, F2, F3, F4, F5, F6, F7, F8, F9, F10, F11, F12
}

// Un bouton de la souris.
enum MouseButton { Left, Middle, Right }

private method(int) keyCode(key: Key) {
    return match (key) {
        A => 97; B => 98; C => 99; D => 100; E => 101; F => 102; G => 103; H => 104; I => 105; J => 106; K => 107; L => 108; M => 109;
        N => 110; O => 111; P => 112; Q => 113; R => 114; S => 115; T => 116; U => 117; V => 118; W => 119; X => 120; Y => 121; Z => 122;
        Digit0 => 48; Digit1 => 49; Digit2 => 50; Digit3 => 51; Digit4 => 52;
        Digit5 => 53; Digit6 => 54; Digit7 => 55; Digit8 => 56; Digit9 => 57;
        Space => 32; Enter => 13; Escape => 27; Tab => 9; Backspace => 8; Delete => 127;
        else => 1 << 30 | specialKey(key);          // les touches sans signe : ce bit, et leur place
    };
}

private method(int) specialKey(key: Key) {
    return match (key) {
        F1 => 58; F2 => 59; F3 => 60; F4 => 61; F5 => 62; F6 => 63; F7 => 64; F8 => 65; F9 => 66; F10 => 67; F11 => 68; F12 => 69;
        Insert => 73; Home => 74; PageUp => 75; End => 77; PageDown => 78; Right => 79; Left => 80; Down => 81; Up => 82;
        Control => 224; Shift => 225; Alt => 226;
        else => 0;
    };
}

private method(int) buttonCode(button: MouseButton) { return match (button) { Left => 1; Middle => 2; Right => 3; }; }

private let REPEATED = 0x20000000;      // un autre bit, voir gp_window_events
private let CONTROL_SIZE = 18.0;        // le texte des boutons et des champs
private let CONTROL_HEIGHT = 36.0;
private let CONTROL_MARGIN = 10.0;
private let LAST = 1000000000;          // la fin d'un texte, quelle que soit sa longueur

// Une fenêtre où dessiner. L'utilisateur peut l'agrandir : le dessin s'agrandit avec elle, sans changer de coordonnées.
class Window extends Canvas {
    private let window: GpWindow;
    var title: string;                  // ce qu'affiche sa barre
    var isFullScreen: bool = false;     // elle occupe tout l'écran
    var elapsed: double = 0;            // secondes depuis l'image d'avant, 0.1 au plus
    var mouseX: int = -1;               // où est la souris, à partir du bord gauche du dessin
    var mouseY: int = -1;               // et à partir du haut
    var wheel: double = 0;              // crans de la molette depuis l'image d'avant, négatifs vers le bas
    var typed: string = "";             // texte tapé depuis l'image d'avant, accents compris

    private var hasFocus: bool = false; // un champ reçoit le texte : celui qui est en (focusX, focusY)
    private var focusX: double = 0;
    private var focusY: double = 0;
    private var caret: int = 0;         // la place du curseur dans son texte
    private var anchor: int = 0;        // l'autre bout de ce qui y est choisi ; la même place s'il n'y a rien
    private var isDragging: bool = false;   // la souris, bouton enfoncé, y choisit du texte
    private var first: int = 0;         // le premier caractère montré, quand il est trop long pour le champ
    private var passes: bool = false;   // Tab : le prochain champ prend la suite
    private var isShown: bool = false;  // ce champ est dans l'image que l'on dessine
    private var isAsked: bool = false;  // focusField vient de le choisir : le clic de cette image ne le lui reprend pas
    private var hasPrevious: bool = false;  // un autre champ est déjà dessiné dans cette image, en (previousX, previousY)
    private var previousX: double = 0;
    private var previousY: double = 0;
    private var pressX: int = -1;       // là où le bouton de la souris s'est enfoncé
    private var pressY: int = -1;

    // Ouvre une fenêtre à ce nom, où dessiner sur cette largeur et cette hauteur.
    constructor(title: string, width: int, height: int) {
        super(width, height);
        this.title = title;
        window = readyWindow(gp_window_open(raw, title));
        clear(Color.White);
    }

    // Faux dès que l'utilisateur la ferme, ou après close().
    method(bool) isOpen() { return gp_window_is_open(window); }

    // La ferme, comme le ferait l'utilisateur.
    method close() { gp_window_close(window); }

    // Montre ce qui vient d'être dessiné, et attend le moment de l'image suivante : il y en a 60 par seconde.
    method show() {
        elapsed = gp_window_show(window, title, isFullScreen);
        readInputs();
        hasFocus = hasFocus && isShown;     // un champ qui n'est plus dessiné ne reçoit plus rien
        isShown = false;
        isAsked = false;
        hasPrevious = false;
    }

    // Après show() : dort tant que l'utilisateur ne touche à rien, au plus `seconds`. Pour une application qui ne bouge pas toute seule.
    method waitForInput(seconds: double) { if (gp_window_wait(window, seconds)) { readInputs(); } }

    private method readInputs() {
        mouseX = gp_window_mouse_x(window);
        mouseY = gp_window_mouse_y(window);
        wheel = gp_window_wheel(window);
        typed = gp_window_typed(window);
        if (wasClicked()) { pressX = mouseX; pressY = mouseY; }
    }

    // La touche est-elle enfoncée ?
    method(bool) isDown(key: Key) { return gp_window_is_down(window, keyCode(key)); }

    // Une touche vient-elle d'être enfoncée ? Vrai pendant une seule image, même si on la garde enfoncée.
    method(bool) wasPressed(key: Key) { return gp_window_was_pressed(window, keyCode(key)); }

    // Comme wasPressed, et encore vrai de temps en temps si la touche reste enfoncée : pour avancer dans une liste.
    method(bool) wasTyped(key: Key) { return wasPressed(key) || gp_window_was_pressed(window, keyCode(key) | REPEATED); }

    // Le bouton gauche de la souris est-il enfoncé ?
    method(bool) isMouseDown() { return isMouseDown(MouseButton.Left); }

    // De même, pour ce bouton.
    method(bool) isMouseDown(button: MouseButton) { return gp_window_mouse(window, buttonCode(button), 0); }

    // Le bouton gauche vient-il d'être enfoncé ?
    method(bool) wasClicked() { return wasClicked(MouseButton.Left); }

    // De même, pour ce bouton.
    method(bool) wasClicked(button: MouseButton) { return gp_window_mouse(window, buttonCode(button), 1); }

    // Le bouton gauche vient-il d'être relâché ?
    method(bool) wasReleased() { return wasReleased(MouseButton.Left); }

    // De même, pour ce bouton.
    method(bool) wasReleased(button: MouseButton) { return gp_window_mouse(window, buttonCode(button), 2); }

    // --- Boutons et champs de texte ---

    // Dessine un bouton à la taille de son texte ; vrai quand on vient de cliquer dessus.
    method(bool) button(x: double, y: double, label: string) {
        return button(x, y, textWidth(label, CONTROL_SIZE) + 3 * CONTROL_MARGIN, CONTROL_HEIGHT, label);
    }

    // Un bouton de cette taille. Un texte trop large s'y écrit plus petit.
    method(bool) button(x: double, y: double, width: double, height: double, label: string) {
        let isOver = isInside(mouseX, mouseY, x, y, width, height);
        let isHeld = isInside(pressX, pressY, x, y, width, height);
        roundRect(x, y, width, height, 6, rgb(150, 155, 165));
        roundRect(x + 1, y + 1, width - 2, height - 2, 5, if (isOver && isHeld && isMouseDown()) rgb(200, 208, 222)
            else if (isOver) rgb(246, 248, 252) else rgb(232, 235, 241));
        let size = CONTROL_SIZE * min(1, max(0, width - CONTROL_MARGIN) / max(1, textWidth(label, CONTROL_SIZE)));
        text(x + (width - textWidth(label, size)) / 2, y + (height - textHeight(size)) / 2, label, size, rgb(30, 35, 45));
        return isOver && isHeld && wasReleased();
    }

    // Dessine un champ de texte ; donne son nouveau contenu : nom = w.field(20, 60, 200, nom);
    method(string) field(x: double, y: double, width: double, value: string) {
        let room = width - 2 * CONTROL_MARGIN;
        var isMine = hasFocus && focusX == x && focusY == y;
        if (passes) {
            isMine = true;
            passes = false;
            focus(x, y, value.length);
        } else if (wasClicked() && !isAsked) {
            if (isInside(mouseX, mouseY, x, y, width, CONTROL_HEIGHT)) {
                first = if (isMine) min(first, value.length) else 0;
                let from = if (isMine && isDown(Key.Shift)) anchor else -1;
                focus(x, y, first + placeOf(value.substring(first), mouseX - x - CONTROL_MARGIN));
                choose(value, from);
                isMine = true;
            } else if (isMine) {
                hasFocus = false;
                isMine = false;
            }
        } else if (isMine && isDragging && isMouseDown()) {
            drag(value, mouseX - x - CONTROL_MARGIN, room);
        } else if (isMine && wasPressed(Key.Tab) && (hasPrevious || !isDown(Key.Shift))) {
            hasFocus = false;
            isMine = false;
            if (isDown(Key.Shift)) { focus(previousX, previousY, LAST); } else { passes = true; }
        }
        if (isMine) { isShown = true; }
        hasPrevious = true;
        previousX = x;
        previousY = y;
        let result = if (isMine) edited(value) else value;
        showField(x, y, width, room, result, isMine);
        return result;
    }

    // Choisit le champ dessiné à cette place, comme le ferait un clic, avec le curseur à la fin de son texte.
    method focusField(x: double, y: double) {
        focus(x, y, LAST);
        passes = false;
        isAsked = true;
    }

    // Un champ reçoit-il ce que l'on tape ? Une touche ne devrait alors rien commander d'autre.
    method(bool) isTyping() { return hasFocus; }

    private method focus(x: double, y: double, place: int) {
        hasFocus = true;
        isShown = true;
        focusX = x;
        focusY = y;
        caret = place;
        anchor = place;
        isDragging = false;
    }

    // Après un clic dans le champ. Deux clics de suite choisissent un mot, trois tout le texte. `from` : ce que Maj prolonge, ou -1.
    private method choose(value: string, from: int) {
        let clicks = gp_window_clicks(window);
        if (clicks > 2) {
            anchor = 0;
            caret = value.length;
        } else if (clicks == 2) {
            while (anchor > 0 && value[anchor - 1] != ' ') { anchor--; }
            while (caret < value.length && value[caret] != ' ') { caret++; }
        } else {
            if (from >= 0) { anchor = min(from, value.length); }
            isDragging = true;
        }
    }

    // Le curseur suit la souris, à cette distance du début du champ ; plus loin que ses bords, le texte défile.
    private method drag(value: string, distance: double, room: double) {
        first = min(first, value.length);
        let rest = value.substring(first);
        caret = if (distance < 0) max(0, first - 1) else if (distance > room) min(value.length, first + fitting(rest, room) + 1)
            else first + placeOf(rest, distance);
    }

    // Déplace le curseur. Avec Maj, choisit le texte qu'il parcourt.
    private method moveTo(place: int) {
        caret = place;
        if (!isDown(Key.Shift)) { anchor = place; }
    }

    // Le début du mot avant cette place, et la fin de celui d'après.
    private method(int) wordStart(value: string, place: int) {
        var i = place;
        while (i > 0 && value[i - 1] == ' ') { i--; }
        while (i > 0 && value[i - 1] != ' ') { i--; }
        return i;
    }

    private method(int) wordEnd(value: string, place: int) {
        var i = place;
        while (i < value.length && value[i] == ' ') { i++; }
        while (i < value.length && value[i] != ' ') { i++; }
        return i;
    }

    // Ce que devient ce texte après les touches qui viennent d'être frappées.
    private method(string) edited(value: string) {
        let isControl = isDown(Key.Control);
        caret = min(caret, value.length);
        anchor = min(anchor, value.length);
        let leaves = caret != anchor && !isDown(Key.Shift);     // sans Maj, une flèche va au bord de ce qui était choisi
        if (wasTyped(Key.Left)) { moveTo(if (isControl) wordStart(value, caret) else if (leaves) min(caret, anchor) else max(0, caret - 1)); }
        if (wasTyped(Key.Right)) {
            moveTo(if (isControl) wordEnd(value, caret) else if (leaves) max(caret, anchor) else min(value.length, caret + 1));
        }
        if (wasPressed(Key.Home)) { moveTo(0); }
        if (wasPressed(Key.End)) { moveTo(value.length); }
        if (isControl && wasPressed(Key.A)) { anchor = 0; caret = value.length; }

        let isCut = isControl && wasPressed(Key.X);
        let chosen = value.substring(min(caret, anchor), max(caret, anchor));
        if (chosen != "" && (isCut || isControl && wasPressed(Key.C))) { gp_window_copy(window, chosen); }
        let isBack = wasTyped(Key.Backspace);
        let isErasing = isBack || wasTyped(Key.Delete);
        if (isErasing && caret == anchor) {     // rien n'est choisi : un seul caractère, ou un mot avec Ctrl
            anchor = if (isBack) (if (isControl) wordStart(value, caret) else max(0, caret - 1))
                else if (isControl) wordEnd(value, caret) else min(value.length, caret + 1);
        }
        let isPasted = isControl && wasPressed(Key.V);
        let added = typed + (if (isPasted) gp_window_clipboard(window).replace("\r", "").replace("\n", " ") else "");
        if (!isErasing && !isCut && added == "") { return value; }
        let start = min(caret, anchor);
        let result = value.substring(0, start) + added + value.substring(max(caret, anchor));
        caret = start + added.length;
        anchor = caret;
        return result;
    }

    private method showField(x: double, y: double, width: double, room: double, value: string, isMine: bool) {
        roundRect(x, y, width, CONTROL_HEIGHT, 4, if (isMine) rgb(50, 120, 230) else rgb(150, 155, 165));
        let edge = if (isMine) 2 else 1;
        roundRect(x + edge, y + edge, width - 2 * edge, CONTROL_HEIGHT - 2 * edge, 4 - edge, Color.White);
        if (isMine) { scroll(value, room); }
        let start = if (isMine) first else 0;
        let rest = value.substring(start);
        let top = y + (CONTROL_HEIGHT - textHeight(CONTROL_SIZE)) / 2;
        let count = fitting(rest, room);
        if (isMine && caret != anchor) {        // ce qui est choisi, sur un fond bleu
            let from = max(0, min(caret, anchor) - start);
            let to = min(count, max(caret, anchor) - start);
            let left = textWidth(rest.substring(0, from), CONTROL_SIZE);
            rect(x + CONTROL_MARGIN + left, y + 6, textWidth(rest.substring(0, to), CONTROL_SIZE) - left, CONTROL_HEIGHT - 12, rgb(180, 210, 252));
        }
        text(x + CONTROL_MARGIN, top, rest.substring(0, count), CONTROL_SIZE, rgb(30, 35, 45));
        let time = clock();
        if (isMine && time - floor(time) < 0.6) {   // il clignote
            let at = x + CONTROL_MARGIN + textWidth(value.substring(start, caret), CONTROL_SIZE);
            line(at, y + 8, at, y + CONTROL_HEIGHT - 8, 1, rgb(30, 35, 45));
        }
    }

    // Garde le curseur visible, en bougeant le texte aussi peu que possible, et sans laisser de place vide à la fin.
    private method scroll(value: string, room: double) {
        first = max(startFor(value, caret, room), min(first, min(caret, startFor(value, value.length, room))));
    }

    // Le premier caractère à montrer pour que tout tienne jusqu'à celui-ci.
    private method(int) startFor(value: string, last: int, room: double) {
        var start = 0;
        var end = last;
        while (start < end) {       // la moitié à chaque fois : le texte peut être long
            let middle = (start + end) / 2;
            if (textWidth(value.substring(middle, last), CONTROL_SIZE) > room) { start = middle + 1; } else { end = middle; }
        }
        return start;
    }

    // Combien de caractères tiennent dans cette largeur.
    private method(int) fitting(value: string, room: double) {
        var count = 0;
        var end = value.length;
        while (count < end) {
            let middle = (count + end + 1) / 2;
            if (textWidth(value.substring(0, middle), CONTROL_SIZE) > room + 1) { end = middle - 1; } else { count = middle; }
        }
        return count;
    }

    // Entre quels caractères se trouve cette distance.
    private method(int) placeOf(value: string, distance: double) {
        var before = 0.0;
        for (let i in 1..value.length) {
            let after = textWidth(value.substring(0, i), CONTROL_SIZE);
            if (distance < (before + after) / 2) { return i - 1; }
            before = after;
        }
        return value.length;
    }

    // --- Choisir un fichier ---
    // Le système ouvre sa propre fenêtre. Le programme attend la réponse : le chemin choisi, ou null si l'utilisateur y renonce.

    // Demande à l'utilisateur un fichier qui existe ; null s'il y renonce.
    method(string?) chooseFile() { return chosen(0, "", []); }

    // De même, parmi ceux qui finissent ainsi : w.chooseFile(["json", "csv"]).
    method(string?) chooseFile(endings: string[]) { return chosen(0, "", endings); }

    // Demande où enregistrer un fichier ; null si l'utilisateur y renonce. `name` : le nom proposé, ou un chemin entier. Le système demande avant d'en remplacer un.
    method(string?) chooseNewFile(name: string) { return chosen(1, name, []); }

    // Demande un dossier ; null si l'utilisateur y renonce.
    method(string?) chooseFolder() { return chosen(2, "", []); }

    private method(string?) chosen(kind: int, name: string, endings: string[]) {
        let kinds = endings.map(e => if (e.startsWith(".")) e.substring(1) else e);
        let path = gp_window_choose(window, kind, name, kinds.join(";"), kinds.map(e => ".${e}").join(", "));
        if (path == null) { throw MediaError { message: gp_draw_problem() }; }
        readInputs();
        return if (path == "") null else path;
    }

    destructor() { gp_window_free(window); }
}

private method(bool) isInside(px: double, py: double, x: double, y: double, width: double, height: double) {
    return px >= x && px < x + width && py >= y && py < y + height;
}

// --- Sons ---

// Un son lu par loadSound.
class Sound {
    private let raw: GpSound;
    var volume: double = 1;             // pour les prochains play() et loop() : 0 pour le silence, 1 pour le son tel quel

    constructor(raw: GpSound) { this.raw = raw; }

    // Le fait entendre, sans attendre la fin. Le même son peut se superposer à lui-même.
    method play() { gp_sound_play(raw, volume, false); }

    // Le répète jusqu'à stop().
    method loop() { gp_sound_play(raw, volume, true); }

    // Le fait taire.
    method stop() { gp_sound_stop(raw); }

    // L'entend-on encore ?
    method(bool) isPlaying() { return gp_sound_is_playing(raw); }

    // Attend que play() ait fini, dans un programme qui n'a pas de fenêtre.
    method wait() {
        while (isPlaying()) { sleep(0.01); }
        sleep(0.1);     // la carte son n'a pas encore fini ce qu'elle a déjà reçu
    }

    destructor() { gp_sound_free(raw); }
}

// Le son de ce fichier .wav.
method(Sound) loadSound(path: string) { return Sound(readySound(gp_sound_read(path))); }
