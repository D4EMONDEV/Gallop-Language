// --- JSON --------------------------------------------------------------------------------------------
// Le compilateur écrit une fonction par type à lire ou à écrire : voir compiler/m_json.gp. Elles s'appellent les unes les autres, et se
// servent de celles-ci. La première erreur arrête tout : FAILED vaut alors 1, et TROUBLE dit pourquoi.
//
// Une lecture, dont l'état est l'adresse `r`, retient le texte et l'endroit où elle en est. Une écriture, `o`, s'ajoute au texte en
// construction. Chaque objet ou tableau en cours a aussi son étape, `here`, dans la fonction qui s'en occupe : joueurs[2].age.

private let START = 0;              // une lecture : le début du texte
private let END = 8;                // sa fin, où il y a un octet nul
private let AT = 16;                // où l'on en est
private let INDENT = 0;             // une écriture : les espaces à chaque niveau ; 0, tout sur une ligne
private let STEP = 24;              // l'étape en cours, 0 s'il n'y a rien autour
private let DEPTH = 32;
private let FAILED = 40;
private let NAME = 48;              // le dernier nom de champ lu, et sa taille
private let KEY = 64;               // les textes qui contiennent des « \ » sont recopiés sans eux : le dernier nom, le dernier contenu
private let CONTENT = 72;
private let TROUBLE = 80;
private let QUOTED = 88;            // le dernier texte entre guillemets, et sa taille
private let STATE_SIZE = 104;

private let OUTER = 0;              // une étape : celle qui est autour
private let LABEL = 8;              // le nom du champ ou de la clé, 0 pour un élément d'un tableau ; et sa taille
private let RANK = 24;              // de l'élément ou du champ, dans l'ordre du texte
private let OPENING = 32;           // où est l'accolade ou le crochet
private let STEP_SIZE = 40;

private let MAX_LEVELS = 1000;      // protège la pile, et arrête une valeur qui se contient elle-même

private method jsonOpen(r: int, s: int) {
    fillBytes(r, 0, STATE_SIZE);
    poke(r + START, s + TEXT);
    poke(r + END, s + TEXT + textSize(s));
    let hasMark = textSize(s) >= 3 && peek4(s + TEXT) & 0xFFFFFF == 0xBFBBEF;      // que des programmes de Windows écrivent au début
    poke(r + AT, s + TEXT + (if (hasMark) 3 else 0));
}

// Garde le message, que le programme demande aussitôt.
private method jsonClose(r: int) {
    release(peek(r + KEY));
    release(peek(r + CONTENT));
    Engine.trouble = peek(r + TROUBLE);
}

private method(string) jsonMessage() {
    let message = Engine.trouble;
    Engine.trouble = 0;
    return if (message == 0) "" else textAt(message);
}

// Une valeur de départ a lancé une erreur.
private method jsonStop(r: int) { poke(r + FAILED, 1); }

// --- Messages ---

private method(bool) jsonFail(r: int, message: string) {
    poke(r + FAILED, 1);
    poke(r + TROUBLE, again(addressOf(message)));
    return false;
}

private method(string) pieceOf(from: int, end: int) { return textAt(textOf(from, end - from)); }

// « joueurs[2].age », ou « la valeur » s'il n'y a rien autour.
private method(string) pathOfStep(step: int) {
    if (step == 0) { return "la valeur"; }
    var path = "";
    var at = step;
    while (at != 0) {
        let name = peek(at + LABEL);
        let outer = peek(at + OUTER);
        path = (if (name == 0) "[${peek(at + RANK)}]" else "${if (outer != 0) "." else ""}${pieceOf(name, name + peek(at + LABEL + 8))}") + path;
        at = outer;
    }
    return "« ${path} »";
}

// Le début d'un message : « ligne 3, caractère 12 : ». Un texte d'une seule ligne n'a pas de numéro de ligne à donner.
private method(string) placeOf(r: int, at: int, isExact: bool) {
    var last = peek(r + END);
    while (last > peek(r + START) && isBlank(peek1(last - 1))) { last--; }
    var rows = 1;
    var row = 1;
    var column = 1;
    let place = min(at, last);          // un texte qui s'arrête trop tôt s'arrête après son dernier signe
    for (let i in peek(r + START)..<last) {
        let c = peek1(i);
        if (c == 10) { rows++; }
        if (i >= place) { continue; }
        if (c == 10) { row++; column = 1; } else if (c & 0xC0 != 0x80) { column++; }
    }
    let line = if (rows == 1) "" else "ligne ${row}${if (isExact) ", " else " : "}";
    return if (isExact) "${line}caractère ${column} : " else line;
}

