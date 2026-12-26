// Joue le rôle de l'utilisateur : ajoute des événements à ceux que SDL a reçus. tests/fenetre.py s'en sert sans écran.
extern "libSDL3.so.0" {
    private class Fenetre;
    private class Surface;
    private method(Fenetre?) SDL_GetWindowFromID(id: uint32);
    private method(bool) SDL_PushEvent(e: uint8[]);
    private method(bool) SDL_SetWindowSize(w: Fenetre, largeur: int32, hauteur: int32);
    private method(bool) SDL_SyncWindow(w: Fenetre);
    private method(string) SDL_GetWindowTitle(w: Fenetre);
    private method(int64) SDL_GetWindowFlags(w: Fenetre);
    private method(Surface) SDL_GetWindowSurface(w: Fenetre);
    private method(bool) SDL_ReadSurfacePixel(s: Surface, x: int32, y: int32, r: uint8[], g: uint8[], b: uint8[], a: uint8[]);
    private method(string) SDL_GetClipboardText();
    private method(bool) SDL_SetClipboardText(texte: string);
}
extern "libc.so.6" {
    private method(int64) strdup(texte: string);        // SDL ne copie pas le texte : il doit rester là
}

private method(int) numero(rang: int) {                 // la dernière ouverte a le plus grand
    var reste = rang;
    var trouve = 0;
    for (let id in 1..<1000) {
        if (SDL_GetWindowFromID(id) == null) { continue; }
        if (reste == 0) { trouve = id; }
        reste--;
    }
    return trouve;
}
private method(Fenetre) fenetre(rang: int) { return SDL_GetWindowFromID(numero(rang))!; }

// Un événement : son type, 12 octets que Gallop ne lit pas, sa fenêtre, puis ce qui dépend de sa sorte.
private method pousse(rang: int, type: int, suite: int[]) {
    let e: int[] = [];
    e.pushLittleInt(type, 4);
    e.pushAll([0; 12].copy());
    e.pushLittleInt(numero(rang), 4);
    e.pushAll([0; 4].copy());
    e.pushAll(suite);
    while (e.length < 256) { e.push(0); }
    SDL_PushEvent(e);
}
private method(int[]) place(avant: int[], x: double, y: double) {
    avant.pushLittleDouble(x, 4);
    avant.pushLittleDouble(y, 4);
    return avant;
}

method pousse_touche(rang: int, touche: int, enfonce: bool, repete: bool) {
    let suite: int[] = [0; 4].copy();
    suite.pushLittleInt(touche, 4);
    suite.pushAll([0, 0, 0, 0, if (enfonce) 1 else 0, if (repete) 1 else 0]);
    pousse(rang, if (enfonce) 0x300 else 0x301, suite);
}
method pousse_texte(rang: int, texte: string) {
    let suite: int[] = [];
    suite.pushLittleInt(strdup(texte), 8);
    pousse(rang, 0x303, suite);
}
method pousse_souris(rang: int, x: double, y: double) { pousse(rang, 0x400, place([0, 0, 0, 0], x, y)); }
method pousse_bouton(rang: int, bouton: int, enfonce: bool, x: double, y: double) {
    pousse(rang, if (enfonce) 0x401 else 0x402, place([bouton, if (enfonce) 1 else 0, 0, 0], x, y));
}
// Le énième clic de suite au même endroit.
method pousse_clic(rang: int, nombre: int, x: double, y: double) {
    pousse(rang, 0x401, place([1, 1, nombre, 0], x, y));
    pousse(rang, 0x402, place([1, 0, nombre, 0], x, y));
}
method pousse_molette(rang: int, y: double) { pousse(rang, 0x403, place([], 0, y)); }
method pousse_autre(rang: int, type: int) { pousse(rang, type, []); }

method change_taille(rang: int, largeur: int, hauteur: int) {
    SDL_SetWindowSize(fenetre(rang), largeur, hauteur);
    SDL_SyncWindow(fenetre(rang));
}
method(string) titre(rang: int) { return SDL_GetWindowTitle(fenetre(rang)); }
method(bool) est_plein(rang: int) { return SDL_GetWindowFlags(fenetre(rang)) & 1 != 0; }

// Ce que montre la fenêtre à cet endroit : 0xRRGGBB.
method(int) ecran(rang: int, x: int, y: int) {
    let r = [0]; let g = [0]; let b = [0]; let a = [0];
    SDL_ReadSurfacePixel(SDL_GetWindowSurface(fenetre(rang)), x, y, r, g, b, a);
    return r[0] << 16 | g[0] << 8 | b[0];
}

method(string) copie() { return SDL_GetClipboardText(); }
method colle(texte: string) { SDL_SetClipboardText(texte); }

method frappe(touche: int) { pousse_touche(0, touche, true, false); pousse_touche(0, touche, false, false); }
method clique(x: double, y: double) { pousse_bouton(0, 1, true, x, y); pousse_bouton(0, 1, false, x, y); }
