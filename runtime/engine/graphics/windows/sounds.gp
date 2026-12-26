// --- Sons, sous Windows ---------------------------------------------------------------------------------------
// Chaque lecture a sa propre sortie, et Windows les mélange. En ouvrir une prend du temps : celles qui ont fini servent aux suivantes.

private let PLAYER = 0;                     // une sortie de Windows
private let ABOUT_PART = 8;                 // ce qu'on lui a donné à jouer : WAVEHDR, 48 octets
private let OWN_COPY = 56;                  // des octets à elle, quand le volume a changé, et leur nombre
private let OUTPUT_KIND = 72;               // le nombre de voix et de mesures par seconde
private let NEXT_OUTPUT = 80;
private let PLAY_START = 88;                // l'heure du début de cette lecture
private let OUTPUT_SIZE = 96;
private let IS_PLAYED = 1;                    // ce que Windows note dans WAVEHDR
private let KEPT_OUTPUTS = 8;

private method(bool) prepareSounds() { return true; }

// Lit ce fichier .wav, dont on fait des nombres de 16 bits, d'une ou deux voix. Renvoie pourquoi il ne convient pas, ou null.
private method(string?) readSoundData(path: int, s: int) {
    let file = newBlock(16);
    if (loadFile(path, file) != 0) { give(file, 16); return "ce n'est pas un fichier"; }
    let why = readWave(peek(file), peek(file + 8), s);
    if (peek(file + 8) > 0) { give(peek(file), peek(file + 8)); }
    give(file, 16);
    return why;
}

private method(string?) readWave(at: int, size: int, s: int) {
    if (size < 12 || peek4(at) != 0x46464952 || peek4(at + 8) != 0x45564157) { return "il ne commence pas comme il faut"; }
    var form = 0;                           // la forme des nombres, puis les nombres
    var data = 0;
    var count = 0;
    var place = 12;
    while (place + 8 <= size && data == 0) {
        let length = min(peek4(at + place + 4), size - place - 8);
        if (peek4(at + place) == 0x20746D66 && length >= 16) { form = at + place + 8; }
        if (peek4(at + place) == 0x61746164) { data = at + place + 8; count = length; }
        place += 8 + length + length % 2;
    }
    if (form == 0 || data == 0) { return "il est incomplet"; }
    let voices = peek2(form + 2);
    let rate = peek4(form + 4);
    let bits = peek2(form + 14);
    let sort = if (peek2(form) == 0xFFFE && form + 26 <= at + size) peek2(form + 24) else peek2(form);
    let isKnown = sort == 1 && (bits == 8 || bits == 16 || bits == 24 || bits == 32) || sort == 3 && (bits == 32 || bits == 64);
    if (!isKnown || voices < 1 || voices > 32 || rate < 1000 || rate > 400000) { return "cette sorte de .wav n'est pas connue"; }
    let step = voices * bits / 8;
    let steps = count / step;
    let kept = min(voices, 2);
    if (steps > 1 << 29) { return "il est trop long"; }
    let to = take(max(steps * kept * 2, 8));
    for (let i in 0..<steps) {
        for (let v in 0..<kept) {
            let from = data + i * step + v * bits / 8;
            poke2(to + (i * kept + v) * 2, if (sort == 3) loudness(if (bits == 32) shortRealOf(peek4(from)) else realOf(peek(from)))
                else match (bits) { 8 => (peek1(from) - 128) << 8; 16 => peek2(from); 24 => peek2(from + 1); else => peek2(from + 2); });
        }
    }
    poke4(s + SOUND_KIND, kept);
    poke4(s + SOUND_KIND + 4, rate);
    poke(s + SOUND_DATA, to);
    poke(s + SOUND_BYTES, steps * kept * 2);
    // Une sortie déjà ouverte : le premier bruit d'un jeu ne se fait pas attendre.
    lock(SECRETS);
    let o = if (Shared.isSilent) 0 else outputFor(peek(s + SOUND_KIND));
    if (o != 0) { keepOutput(o); }
    unlock(SECRETS);
    return null;
}
private method(int) loudness(x: double) { return if (x >= 1.0) 32767 else if (x > -1.0) int(x * 32767.0) else -32768; }       // ni ce qui n'est pas un nombre

private method dropSoundData(s: int) { if (peek(s + SOUND_DATA) != 0) { give(peek(s + SOUND_DATA), max(peek(s + SOUND_BYTES), 8)); } }