private method(bool) isDigit(c: int) { return c >= 48 && c <= 57; }
private method(bool) isWordPart(c: int) { return isDigit(c) || c >= 65 && c <= 90 || c >= 97 && c <= 122 || c == 95; }

// Le texte n'est pas du JSON à cet endroit. Renvoie toujours false, comme les suivantes.
private method(bool) jsonBroken(r: int, at: int, expected: string) {
    if (peek(r + FAILED) != 0) { return false; }
    let end = peek(r + END);
    var first = peek(r + START);
    while (first < end && isBlank(peek1(first))) { first++; }
    if (first == end) { return jsonFail(r, "le texte est vide"); }
    let c = peek1(at);
    var next = at + charSize(c);
    if (isWordPart(c) && !isDigit(c)) { while (next < at + 20 && isWordPart(peek1(next))) { next++; } }
    let given = if (at >= end) ", mais le texte s'arrête là"
        else if (c is 47 or 35) " ; le JSON n'a pas de commentaires"
        else if (c == 39) " ; un texte s'écrit entre guillemets « \" »"
        else if (c == 0) ", pas un caractère nul"
        else ", pas « ${pieceOf(at, next)} »${if (c == 60 && at == first) " ; c'est sans doute une page web" else ""}";
    return jsonFail(r, "${placeOf(r, at, true)}${expected}${given}");
}

// De même, quand ce qui est écrit là se passe de commentaire.
private method(bool) jsonWrong(r: int, at: int, why: string) {
    return peek(r + FAILED) == 0 && jsonFail(r, "${placeOf(r, at, true)}${why}");
}

// La valeur écrite d'ici jusqu'où l'on en est, raccourcie si elle est longue.
private method(string) givenValue(r: int, from: int) {
    let c = peek1(from);
    if (c == 123) { return "un objet { }"; }
    if (c == 91) { return "un tableau [ ]"; }
    var end = from;
    for (let i in 1..40) { if (end < peek(r + AT)) { end += charSize(peek1(end)); } }
    return "${pieceOf(from, end)}${if (end == peek(r + AT)) "" else if (c == 34) "...\"" else "..."}";
}

// La valeur qui commence là n'est pas celle qu'on attend. Si elle est mal écrite, c'est cela que dit le message.
private method(bool) jsonRefuse(r: int, start: int, expected: string) {
    if (peek(r + FAILED) != 0) { return false; }
    let step = peek(r + STEP);
    poke(r + AT, start);
    return jsonSkip(r) && jsonFail(r, "${placeOf(r, start, false)}${pathOfStep(step)} devrait être ${expected}, pas ${givenValue(r, start)}");
}

// Un champ que rien ne remplace.
private method jsonMissing(r: int, here: int, name: int) {
    if (peek(r + FAILED) != 0) { return; }
    nameStep(here, name);
    jsonFail(r, "${placeOf(r, peek(here + OPENING), false)}${pathOfStep(here)} est absent");
}

// Un T[3] n'a pas reçu le bon nombre d'éléments.
private method jsonMiscounted(r: int, start: int, expected: int, given: int) {
    if (peek(r + FAILED) != 0) { return; }
    jsonFail(r, "${placeOf(r, start, false)}${pathOfStep(peek(r + STEP))} devrait avoir ${expected} élément${if (expected > 1) "s" else ""}, pas ${given}");
}

// Un cas d'enum avec ses données s'écrit {"Rond": {...}} ; il porte ici un autre nom.
private method jsonWrongCase(r: int, here: int, expected: string) {
    let given = pieceOf(peek(r + NAME), peek(r + NAME) + peek(r + NAME + 8));
    let start = peek(here + OPENING);
    poke(r + STEP, peek(here + OUTER));         // le chemin s'arrête à l'enum
    poke(r + DEPTH, peek(r + DEPTH) - 1);
    poke(r + AT, start);
    if (jsonSkip(r)) {
        jsonFail(r, "${placeOf(r, start, false)}${pathOfStep(peek(r + STEP))} devrait être ${expected}, pas {\"${given}\": ...}");
    }
}

