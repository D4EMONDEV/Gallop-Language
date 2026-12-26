// --- Sons -----------------------------------------------------------------------------------------------------
// linux/sounds.gp les fait jouer par SDL, windows/sounds.gp directement par Windows.
// La carte son sert à toutes les tâches : on n'y touche qu'en tenant le verrou SECRETS.

private let OWNERS = 0;                     // les objets Gallop qui le désignent
private let USES = 8;                       // eux, et chaque lecture en cours
private let SOUND_KIND = 16;                // la forme de ses octets, comme le système la veut : 16 octets
private let SOUND_DATA = 32;
private let SOUND_BYTES = 40;
private let SOUND_SIZE = 48;

private let PLAY_STREAM = 0;                // une lecture en cours : ce que le système en retient
private let PLAYED = 8;
private let IS_LOOP = 16;
private let NEXT_PLAY = 24;
private let PLAY_SIZE = 32;

private method forgetSound(s: int) {
    poke(s + USES, peek(s + USES) - 1);
    if (peek(s + USES) > 0) { return; }
    dropSoundData(s);
    give(s, SOUND_SIZE);
}

// Oublie les lectures finies, et celles de `stopped`.
private method sweepSounds(stopped: int, onlyLoops: bool) {
    var before = 0;
    var play = Shared.plays;
    while (play != 0) {
        let next = peek(play + NEXT_PLAY);
        let isLoop = peek(play + IS_LOOP) != 0;
        let isStopped = peek(play + PLAYED) == stopped && (isLoop || !onlyLoops);
        if (!isStopped && (isLoop || !isPlayOver(play))) { before = play; play = next; continue; }
        if (before == 0) { Shared.plays = next; } else { poke(before + NEXT_PLAY, next); }
        endPlay(play);
        forgetSound(peek(play + PLAYED));
        give(play, PLAY_SIZE);
        play = next;
    }
}

private method(int) soundRead(path: int) {
    if (!prepareSounds()) { return 0; }
    let file = openToRead(path);
    if (file < 0) { return drawFail("impossible de lire le son « ${sharedText(path)} » : ${whyUnread(file)}"); }
    closeFile(file);
    let s = newBlock(SOUND_SIZE);
    if (let why = readSoundData(path, s)) {
        dropSoundData(s);
        give(s, SOUND_SIZE);
        return drawFail("« ${sharedText(path)} » n'est pas un son .wav : ${why}");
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

private method soundPlay(s: int, volume: double, isLoop: bool) {
    lock(SECRETS);
    startSound(s, volume, isLoop);
    unlock(SECRETS);
}
private method startSound(s: int, volume: double, isLoop: bool) {
    sweepSounds(if (isLoop) s else 0, true);
    if (Shared.isSilent) { return; }
    let play = newBlock(PLAY_SIZE);
    poke(play + PLAYED, s);
    poke(play + IS_LOOP, if (isLoop) 1 else 0);
    if (let why = startPlay(play, min(max(volume, 0.0), 10.0))) {       // un jeu reste jouable sans le son
        eprintln("pas de son : ${why}");
        Shared.isSilent = true;
        give(play, PLAY_SIZE);
        return;
    }
    poke(play + NEXT_PLAY, Shared.plays);
    Shared.plays = play;
    poke(s + USES, peek(s + USES) + 1);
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