// Une sortie pour cette sorte de son, neuve ou qui a déjà servi. 0 si Windows n'en a pas ; la raison est alors dans room().
private method(int) outputFor(kind: int) {
    var before = 0;
    var o = Shared.audio;
    while (o != 0) {
        if (peek(o + OUTPUT_KIND) == kind) {
            if (before == 0) { Shared.audio = peek(o + NEXT_OUTPUT); } else { poke(before + NEXT_OUTPUT, peek(o + NEXT_OUTPUT)); }
            return o;
        }
        before = o;
        o = peek(o + NEXT_OUTPUT);
    }
    let voices = kind & 0xFFFFFFFF;
    let rate = kind >>> 32;
    let form = newBlock(24);
    poke2(form, 1);
    poke2(form + 2, voices);
    poke4(form + 4, rate);
    poke4(form + 8, rate * voices * 2);
    poke2(form + 12, voices * 2);
    poke2(form + 14, 16);
    let place = room() + SCRATCH;
    poke(place, 0);
    let error = askShort("winmm.waveOutOpen", [place, 0xFFFFFFFF, form, 0, 0, 0]);
    let handle = peek(place);
    give(form, 24);
    poke(place, error);
    if (error != 0) { return 0; }
    o = newBlock(OUTPUT_SIZE);
    poke(o + PLAYER, handle);
    poke(o + OUTPUT_KIND, kind);
    return o;
}

// Renvoie ce qui empêche de jouer, ou null.
private method(string?) startPlay(play: int, volume: double) {
    let s = peek(play + PLAYED);
    let o = outputFor(peek(s + SOUND_KIND));
    if (o == 0) {
        let error = peek(room() + SCRATCH);
        return if (error == 2 || error == 6) "cet ordinateur n'a pas de sortie de son" else "erreur ${error} de Windows";
    }
    let size = peek(s + SOUND_BYTES);
    var data = peek(s + SOUND_DATA);
    if (volume != 1.0 && size > 0) {
        let own = take(size);
        for (let i in 0..<size / 2) { poke2(own + i * 2, int(min(max(double(peek2(data + i * 2) << 48 >> 48) * volume, -32768.0), 32767.0))); }
        poke(o + OWN_COPY, own);
        poke(o + OWN_COPY + 8, size);
        data = own;
    }
    let part = o + ABOUT_PART;
    fillBytes(part, 0, 48);
    poke(part, data);
    poke4(part + 8, size);
    poke(play + PLAY_STREAM, o);
    if (size == 0) { poke4(part + 24, IS_PLAYED); return null; }
    askShort("winmm.waveOutPrepareHeader", [peek(o + PLAYER), part, 48]);
    if (peek(play + IS_LOOP) != 0) {
        poke4(part + 24, peek4(part + 24) | 12);
        poke4(part + 28, 0xFFFFFFFF);
    }
    askShort("winmm.waveOutWrite", [peek(o + PLAYER), part, 48]);
    poke(o + PLAY_START, bitsOf(seconds()));
    return null;
}

// Windows dit avoir fini dès qu'il a pris les derniers octets, un peu avant qu'on ne les entende : il faut aussi que le temps soit passé, et que
// la sortie en soit à la fin. Une sortie débranchée en chemin ne finirait jamais.
private method(bool) isPlayOver(play: int) {
    let o = peek(play + PLAY_STREAM);
    let steps = peek4(o + ABOUT_PART + 8) / (peek4(o + OUTPUT_KIND) * 2);
    if (steps == 0) { return true; }
    let late = seconds() - realOf(peek(o + PLAY_START)) - double(steps) / double(peek(o + OUTPUT_KIND) >>> 32);
    if (late < 0.0) { return false; }
    let place = room() + SCRATCH;
    poke4(place, 2);                        // en nombre de mesures
    let isAtEnd = askShort("winmm.waveOutGetPosition", [peek(o + PLAYER), place, 12]) != 0 || peek4(place) != 2 || peek4(place + 4) >= steps || late > 0.5;
    return isAtEnd && peekFresh(o + ABOUT_PART + 24) & IS_PLAYED != 0 || late > 3.0;
}

private method endPlay(play: int) {
    let o = peek(play + PLAY_STREAM);
    askShort("winmm.waveOutReset", [peek(o + PLAYER)]);
    if (peek4(o + ABOUT_PART + 8) > 0) { askShort("winmm.waveOutUnprepareHeader", [peek(o + PLAYER), o + ABOUT_PART, 48]); }
    if (peek(o + OWN_COPY) != 0) { give(peek(o + OWN_COPY), peek(o + OWN_COPY + 8)); }
    poke(o + OWN_COPY, 0);
    keepOutput(o);
}

private method keepOutput(o: int) {
    var count = 0;
    var other = Shared.audio;
    while (other != 0) { count++; other = peek(other + NEXT_OUTPUT); }
    if (count < KEPT_OUTPUTS) {
        poke(o + NEXT_OUTPUT, Shared.audio);
        Shared.audio = o;
        return;
    }
    askShort("winmm.waveOutClose", [peek(o + PLAYER)]);
    give(o, OUTPUT_SIZE);
}