private method(bool) jsonRefuseKey(r: int, expected: string) {
    if (peek(r + FAILED) != 0) { return false; }
    let outer = peek(peek(r + STEP) + OUTER);
    let given = pieceOf(peek(r + NAME), peek(r + NAME) + peek(r + NAME + 8));
    let around = if (outer == 0) "" else " de ${pathOfStep(outer)}";
    return jsonFail(r, "${placeOf(r, peek(r + AT), false)}la clé \"${given}\"${around} devrait être ${expected}");
}

// --- Lecture ---

// Le prochain signe ; 0 à la fin.
private method(int) nextSign(r: int) {
    var at = peek(r + AT);
    while (isBlank(peek1(at))) { at++; }
    poke(r + AT, at);
    return peek1(at);
}

// Ce mot vient-il maintenant ? Le passe alors.
private method(bool) jsonWord(r: int, word: string) {
    let size = textSize(addressOf(word));
    nextSign(r);
    let at = peek(r + AT);
    if (peek(r + END) - at < size || !sameBytes(at, addressOf(word) + TEXT, size)) { return false; }
    if (isWordPart(peek1(at + size)) || peek1(at + size) >= 0x80) { return false; }
    poke(r + AT, at + size);
    return true;
}
private method(bool) jsonIsNull(r: int) { return nextSign(r) == 110 && jsonWord(r, "null"); }

private method(int) hexFour(at: int) {      // -1 si ce ne sont pas quatre chiffres
    var code = 0;
    for (let i in at..<at + 4) {
        let c = peek1(i);
        let digit = if (isDigit(c)) c - 48 else if (c >= 97 && c <= 102) c - 87 else if (c >= 65 && c <= 70) c - 55 else -1;
        if (digit < 0) { return -1; }
        code = 16 * code + digit;
    }
    return code;
}

// Lit le texte entre guillemets qui vient, et dit dans QUOTED où il est. S'il contient des « \ », il est recopié sans eux, dans l'objet que
// garde `kept` : KEY ou CONTENT.
private method(bool) jsonQuoted(r: int, kept: int) {
    var from = peek(r + AT) + 1;
    var at = from;
    let start = Engine.textTop;
    var isCopied = false;
    while (true) {
        let c = peek1(at);
        if (c == 34) { break; }
        if (c >= 32 && c != 92) { at++; continue; }
        if (c != 92) {
            Engine.textTop = start;
            if (at >= peek(r + END)) { return jsonBroken(r, at, "« \" » attendu, pour fermer un texte"); }
            return jsonWrong(r, at, if (c == 10) "« \" » attendu, pour fermer un texte ; une fin de ligne s'y écrit « \\n »"
                else if (c == 9) "une tabulation dans un texte s'écrit « \\t »" else "ce texte contient un caractère interdit");
        }
        addBytes(from, at - from);
        isCopied = true;
        at++;
        let next = peek1(at);
        if (next == 117) {
            var code = hexFour(at + 1);
            if (code < 0) { Engine.textTop = start; return jsonBroken(r, at + 1, "quatre chiffres attendus après « \\u »"); }
            at += 4;
            if (code >= 0xD800 && code < 0xDC00 && peek1(at + 1) == 92 && peek1(at + 2) == 117) {       // la moitié d'un caractère
                let low = hexFour(at + 3);
                if (low >= 0xDC00 && low < 0xE000) {
                    code = 0x10000 + (code - 0xD800 << 10) + (low - 0xDC00);
                    at += 6;
                }
            }
            addChar(if (code >= 0xD800 && code < 0xE000) 0xFFFD else code);      // l'autre moitié manque
        } else {
            let meant = if (next is 34 or 92 or 47) next else if (next == 98) 8 else if (next == 102) 12
                else if (next == 110) 10 else if (next == 114) 13 else if (next == 116) 9 else 0;
            if (meant == 0) {
                Engine.textTop = start;
                return jsonBroken(r, at, "après « \\ », l'un de ces signes est attendu : \" \\ / b f n r t u");
            }
            addChar(meant);
        }
        at++;
        from = at;
    }
    poke(r + AT, at + 1);
    if (isCopied) {
        addBytes(from, at - from);
        release(peek(r + kept));
        let text = endText(start);
        poke(r + kept, text);
        poke(r + QUOTED, text + TEXT);
        poke(r + QUOTED + 8, textSize(text));
        return true;
    }
    poke(r + QUOTED, from);
    poke(r + QUOTED + 8, at - from);
    return true;
}

