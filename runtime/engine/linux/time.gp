// --- L'heure, sous Linux ------------------------------------------------------------------------------------

private method(double) seconds() {
    system(CALL_CLOCK, 1, room() + SCRATCH, 0);    // une horloge que personne ne remet à l'heure
    return double(peek(room() + SCRATCH)) + double(peek(room() + SCRATCH + 8)) * 1e-9;
}

// L'heure de l'ordinateur : année, mois, jour, heure, minute, seconde, et jour de la semaine, de 1 (lundi) à 7.
private method currentDate(to: int) {
    system(CALL_CLOCK, 0, room() + SCRATCH, 0);
    let now = peek(room() + SCRATCH);
    fillDate(to, now + zoneShift(now));
}

// Quand ce fichier a changé. Faux s'il n'existe pas.
private method(bool) dateOfFile(path: int, to: int) {
    if (stateOf(pathOf(path)) < 0) { return false; }
    let changed = peek(room() + STATE + 88);
    fillDate(to, changed + zoneShift(changed));
    return true;
}

// Lui donne cette date, écrite en secondes depuis 1970 à l'heure d'ici.
private method(bool) dateFile(path: int, local: int) {
    let time = instantOf(local);
    let dates = room() + SCRATCH;
    poke(dates + 8, 0x3FFFFFFE);            // quand il a été lu : sans changement
    poke(dates + 16, time);
    poke(dates + 24, 0);
    return pathOf(path) != 0 && systemLong(CALL_DATE, HERE, pathOf(path), dates, 0, 0, 0) == 0;
}

private method(int) zoneShift(now: int) {
    let zone = findEnvironment("TZ");
    let start = Engine.textTop;
    if (zone == 0) { return shiftFromFile(cText("/etc/localtime"), now, start); }
    let name = if (peek1(zone) == 58) zone + 1 else zone;       // « : » au début ne change rien
    if (peek1(name) == 0) { return 0; }
    if (peek1(name) != 47) { addWords("/usr/share/zoneinfo/"); }
    addBytes(name, lengthOfC(name) + 1);
    let path = take(4096);
    let size = Engine.textTop - start;
    if (size <= 4096) { copyWords(path, Engine.text + start, size); } else { poke(path, 0); }
    Engine.textTop = start;
    let file = systemLong(CALL_OPEN, HERE, path, 0x80000, 0, 0, 0);
    give(path, 4096);
    if (file < 0) { return shiftFromRule(name, now); }          // TZ peut aussi décrire directement les règles
    return shiftFromOpen(file, now, start);
}

private method(int) shiftFromFile(path: int, now: int, start: int) {
    let file = systemLong(CALL_OPEN, HERE, path, 0x80000, 0, 0, 0);
    return if (file < 0) 0 else shiftFromOpen(file, now, start);
}

private method(int) bigEndian(at: int) {
    let n = peek1(at) << 24 | peek1(at + 1) << 16 | peek1(at + 2) << 8 | peek1(at + 3);
    return n << 32 >> 32;                   // avec son signe
}

private method(int) shiftFromOpen(file: int, now: int, start: int) {
    let isRead = addFile(file);
    let size = Engine.textTop - start;
    addChar(0);
    let data = Engine.text + start;
    Engine.textTop = start;
    if (!isRead || size < 88 || bigEndian(data) != 0x545A6966 || peek1(data + 4) < 50) { return 0; }
    // Le fichier commence par la même chose en 32 bits, que l'on saute.
    let first = data + 44;
    let head = first + bigEndian(data + 32) * 5 + bigEndian(data + 36) * 6 + bigEndian(data + 40) + bigEndian(data + 28) * 8
        + bigEndian(data + 24) + bigEndian(data + 20);
    if (head + 44 > data + size) { return 0; }
    let count = bigEndian(head + 32);
    let kinds = head + 44 + count * 9;
    let rules = kinds + bigEndian(head + 36) * 6 + bigEndian(head + 40) + bigEndian(head + 28) * 12 + bigEndian(head + 24) + bigEndian(head + 20);
    if (rules >= data + size) { return 0; }
    var last = -1;                          // le dernier changement avant maintenant
    for (let i in 0..<count) {
        let at = head + 44 + i * 8;
        if (bigEndian(at) << 32 | (bigEndian(at + 4) & 0xFFFFFFFF) > now) { break; }
        last = i;
    }
    if (last == count - 1 && peek1(rules + 1) != 10 && peek1(rules + 1) != 0) { return shiftFromRule(rules + 1, now); }
    return bigEndian(kinds + (if (last < 0) 0 else peek1(head + 44 + count * 8 + last)) * 6);
}

