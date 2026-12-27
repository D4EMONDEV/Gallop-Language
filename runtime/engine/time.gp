// --- Temps -----------------------------------------------------------------------------------------------

// Au moins cette durée ; rien si elle est négative ou si c'est « nan ». Au plus une trentaine d'années.
private method waitFor(duration: double) {
    flushOutput();                          // ce qui précède la pause doit se voir pendant la pause
    if (!(duration > 0.0)) { return; }
    sleepFor(min(duration, 1e9));
}

private method(int) floorDivide(a: int, b: int) { return if (a % b < 0) a / b - 1 else a / b; }

private method fillDate(to: int, time: int) {
    let days = floorDivide(time, 86400);
    let left = time - days * 86400;
    // Une année qui commence le 1er mars a son 29 février à la fin.
    let since = days + 719468;              // depuis le 1er mars de l'an 0
    let era = floorDivide(since, 146097);
    let day = since - era * 146097;
    let year = (day - day / 1460 + day / 36524 - day / 146096) / 365;
    let rest = day - (365 * year + year / 4 - year / 100);
    let month = (5 * rest + 2) / 153;
    poke(to, year + era * 400 + (if (month >= 10) 1 else 0));
    poke(to + 8, if (month < 10) month + 3 else month - 9);
    poke(to + 16, rest - (153 * month + 2) / 5 + 1);
    poke(to + 24, left / 3600);
    poke(to + 32, left / 60 % 60);
    poke(to + 40, left % 60);
    poke(to + 48, days + 3 - floorDivide(days + 3, 7) * 7 + 1);
}

private method(int) daysBefore(year: int) {     // du 1er janvier 1970 à celui de cette année
    let y = year - 1;
    return y * 365 + floorDivide(y, 4) - floorDivide(y, 100) + floorDivide(y, 400) - 719162;
}
private method(bool) isLeap(year: int) { return year % 4 == 0 && year % 100 != 0 || year % 400 == 0; }
private method(int) daysOfMonth(year: int, month: int) {
    return if (month == 2) (if (isLeap(year)) 29 else 28) else if (month == 4 || month == 6 || month == 9 || month == 11) 30 else 31;
}

// Vérifie ces année, mois, jour, heure, minute et seconde, et leur ajoute le jour de la semaine.
private method checkedDate(to: int, year: int, month: int, day: int, hour: int, minute: int, second: int, where: string) {
    checkPart("l'année", year, 1, 9999, where);
    checkPart("le mois", month, 1, 12, where);
    checkPart("le jour", day, 1, daysOfMonth(year, month), where);
    checkPart("l'heure", hour, 0, 23, where);
    checkPart("la minute", minute, 0, 59, where);
    checkPart("la seconde", second, 0, 59, where);
    var days = daysBefore(year) + day - 1;
    for (let m in 1..<month) { days += daysOfMonth(year, m); }
    fillDate(to, days * 86400 + hour * 3600 + minute * 60 + second);
}
private method checkPart(name: string, n: int, first: int, last: int, where: string) {
    if (n < first || n > last) { panic("date impossible : ${name} ${n} n'est pas entre ${first} et ${last}", where); }
}

// À quel instant cette date, comptée en secondes depuis 1970 à l'heure d'ici ? Le décalage est celui de cet instant, et non celui d'aujourd'hui.
// La nuit où l'on avance d'une heure, 2 h 30 n'existe pas : c'est alors 3 h 30.
private method(int) instantOf(local: int) {
    let first = local - zoneShift(local);
    let second = local - zoneShift(first);
    return if (first == second || second + zoneShift(second) == local) second else max(first, second);
}

// --- L'heure d'ici ---
// Le décalage avec l'heure universelle, en secondes, à cet instant. TZ, ou à défaut /etc/localtime, dit où l'on est.