// Passe le nombre qui vient. Renvoie 0 après une erreur, 1 s'il n'a ni virgule ni exposant, 2 sinon.
private method(int) jsonNumber(r: int) {
    var at = peek(r + AT);
    if (peek1(at) == 45) { at++; }
    if (!isDigit(peek1(at))) { jsonBroken(r, at, "un chiffre est attendu"); return 0; }
    if (peek1(at) == 48 && isDigit(peek1(at + 1))) { jsonWrong(r, at, "un nombre ne commence pas par 0"); return 0; }
    var kind = 1;
    at = afterDigits(at);
    if (peek1(at) == 46) {
        kind = 2;
        at++;
        if (!isDigit(peek1(at))) { jsonBroken(r, at, "un chiffre est attendu après « . »"); return 0; }
        at = afterDigits(at);
    }
    if (peek1(at) is 101 or 69) {
        kind = 2;
        at++;
        if (peek1(at) is 43 or 45) { at++; }
        if (!isDigit(peek1(at))) { jsonBroken(r, at, "un chiffre est attendu dans l'exposant"); return 0; }
        at = afterDigits(at);
    }
    poke(r + AT, at);
    return kind;
}
private method(int) afterDigits(from: int) {
    var at = from;
    while (isDigit(peek1(at))) { at++; }
    return at;
}

// Commence un objet ou un tableau.
private method(bool) jsonEnter(r: int, here: int) {
    if (peek(r + DEPTH) >= MAX_LEVELS) { return jsonWrong(r, peek(r + AT), "plus de ${MAX_LEVELS} niveaux imbriqués"); }
    openStep(r, here);
    poke(here + OPENING, peek(r + AT));
    poke(r + AT, peek(r + AT) + 1);
    return true;
}
private method openStep(state: int, here: int) {
    poke(here + OUTER, peek(state + STEP));
    poke(here + LABEL, 0);
    poke(here + LABEL + 8, 0);
    poke(here + RANK, -1);
    poke(state + STEP, here);
    poke(state + DEPTH, peek(state + DEPTH) + 1);
}
private method(bool) jsonLeave(r: int, here: int) {     // toujours false : il n'y a plus rien à lire ici
    poke(r + AT, peek(r + AT) + 1);
    poke(r + DEPTH, peek(r + DEPTH) - 1);
    poke(r + STEP, peek(here + OUTER));
    return false;
}

private method nameStep(here: int, name: int) {
    poke(here + LABEL, name + TEXT);
    poke(here + LABEL + 8, textSize(name));
}

// Va à l'élément suivant ; false s'il n'y en a plus, ou après une erreur.
private method(bool) jsonNextItem(r: int, here: int) {
    if (peek(r + FAILED) != 0) { return false; }
    let c = nextSign(r);
    let rank = peek(here + RANK);
    poke(here + RANK, rank + 1);
    if (c == 93) { return jsonLeave(r, here); }
    if (rank < 0) { return true; }
    if (c != 44) { return jsonBroken(r, peek(r + AT), "« , » ou « ] » attendu"); }
    poke(r + AT, peek(r + AT) + 1);
    return nextSign(r) != 93 || jsonBroken(r, peek(r + AT), "une valeur est attendue après « , »");
}

// Va au champ suivant, dont le nom est alors dans NAME.
private method(bool) jsonNextField(r: int, here: int) {
    if (peek(r + FAILED) != 0) { return false; }
    var c = nextSign(r);
    let rank = peek(here + RANK);
    poke(here + RANK, rank + 1);
    if (c == 125) { return jsonLeave(r, here); }
    if (rank >= 0) {
        if (c != 44) { return jsonBroken(r, peek(r + AT), "« , » ou « } » attendu"); }
        poke(r + AT, peek(r + AT) + 1);
        c = nextSign(r);
    }
    if (c != 34) {
        return jsonBroken(r, peek(r + AT), if (rank < 0) "un nom de champ entre guillemets, ou « } », est attendu"
            else "un nom de champ entre guillemets est attendu");
    }
    if (!jsonQuoted(r, KEY)) { return false; }
    poke(r + NAME, peek(r + QUOTED));
    poke(r + NAME + 8, peek(r + QUOTED + 8));
    if (nextSign(r) != 58) { return jsonBroken(r, peek(r + AT), "« : » attendu après le nom d'un champ"); }
    poke(r + AT, peek(r + AT) + 1);
    return true;
}