private method skipName() {
    if (peek1(Engine.rule) == 60) {         // <+03>
        while (peek1(Engine.rule) > 10 && peek1(Engine.rule) != 62) { Engine.rule++; }
        Engine.rule++;
        return;
    }
    while (peek1(Engine.rule) >= 65) { Engine.rule++; }
}

private method(int) ruleNumber() {
    var n = 0;
    while (peek1(Engine.rule) >= 48 && peek1(Engine.rule) <= 57) { n = n * 10 + peek1(Engine.rule) - 48; Engine.rule++; }
    return n;
}

private method(int) ruleTime() {            // [+-]h[:mm[:ss]]
    let sign = peek1(Engine.rule);
    if (sign is 45 or 43) { Engine.rule++; }
    var total = ruleNumber() * 3600;
    for (let unit in [60, 1]) {
        if (peek1(Engine.rule) == 58) { Engine.rule++; total += ruleNumber() * unit; }
    }
    return if (sign == 45) -total else total;
}

// Le début ou la fin de l'heure d'été cette année-là, en secondes depuis 1970, à l'heure d'ici : M3.5.0/2, J60 ou 59.
private method(int) ruleDate(year: int) {
    Engine.rule++;                          // la virgule
    let kind = peek1(Engine.rule);
    if (kind is 77 or 74) { Engine.rule++; }
    var day = ruleNumber();
    if (kind == 77) {
        let month = day;
        Engine.rule++;
        let week = ruleNumber();
        Engine.rule++;
        let wanted = ruleNumber();
        day = daysBefore(year);
        for (let m in 1..<month) { day += daysOfMonth(year, m); }
        let first = (day + 4) % 7;          // 0 : dimanche
        let next = month;
        var place = ((wanted - (if (first < 0) first + 7 else first)) % 7 + 7) % 7 + (week - 1) * 7;
        while (place >= daysOfMonth(year, next)) { place -= 7; }
        day += place;
    } else { day = daysBefore(year) + (if (kind == 74) day - 1 + (if (isLeap(year) && day > 59) 1 else 0) else day); }
    var time = 7200;
    if (peek1(Engine.rule) == 47) { Engine.rule++; time = ruleTime(); }
    return day * 86400 + time;
}

private method(int) shiftFromRule(rule: int, now: int) {
    Engine.rule = rule;
    skipName();
    let first = peek1(Engine.rule);
    if (first != 45 && first != 43 && (first < 48 || first > 57)) { return 0; }
    let winter = -ruleTime();
    if (peek1(Engine.rule) <= 32) { return winter; }
    skipName();
    let hasShift = peek1(Engine.rule) != 44 && peek1(Engine.rule) > 32;
    let summer = if (hasShift) -ruleTime() else winter + 3600;
    if (peek1(Engine.rule) != 44) { Engine.rule = cText(",M3.2.0,M11.1.0"); }      // les dates des États-Unis
    fillDate(room() + SCRATCH, now + winter);
    let year = peek(room() + SCRATCH);
    let start = ruleDate(year) - winter;
    let end = ruleDate(year) - summer;
    let isSummer = if (start < end) now >= start && now < end else now < end || now >= start;
    return if (isSummer) summer else winter;
}
