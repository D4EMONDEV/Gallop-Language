// Ce que le langage fournit et qui s'écrit en Gallop. Ce fichier s'ajoute à un programme qui utilise l'un de ces noms.

let MONTHS = 12;
let DAY = 24 * 3600;            // en secondes
let ERA = 146097;               // nombre de jours en 400 ans, après quoi le calendrier se répète
let EPOCH = 719468;             // du 1er mars de l'an 0 au 1er janvier 1970

// Une date et une heure, comme celles que donnent now() et date(2026, 12, 25). Les calculs suivent le calendrier, sans
// tenir compte des changements d'heure, et acceptent même un champ hors limites : le 32 janvier est le 1er février.
struct DateTime {
    year: int;          // l'année
    month: int;         // de 1 à 12
    day: int;           // de 1 à 31
    hour: int;          // de 0 à 23
    minute: int;        // de 0 à 59
    second: int;        // de 0 à 59
    weekday: int;       // de 1, lundi, à 7, dimanche

    // Autant de secondes plus tard ; plus tôt si le nombre est négatif.
    method(DateTime) addSeconds(n: int) { return at(order() + n); }

    // Autant de minutes plus tard.
    method(DateTime) addMinutes(n: int) { return addSeconds(60 * n); }

    // Autant d'heures plus tard.
    method(DateTime) addHours(n: int) { return addSeconds(3600 * n); }

    // Autant de jours plus tard, à la même heure.
    method(DateTime) addDays(n: int) { return addSeconds(DAY * n); }

    // Autant d'années plus tard ; le 29 février devient le 28 s'il n'existe pas.
    method(DateTime) addYears(n: int) { return addMonths(MONTHS * n); }

    // Autant de mois plus tard : le même jour du mois, ou le dernier si le mois est trop court.
    method(DateTime) addMonths(n: int) {
        let first = firstOf(year, month + n);
        let last = firstOf(year, month + n + 1) - 1;
        return at(DAY * min(first + day - 1, last) + time());
    }

    // Après date with { month: 2 } : le 31 février devient le 2 ou le 3 mars, et le jour de la semaine suit.
    private method(DateTime) inOrder() { return at(order()); }

    // Les nuits à passer jusqu'au jour de cette date ; négatif s'il est passé.
    method(int) daysUntil(other: DateTime) { return floorDiv(other.order(), DAY) - floorDiv(order(), DAY); }

    // Les secondes jusqu'à cette date ; négatif si elle est passée.
    method(int) secondsUntil(other: DateTime) { return other.order() - order(); }

    // 2026-12-23 20:05:41
    method(string) toString() {
        return "${padded(year, 4)}-${padded(month, 2)}-${padded(day, 2)} "
            + "${padded(hour, 2)}:${padded(minute, 2)}:${padded(second, 2)}";
    }

    // Les secondes écoulées depuis le 1er janvier 1970, à la même heure de l'ordinateur. Les comparaisons s'en servent.
    private method(int) order() { return DAY * (firstOf(year, month) + day - 1) + time(); }
    private method(int) time() { return 3600 * hour + 60 * minute + second; }

    // Le contraire de order.
    private static method(DateTime) at(seconds: int) {
        let days = floorDiv(seconds, DAY);
        let time = seconds - DAY * days;
        let era = floorDiv(days + EPOCH, ERA);
        let inEra = days + EPOCH - ERA * era;
        let years = (inEra - inEra / 1460 + inEra / 36524 - inEra / (ERA - 1)) / 365;
        let inYear = inEra - (365 * years + years / 4 - years / 100);   // à partir du 1er mars
        let m = (5 * inYear + 2) / 153;
        let month = if (m < 10) m + 3 else m - 9;
        return DateTime {
            year: 400 * era + years + (if (month <= 2) 1 else 0),
            month: month,
            day: inYear - (153 * m + 2) / 5 + 1,
            hour: time / 3600,
            minute: time / 60 % 60,
            second: time % 60,
            weekday: days + 3 - 7 * floorDiv(days + 3, 7) + 1       // le 1er janvier 1970 était un jeudi
        };
    }

    // Le nombre de jours du 1er janvier 1970 au premier jour de ce mois ; le mois 13 est janvier de l'année suivante.
    private static method(int) firstOf(year: int, month: int) {
        let months = MONTHS * year + month - 3;                         // l'année commence ici en mars
        let y = floorDiv(months, MONTHS);
        let m = months - MONTHS * y;
        return 365 * y + floorDiv(y, 4) - floorDiv(y, 100) + floorDiv(y, 400) + (153 * m + 2) / 5 - EPOCH;
    }

    // La date de ce texte : 2026-12-25, 2026-12-25 20:05 ou 2026-12-25 20:05:41 ; null s'il est incorrect.
    private static method(DateTime?) parse(text: string) {
        let length = text.length;
        if (length != 10 && length != 16 && length != 19) { return null; }
        let parts: int[] = [];
        var n = 0;
        for (let i, c in text + ":") {
            let mark = match (i) { 4, 7 => '-'; 10 => ' '; 13, 16, 19 => ':'; else => '0'; };
            if (mark == '0') {
                if (c < '0' || c > '9') { return null; }
                n = 10 * n + int(c) - int('0');
            } else {
                if (c != mark && i != length) { return null; }
                parts.push(n);
                n = 0;
            }
        }
        while (parts.length < 6) { parts.push(0); }
        let date = DateTime {
            year: parts[0], month: parts[1], day: parts[2], hour: parts[3], minute: parts[4], second: parts[5], weekday: 0
        };
        // Une date impossible ne se retrouve pas après un aller et retour.
        let found = at(date.order());
        return if (parts[0] > 0 && found.toString() == date.toString()) found else null;
    }

    private static method(int) floorDiv(a: int, b: int) { return if (a < 0) (a + 1) / b - 1 else a / b; }

    private static method(string) padded(n: int, length: int) {
        var text = "${abs(n)}";
        while (text.length < length) { text = "0" + text; }
        return if (n < 0) "-" + text else text;
    }
}