// Passe une valeur, quelle qu'elle soit, en vérifiant qu'elle est bien écrite.
private method(bool) jsonSkip(r: int) {
    let c = nextSign(r);
    if (c == 34) { return jsonQuoted(r, CONTENT); }
    if (c == 45 || isDigit(c)) { return jsonNumber(r) != 0; }
    if (c is 91 or 123) {
        let here = take(STEP_SIZE);
        if (jsonEnter(r, here)) { while (if (c == 91) jsonNextItem(r, here) else jsonNextField(r, here)) { jsonSkip(r); } }
        give(here, STEP_SIZE);
        return peek(r + FAILED) == 0;
    }
    return jsonWord(r, "true") || jsonWord(r, "false") || jsonWord(r, "null") || jsonBroken(r, peek(r + AT), "une valeur est attendue");
}

private method(bool) jsonExpect(r: int, sign: int, expected: string) { return nextSign(r) == sign || jsonRefuse(r, peek(r + AT), expected); }

// Le rang de ce nom parmi ceux-ci, ou -1. Les champs arrivent souvent dans l'ordre : `guess` est le premier rang à essayer.
private method(int) rankOf(text: int, size: int, names: int, count: int, guess: int) {
    if (guess < count && isNamed(text, size, peek(names + guess * 8))) { return guess; }
    for (let i in 0..<count) { if (isNamed(text, size, peek(names + i * 8))) { return i; } }
    return -1;
}
private method(bool) isNamed(text: int, size: int, name: int) { return textSize(name) == size && sameBytes(name + TEXT, text, size); }

// Le rang du champ qui vient d'être lu ; -1 s'il ne sert à rien.
private method(int) jsonField(r: int, here: int, names: int, count: int) {
    let i = rankOf(peek(r + NAME), peek(r + NAME + 8), names, count, peek(here + RANK));
    if (i >= 0) { nameStep(here, peek(names + i * 8)); }
    else {
        poke(here + LABEL, 0);
        poke(here + LABEL + 8, 0);
    }
    return i;
}

// Après la valeur, il ne doit plus rien y avoir.
private method(bool) jsonFinish(r: int) {
    if (peek(r + FAILED) != 0) { return false; }
    nextSign(r);
    return peek(r + AT) >= peek(r + END) || jsonBroken(r, peek(r + AT), "la fin du texte est attendue");
}

// --- Valeurs simples ---
// `to` : l'endroit où ranger la valeur, qui y reste à zéro après une erreur.

private method(int?) wholeBetween(from: int, end: int) {        // des chiffres seulement
    let isNegative = peek1(from) == 45;
    let last = if (isNegative) 1 << 63 else ~(1 << 63);         // sans signe
    var n = 0;
    for (let at in (if (isNegative) from + 1 else from)..<end) {
        let digit = peek1(at) - 48;
        if (isBelow(divideWhole(last - digit, 10), n)) { return null; }
        n = n * 10 + digit;
    }
    return if (isNegative) -n else n;
}

private method(bool) isNumberNext(r: int) {
    let c = nextSign(r);
    return c == 45 || isDigit(c);
}

private method jsonInt(r: int, to: int) {
    let isNumber = isNumberNext(r);
    let start = peek(r + AT);
    if (!isNumber) { jsonRefuse(r, start, "un int"); return; }
    let kind = jsonNumber(r);
    if (kind == 0) { return; }
    if (kind == 1) {
        let n = wholeBetween(start, peek(r + AT));
        if (n == null) { jsonRefuse(r, start, "un int, de 64 bits au plus"); } else { poke(to, n); }
        return;
    }
    let x = realBetween(start, peek(r + AT), 8);                // 12.0 et 1e3 sont des entiers
    if (x == null || abs(x) > 9007199254740992.0 || double(int(x)) != x) { jsonRefuse(r, start, "un int"); } else { poke(to, int(x)); }
}

