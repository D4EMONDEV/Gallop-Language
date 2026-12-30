// --- Dictionnaires ------------------------------------------------------------------------------------
// 16, les entrées présentes ; 24, avec celles que l'on a supprimées ; 32, la place, 0 ou une puissance de 2 ; 40, la première entrée
// présente ; puis les adresses : 48, la première clé ; 56, sa valeur ; 64, le résumé de chaque clé, 0 si l'entrée est supprimée ; 72, une table
// de deux fois la place ; 80, combien de bits il faut pour en numéroter les cases ; 88, les « for » en cours ; 96, la taille d'une clé ; 104, celle
// d'une clé et de sa valeur.
// Chaque valeur suit sa clé : la mémoire apporte les deux à la fois, et trouver une valeur ne la fait attendre que deux fois, avec la table.
// Les premiers bits d'un résumé, sur 32, disent quelle case regarder d'abord. Elle contient les autres, puis, à leur place, le numéro de l'entrée
// plus 1 : quatre octets suffisent, et les cases que l'on relit souvent restent plus longtemps à portée du processeur.
// Supprimer une entrée la marque seulement ; la place est récupérée au prochain agrandissement, sauf si un « for » parcourt le
// dictionnaire : les entrées changeraient de numéro sous ses pieds.
// Tant qu'il n'a pas de place, sa table est une seule case, toujours vide : le nombre de ses entrées, qui vaut 0. Une recherche n'a donc rien à vérifier.

private let SCATTER = -7046029254386353131;

private method(int) newMap(type: int, keySize: int, valueSize: int) {
    let map = newObject(112, type);
    fillBytes(map + 16, 0, 80);
    poke(map + 96, keySize);
    poke(map + 104, keySize + valueSize);
    forgetTable(map);
    return map;
}

private method forgetTable(map: int) {
    poke(map + 72, map + 16);
    poke(map + 80, 0);
}

private method(int) mixHash(h: int, v: int) {
    let mixed = (h ^ v) * SCATTER;
    return mixed ^ mixed >>> 32;
}
private method(int) summary(h: int) { return h & 0xFFFFFFFF | 1; }        // jamais 0

private method(int) hashText(s: int) {
    let length = textSize(s);
    var h = length;
    var i = 0;
    while (i + 8 <= length) {
        h = mixHash(h, peek(s + TEXT + i));
        i += 8;
    }
    return mixHash(h, peek(s + TEXT + i) & (1 << 8 * (length - i)) - 1);        // ce qui reste, moins de huit octets : voir sameText
}

private method(int) searchInt(map: int, key: int, h: int) {
    let table = peek(map + 72);
    let place = peek(map + 32);
    let parts = h << peek(map + 80);        // la case, puis ce qu'elle doit contenir
    let rest = parts & 0xFFFFFFFF;
    var p = parts >>> 32;
    while (true) {
        let cell = peek4(table + p * 4);
        let i = cell ^ rest;                // une autre clé, ou aucune : bien plus que la place
        if (i <= place && peek(peek(map + 48) + (i - 1) * peek(map + 104)) == key) { return i - 1; }
        if (cell == 0) { return -1; }
        p = p + 1 & 2 * place - 1;
    }
}
private method(int) hashInt(key: int) { return key * SCATTER >>> 32 | 1; }
private method(int) findInt(map: int, key: int) { return searchInt(map, key, hashInt(key)); }
private method(int) placeInt(map: int, key: int) {
    let h = hashInt(key);
    let i = searchInt(map, key, h);
    if (i >= 0) { return i; }
    let added = enterKey(map, h);
    poke(peek(map + 48) + added * peek(map + 104), key);
    return added;
}

private method(int) findText(map: int, key: int) { return searchText(map, key, summary(hashText(key))); }
private method(int) searchText(map: int, key: int, h: int) {
    let table = peek(map + 72);
    let place = peek(map + 32);
    let parts = h << peek(map + 80);
    let rest = parts & 0xFFFFFFFF;
    var p = parts >>> 32;
    while (true) {
        let cell = peek4(table + p * 4);
        let i = cell ^ rest;
        if (i <= place && sameText(peek(peek(map + 48) + (i - 1) * peek(map + 104)), key)) { return i - 1; }
        if (cell == 0) { return -1; }
        p = p + 1 & 2 * place - 1;
    }
}
private method(int) placeText(map: int, key: int) {
    let h = summary(hashText(key));
    let i = searchText(map, key, h);
    return if (i >= 0) i else enterObject(map, key, h);
}
private method(int) enterObject(map: int, key: int, h: int) {
    let added = enterKey(map, h);
    poke(peek(map + 48) + added * peek(map + 104), again(key));
    return added;
}

// Un objet se retrouve par son adresse : c'est lui, et non un autre qui lui ressemble.
private method(int) findObject(map: int, key: int) { return searchInt(map, key, summary(mixHash(0, key))); }
private method(int) placeObject(map: int, key: int) {
    let h = summary(mixHash(0, key));
    let i = searchInt(map, key, h);
    return if (i >= 0) i else enterObject(map, key, h);
}

// L'entrée de cette clé, une struct que compare la fonction `same`.
private method(int) findKey(map: int, hash: int, key: int, same: int) {
    let parts = summary(hash) << peek(map + 80);
    let rest = parts & 0xFFFFFFFF;
    var p = parts >>> 32;
    while (true) {
        let cell = peek4(peek(map + 72) + p * 4);
        let i = cell ^ rest;
        if (i <= peek(map + 32) && callWithTwo(same, peek(map + 48) + (i - 1) * peek(map + 104), key) != 0) { return i - 1; }
        if (cell == 0) { return -1; }
        p = p + 1 & 2 * peek(map + 32) - 1;
    }
}

