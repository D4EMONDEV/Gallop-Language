// --- Sons, sous Linux -----------------------------------------------------------------------------------------

private method(bool) prepareSounds() { return loadSdl(); }

// Lit ce fichier .wav. Renvoie pourquoi il ne convient pas, ou null.
private method(string?) readSoundData(path: int, s: int) {
    let isRead = sdlTrue(SDL_WAV, path + TEXT, s + SOUND_KIND, s + SOUND_DATA, s + SOUND_BYTES) && peek4(s + SOUND_BYTES) < 1 << 31;
    return if (isRead) null else sdlError(150);
}
private method dropSoundData(s: int) { sdl(SDL_FREE, peek(s + SOUND_DATA), 0, 0, 0); }

// SDL redemande de quoi jouer, depuis un fil à elle : rien ici ne doit toucher à la mémoire de Gallop.
private method soundAgain(s: int, stream: int, more: int, total: int) {
    let size = peek(s + SOUND_BYTES);
    var left = more << 32 >> 32;
    while (left > 0 && size > 0) {
        sdl(SDL_FEED_STREAM, stream, peek(s + SOUND_DATA), size, 0);
        left -= size;
    }
}

// Renvoie ce qui empêche de jouer, ou null.
private method(string?) startPlay(play: int, volume: double) {
    let s = peek(play + PLAYED);
    if (Shared.audio == 0 && sdlTrue(SDL_START, 0x10, 0, 0, 0)) { Shared.audio = sdl(SDL_AUDIO, 0xFFFFFFFF, 0, 0, 0) & 0xFFFFFFFF; }
    if (Shared.audio == 0) { return sdlError(300); }
    let stream = sdl(SDL_STREAM, s + SOUND_KIND, s + SOUND_KIND, 0, 0);
    if (stream == 0) { panic(TOO_BIG, null); }
    poke(play + PLAY_STREAM, stream);
    callReal(peek(Shared.sdl + SDL_VOLUME * 8), stream, volume);
    if (peek(play + IS_LOOP) != 0) { sdl(SDL_WHEN_HUNGRY, stream, codeOf("soundAgain"), s, 0); }
    else {
        sdl(SDL_FEED_STREAM, stream, peek(s + SOUND_DATA), peek(s + SOUND_BYTES), 0);
        sdl(SDL_FLUSH_STREAM, stream, 0, 0, 0);
    }
    sdl(SDL_BIND_STREAM, Shared.audio, stream, 0, 0);
    return null;
}
private method(bool) isPlayOver(play: int) { return sdl(SDL_LEFT_IN_STREAM, peek(play + PLAY_STREAM), 0, 0, 0) << 32 <= 0; }
private method endPlay(play: int) { sdl(SDL_END_STREAM, peek(play + PLAY_STREAM), 0, 0, 0); }