private method jsonDouble(r: int, to: int) {
    if (let x = jsonReal(r, 8)) { poke(to, bitsOf(x)); }
}
private method jsonFloat(r: int, to: int) {
    if (let x = jsonReal(r, 4)) { poke4(to, shortBitsOf(x)); }
}
private method(double?) jsonReal(r: int, size: int) {
    let isNumber = isNumberNext(r);
    let start = peek(r + AT);
    if (!isNumber) { jsonRefuse(r, start, "un nombre"); return null; }
    if (jsonNumber(r) == 0) { return null; }
    let x = realBetween(start, peek(r + AT), size);
    if (x == null) { jsonRefuse(r, start, "un nombre moins grand"); }
    return x;
}

private method jsonBool(r: int, to: int) {
    if (jsonWord(r, "true")) { poke1(to, 1); }
    else if (!jsonWord(r, "false")) { jsonRefuse(r, peek(r + AT), "true ou false"); }
}

private method jsonText(r: int, to: int) {
    if (!jsonExpect(r, 34, "un texte") || !jsonQuoted(r, CONTENT)) { return; }
    let text = peek(r + CONTENT);
    if (text != 0 && peek(r + QUOTED) == text + TEXT) {           // déjà recopié : il est à elle
        poke(r + CONTENT, 0);
        poke(to, text);
    } else { poke(to, textOf(peek(r + QUOTED), peek(r + QUOTED + 8))); }
}

private method(bool) isOneChar(text: int, size: int) { return size > 0 && charSize(peek1(text)) == size; }

private method jsonChar(r: int, to: int) {
    if (!jsonExpect(r, 34, "un seul caractère")) { return; }
    let start = peek(r + AT);
    if (!jsonQuoted(r, CONTENT)) { return; }
    if (isOneChar(peek(r + QUOTED), peek(r + QUOTED + 8))) { poke4(to, readChar(peek(r + QUOTED))); }
    else { jsonRefuse(r, start, "un seul caractère"); }
}

// Le rang du texte qui vient parmi ces noms, ceux des cas d'un enum ; -1 après une erreur.
private method(int) jsonChoice(r: int, names: int, count: int, expected: string) {
    if (!jsonExpect(r, 34, expected)) { return -1; }
    let start = peek(r + AT);
    if (!jsonQuoted(r, CONTENT)) { return -1; }
    let i = rankOf(peek(r + QUOTED), peek(r + QUOTED + 8), names, count, 0);
    if (i < 0) { jsonRefuse(r, start, expected); }
    return i;
}

// Ce qui vient, pour lire une valeur dont on ne connaît pas la forme : le rang d'un cas de Json, dans runtime/json.gp ; -1 après une erreur.
private method(int) jsonKind(r: int) {
    let c = nextSign(r);
    if (c == 34) { return 4; }
    if (c == 91) { return 5; }
    if (c == 123) { return 6; }
    let start = peek(r + AT);
    if (c == 45 || isDigit(c)) {
        let kind = jsonNumber(r);
        if (kind == 0) { return -1; }
        let isWhole = kind == 1 && wholeBetween(start, peek(r + AT)) != null;
        poke(r + AT, start);
        return if (isWhole) 2 else 3;
    }
    if (jsonWord(r, "null")) { return 0; }
    if (jsonWord(r, "true") || jsonWord(r, "false")) { poke(r + AT, start); return 1; }
    jsonBroken(r, start, "une valeur est attendue");
    return -1;
}

// --- Dates ---

private method(int) fixedDigits(at: int, count: int) {          // -1 s'il n'y a pas là ce nombre de chiffres
    var n = 0;
    for (let i in at..<at + count) {
        if (!isDigit(peek1(i))) { return -1; }
        n = 10 * n + peek1(i) - 48;
    }
    return n;
}