private method linkEntry(map: int, i: int) {
    let parts = peek4(peek(map + 64) + i * 4) << peek(map + 80);
    let table = peek(map + 72);
    let mask = 2 * peek(map + 32) - 1;
    var p = parts >>> 32;
    while (peek4(table + p * 4) != 0) { p = p + 1 & mask; }
    poke4(table + p * 4, parts | i + 1);
}

// Ajoute une entrée, dont l'appelant range ensuite la clé. Sa valeur est à zéro.
private method(int) enterKey(map: int, hash: int) {
    if (peek(map + 24) == peek(map + 32)) { growMap(map); }
    let i = peek(map + 24);
    let size = peek(map + 104) - peek(map + 96);
    poke(map + 24, i + 1);
    poke(map + 16, peek(map + 16) + 1);
    poke4(peek(map + 64) + i * 4, summary(hash));
    let value = peek(map + 56) + i * peek(map + 104);
    if (size == 8) { poke(value, 0); } else { fillBytes(value, 0, size); }
    linkEntry(map, i);
    return i;
}

private method growMap(map: int) {
    let place = peek(map + 32);
    if (peek(map + 16) < peek(map + 24) && peek4(map + 88) == 0) { packMap(map); }
    resizeMap(map, if (place == 0) 8 else if (peek(map + 24) > place / 2) 2 * place else place);
}

// Resserre les entrées.
private method packMap(map: int) {
    let hashes = peek(map + 64);
    let entries = peek(map + 48);
    let size = peek(map + 104);
    var n = 0;
    for (let i in 0..<peek(map + 24)) {
        let h = peek4(hashes + i * 4);
        if (h == 0) { continue; }
        if (n != i) {
            poke4(hashes + n * 4, h);
            copyWords(entries + n * size, entries + i * size, size);
        }
        n++;
    }
    poke(map + 24, n);
    poke(map + 40, 0);
}

private method placeEntries(map: int, at: int) {
    poke(map + 48, at);
    poke(map + 56, at + peek(map + 96));
}

private method resizeMap(map: int, place: int) {
    let old = peek(map + 32);
    if (place > 1 << 30) { panic("Ce dictionnaire est trop grand.", null); }
    if (place != old) {
        let used = peek(map + 24);
        let size = peek(map + 104);
        placeEntries(map, if (old == 0) take(place * size) else widen(peek(map + 48), old * size, used * size, place * size));
        poke(map + 64, if (old == 0) take(place * 4) else widen(peek(map + 64), old * 4, used * 4, place * 4));
        if (old > 0) { give(peek(map + 72), old * 8); }
        poke(map + 72, take(place * 8));
        poke(map + 80, highestOne(place) + 1);
        poke(map + 32, place);
    }
    fillBytes(peek(map + 72), 0, place * 8);
    for (let i in 0..<peek(map + 24)) { if (peek4(peek(map + 64) + i * 4) != 0) { linkEntry(map, i); } }
}

// Supprime l'entrée, dont l'appelant relâche ensuite la clé et la valeur. Sa case reste prise, pour ne pas cacher les suivantes.
private method unlink(map: int, i: int) {
    let hashes = peek(map + 64);
    let table = peek(map + 72);
    let mask = 2 * peek(map + 32) - 1;
    var p = peek4(hashes + i * 4) << peek(map + 80) >>> 32;
    while (peek4(table + p * 4) & mask != i + 1) { p = p + 1 & mask; }
    poke4(table + p * 4, i + 1);            // un résumé finit toujours par 1 : aucune clé ne correspond à cette case
    poke4(hashes + i * 4, 0);
    poke(map + 16, peek(map + 16) - 1);
    var first = peek(map + 40);
    if (i == first) {
        while (first < peek(map + 24) && peek4(hashes + first * 4) == 0) { first++; }
        poke(map + 40, first);
    }
}

private method freeMap(map: int) {      // une fois ses clés et ses valeurs relâchées
    let place = peek(map + 32);
    if (isCounting() && peek4(map + 88) != 0) { panic("Gallop s'est trompé : un parcours de dictionnaire ne s'est jamais terminé.", null); }
    if (place == 0) { return; }
    give(peek(map + 48), place * peek(map + 104));
    give(peek(map + 64), place * 4);
    give(peek(map + 72), place * 8);
}

private method clearMap(map: int) {     // comme emptyList
    let old = newMap(peek(map + 8), peek(map + 96), peek(map + 104) - peek(map + 96));
    for (let i in 16..80 by 8) {        // sauf les « for » en cours, qui s'arrêtent là
        poke(old + i, peek(map + i));
        poke(map + i, 0);
    }
    forgetTable(map);
    release(old);
}

// Copie les entrées telles quelles ; l'appelant retient leurs références.
private method(int) copyMap(map: int) {
    let copy = newMap(peek(map + 8), peek(map + 96), peek(map + 104) - peek(map + 96));
    let count = peek(map + 16);
    if (count == 0) { return copy; }
    var place = 8;
    while (place < count) { place *= 2; }
    resizeMap(copy, place);
    let size = peek(map + 104);
    var n = 0;
    for (let i in 0..<peek(map + 24)) {
        let h = peek4(peek(map + 64) + i * 4);
        if (h == 0) { continue; }
        poke4(peek(copy + 64) + n * 4, h);
        copyWords(peek(copy + 48) + n * size, peek(map + 48) + i * size, size);
        linkEntry(copy, n);
        n++;
    }
    poke(copy + 16, n);
    poke(copy + 24, n);
    return copy;
}