// 2026-12-25, 2026-12-25T20:05, 2026-12-25 20:05:41.123, 2026-12-25T20:05:41Z ou +02:00 : ces deux dernières passent à l'heure de
// l'ordinateur. Après le texte vient toujours un octet qui n'est pas un chiffre.
private method(bool) dateBetween(s: int, end: int, to: int) {
    let year = fixedDigits(s, 4);
    if (year < 1 || peek1(s + 4) != 45) { return false; }
    let month = fixedDigits(s + 5, 2);
    if (month < 1 || month > 12 || peek1(s + 7) != 45) { return false; }
    let day = fixedDigits(s + 8, 2);
    if (day < 1 || day > daysOfMonth(year, month)) { return false; }
    var days = daysBefore(year) + day - 1;
    for (let m in 1..<month) { days += daysOfMonth(year, m); }
    var time = days * 86400;
    var at = s + 10;
    if (at < end) {
        if (!(peek1(at) is 84 or 116 or 32) || peek1(at + 3) != 58) { return false; }
        let hour = fixedDigits(at + 1, 2);
        let minute = fixedDigits(at + 4, 2);
        var second = 0;
        at += 6;
        if (hour < 0 || minute < 0) { return false; }
        if (peek1(at) == 58) {
            second = fixedDigits(at + 1, 2);
            at += 3;
            if (second < 0) { return false; }
            if (peek1(at) == 46) {
                if (!isDigit(peek1(at + 1))) { return false; }
                at = afterDigits(at + 1);
            }
        }
        if (hour > 23 || minute > 59 || second > 59) { return false; }
        time += hour * 3600 + minute * 60 + second;
        let sign = peek1(at);
        if (sign is 90 or 122) {
            at++;
            time += zoneShift(time);
        } else if (sign is 43 or 45) {
            let hours = fixedDigits(at + 1, 2);
            at += 3;
            if (hours < 0 || hours > 23) { return false; }
            if (peek1(at) == 58) { at++; }
            var minutes = 0;
            if (at < end) {
                minutes = fixedDigits(at, 2);
                at += 2;
                if (minutes < 0 || minutes > 59) { return false; }
            }
            let shift = (hours * 60 + minutes) * 60;
            time += if (sign == 45) shift else -shift;
            time += zoneShift(time);
        }
        if (at != end) { return false; }
    }
    fillDate(to, time);
    return true;
}

private method jsonDate(r: int, to: int) {
    let expected = "une date comme \"2026-12-25T20:05:41\"";
    if (!jsonExpect(r, 34, expected)) { return; }
    let start = peek(r + AT);
    if (!jsonQuoted(r, CONTENT)) { return; }
    let text = peek(r + QUOTED);
    let size = peek(r + QUOTED + 8);
    if (size >= 64 || !dateBetween(text, text + size, to)) { jsonRefuse(r, start, expected); }
}

// --- Clés d'un dictionnaire ---

private method(int) jsonKeyText(r: int) { return textOf(peek(r + NAME), peek(r + NAME + 8)); }

private method(bool) jsonKeyInt(r: int, to: int) {
    let from = peek(r + NAME);
    let end = from + peek(r + NAME + 8);
    let first = if (peek1(from) == 45) from + 1 else from;
    if (first < end && afterDigits(first) == end) {
        if (let n = wholeBetween(from, end)) { poke(to, n); return true; }
    }
    return jsonRefuseKey(r, "un int");
}

private method(bool) jsonKeyChar(r: int, to: int) {
    if (!isOneChar(peek(r + NAME), peek(r + NAME + 8))) { return jsonRefuseKey(r, "un seul caractère"); }
    poke(to, readChar(peek(r + NAME)));
    return true;
}

// Le rang de la clé parmi ces noms ; -1 après une erreur.
private method(int) jsonKeyChoice(r: int, names: int, count: int, expected: string) {
    let i = rankOf(peek(r + NAME), peek(r + NAME + 8), names, count, 0);
    if (i < 0) { jsonRefuseKey(r, expected); }
    return i;
}

// Garde le nom d'une clé, pour dire où l'on en est : celui que l'on vient de lire ne reste pas. `place` : 32 octets.
private method jsonLabel(r: int, here: int, place: int) {
    let size = min(peek(r + NAME + 8), 32);
    copyWords(place, peek(r + NAME), size);
    poke(here + LABEL, place);
    poke(here + LABEL + 8, size);
}

// Ajoute à ce tableau un élément dont tous les octets sont à zéro, et renvoie son adresse.
private method(int) addEmpty(list: int, size: int) {
    let length = peek(list + 16);
    if (length == peek(list + 24)) { growList(list, size); }
    poke(list + 16, length + 1);
    let at = peek(list + 32) + length * size;
    fillBytes(at, 0, size);
    return at;
}

// --- Écriture ---

private method jsonStart(o: int, indent: int) {
    fillBytes(o, 0, STATE_SIZE);
    poke(o + INDENT, indent);
}

// Le texte obtenu ; 0 après une erreur.
private method(int) jsonResult(o: int, start: int) {
    if (peek(o + FAILED) != 0) { Engine.textTop = start; }
    let text = if (peek(o + FAILED) != 0) 0 else endText(start);
    jsonClose(o);
    return text;
}

private method jsonLine(o: int) {
    let indent = peek(o + INDENT);
    if (indent == 0) { return; }
    let size = indent * peek(o + DEPTH);
    let at = openText(size + 1);
    poke1(at, 10);
    fillBytes(at + 1, 32, size);
    Engine.textTop += size + 1;
}

// Commence un objet ou un tableau.
private method(bool) jsonBegin(o: int, here: int, sign: int) {
    if (peek(o + FAILED) != 0) { return false; }
    if (peek(o + DEPTH) >= MAX_LEVELS) {
        return jsonFail(o, "plus de ${MAX_LEVELS} niveaux imbriqués : cette valeur se contient sans doute elle-même");
    }
    openStep(o, here);
    addChar(sign);
    return true;
}

private method jsonEnd(o: int, here: int, sign: int) {
    poke(o + DEPTH, peek(o + DEPTH) - 1);
    if (peek(here + RANK) >= 0) { jsonLine(o); }
    addChar(sign);
    poke(o + STEP, peek(here + OUTER));
}

private method jsonItem(o: int, here: int) {
    let rank = peek(here + RANK) + 1;
    poke(here + RANK, rank);
    if (rank > 0) { addChar(44); }
    jsonLine(o);
}

private method jsonMember(o: int, here: int, name: int) {
    jsonItem(o, here);
    addJson(name);
    addChar(58);
    if (peek(o + INDENT) != 0) { addChar(32); }
    nameStep(here, name);
}

private method addJson(s: int) { addJsonBytes(s + TEXT, textSize(s)); }
private method addJsonChar(c: int) { addJsonBytes(room() + 1024, writeChar(room() + 1024, c)); }
private method addJsonBytes(start: int, count: int) {
    addChar(34);
    var from = start;
    for (let at in start..<start + count) {
        let c = peek1(at);
        if (c >= 32 && c != 34 && c != 92) { continue; }
        addBytes(from, at - from);
        from = at + 1;
        addChar(92);
        let letter = if (c is 34 or 92) c else if (c == 10) 110 else if (c == 9) 116 else if (c == 13) 114 else if (c == 8) 98
            else if (c == 12) 102 else 0;
        if (letter != 0) { addChar(letter); continue; }
        addWords("u00");
        addChar(48 + (c >> 4));
        addChar(if (c & 15 < 10) 48 + (c & 15) else 87 + (c & 15));
    }
    addBytes(from, start + count - from);
    addChar(34);
}

// `isKept` : garde le « .0 » d'un nombre rond, pour relire le même Json.
private method addJsonDouble(o: int, x: double, isKept: bool) { addJsonReal(o, x, 8, isKept); }
private method addJsonFloat(o: int, x: float, isKept: bool) { addJsonReal(o, double(x), 4, isKept); }
private method addJsonReal(o: int, x: double, size: int, isKept: bool) {
    let start = Engine.textTop;
    addReal(x, size);
    if (abs(x) <= MAX_REAL) {
        let top = Engine.text + Engine.textTop;
        if (!isKept && peek1(top - 1) == 48 && peek1(top - 2) == 46) { Engine.textTop -= 2; }
        return;
    }
    let text = textAt(endText(start));
    if (peek(o + FAILED) == 0) { jsonFail(o, "${pathOfStep(peek(o + STEP))} vaut ${text}, que le JSON ne sait pas écrire"); }
}

// "2026-12-25T20:05:41"
private method addJsonDate(date: int) {
    addChar(34);
    for (let i in 0..5) {
        if (i > 0) { addChar(if (i < 3) 45 else if (i == 3) 84 else 58); }
        addPadded(peek(date + i * 8), if (i == 0) 4 else 2);
    }
    addChar(34);
}

// Complété par des 0 à gauche, après son signe.
private method addPadded(n: int, width: int) {
    if (n < 0) { addChar(45); }
    let digits = "${n}".replace("-", "");
    for (let i in digits.length..<width - (if (n < 0) 1 else 0)) { addChar(48); }
    addWords(digits);
}
