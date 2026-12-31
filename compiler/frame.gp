// Le cadre qui entoure un message. Son texte tient en une phrase, puis, au besoin, sur les lignes suivantes, « Pourquoi : ... »
// et « Solution : ... » : le cadre leur donne chacun leur place.
//
//     ╭─ Erreur ── jeu.gp:8:9
//     │
//     │  zoe.nom = "Léa";
//     │      ^^^
//     │  Tu ne peux plus changer « nom » : il est déclaré avec « let ».
//     │
//     ╰─ Solution : déclare-le avec « var ».
import system;

private let ROOM = 76;              // la place du texte : avec le bord, 79 colonnes
private let WHY = "Pourquoi : ";
private let FIX = "Solution : ";

// Ce que montre le cadre, sous le message : une raison, une solution, ou un autre endroit du programme et sa ligne.
private struct Branch {
    text: string;
    code: string[];
}

class Frame {
    let color: string;              // celle du bord : "31" pour une erreur
    let isColored: bool;
    let branches: Branch[] = [];
    let lines: string[] = [];

    method(string) paint(text: string, styles: string[]) {
        return if (isColored) styles.map(s => "\u{1B}[${s}m").join("") + text + "\u{1B}[0m" else text;
    }

    private method edge(mark: string, text: string) { lines.push(if (text == "") paint(mark, [color]) else "${paint(mark, [color])}  ${text}"); }

    // « place » : jeu.gp:8:9, ou « gallop » pour ce qui ne vient pas d'un fichier.
    method open(title: string, place: string) {
        lines.push("${paint("╭─", [color])} ${paint(title, ["1", color])} ${paint("──", [color])} ${place}");
        edge("│", "");
    }

    // La ligne du programme, et ce qui la souligne.
    method code(shown: string[]) {
        for (let i, line in shown) { edge("│", if (i == 0) line else paint(line, ["1", color])); }
    }

    // Le message : sa phrase tout de suite, le reste à la fin.
    method say(message: string) {
        let phrase: string[] = [];
        let reasons: Branch[] = [];
        let fixes: Branch[] = [];
        for (let part in message.split('\n')) {
            if (part.startsWith(WHY)) { reasons.push(Branch { text: part, code: [] }); }
            else if (part.startsWith(FIX)) { fixes.push(Branch { text: part, code: [] }); }
            else { phrase.pushAll(cutLines(part, ROOM)); }
        }
        for (let line in phrase) { edge("│", if (line == "") "" else paint(line, ["1"])); }
        branches.pushAll(reasons + fixes);
    }

    // Un mot de plus, sous la phrase.
    method add(text: string) {
        if (text == "") { return; }
        edge("│", "");
        for (let line in cutLines(text, ROOM)) { edge("│", line); }
    }

    // Un autre endroit, juste sous la phrase : ├─ jeu.gp:2:9 ── Déclaré ici
    method note(place: string, text: string, shown: string[]) {
        branches.insert(branches.length - branches.filter(b => b.code.length == 0).length, Branch { text: "${place} ── ${text}", code: shown });
    }

    // Tout le cadre, sans retour à la ligne à la fin.
    method(string) close() {
        if (branches.length > 0) { edge("│", ""); }
        for (let i, b in branches) {
            let isLast = i == branches.length - 1 && b.code.length == 0;
            for (let j, line in cutLines(b.text, ROOM)) {
                let shown = if (j > 0) line else titled(line);
                if (j == 0) { lines.push("${paint(if (isLast) "╰─" else "├─", [color])} ${shown}"); }
                else if (isLast) { lines.push("   ${shown}"); }
                else { edge("│", shown); }
            }
            code(b.code);
        }
        if (branches.length == 0 || branches.last().code.length > 0) { lines.push(paint("╰─", [color])); }
        return lines.join("\n");
    }

    private method(string) titled(line: string) {
        if (line.startsWith(FIX)) { return paint("Solution", ["1", "32"]) + line.substring(FIX.length - 3); }
        if (line.startsWith(WHY)) { return paint("Pourquoi", ["1", "36"]) + line.substring(WHY.length - 3); }
        return line;
    }
}

// Coupe un texte en lignes de cette largeur, sans jamais couper entre « et », ni laisser un signe seul au début d'une ligne. Une ligne qui
// commence par une espace, comme une commande à recopier, reste entière.
method(string[]) cutLines(text: string, room: int) {
    if (text.length <= room || text.startsWith(" ")) { return [text]; }
    let found: string[] = [];
    var start = 0;                  // de la ligne en cours
    var end = 0;                    // de ce qui y tient déjà
    var depth = 0;
    for (let i in 0..text.length) {
        let isEnd = i == text.length;
        if (!isEnd) {
            if (text[i] == '«') { depth++; }
            if (text[i] == '»' && depth > 0) { depth--; }
            if (text[i] != ' ' || depth > 0 || i + 1 < text.length && text[i + 1] is ':' or ';' or '?' or '!' or '»' or '─') { continue; }
        }
        if (i - start > room && end > start) {
            found.push(text.substring(start, end));
            start = end + 1;
        }
        end = i;
    }
    found.push(text.substring(start));
    return found;
}

// La première lettre en majuscule : « une constante » devient « Une constante ».
method(string) capital(text: string) { return if (text == "") "" else text.substring(0, 1).toUpper() + text.substring(1); }

// Une raison devient une phrase : « le registre répond 503 » → « Le registre répond 503. »
method(string) sentence(text: string) { return if (text.endsWith(".")) capital(text) else "${capital(text)}."; }

// Quand un fichier ne s'écrit pas, ou qu'il manque un dossier provisoire.
let NO_FOLDER = "Je n'arrive pas à créer un dossier provisoire.\nSolution : vérifie la variable TMPDIR.";

method(string) cannotWrite(path: string) {
    return "Je n'arrive pas à écrire « ${path} ».\nPourquoi : ${if (ON_WINDOWS) "ce programme est peut-être encore ouvert" else "le disque est peut-être plein"}.";
}

// Les messages sont en couleur sur un terminal. On ne se le demande qu'une fois.
class Ink {
    private static var known: bool? = null;

    static method(bool) isColored() {
        let isShown = Ink.known ?? (getEnv("NO_COLOR") == null && areErrorsShown());
        Ink.known = isShown;
        return isShown;
    }
}

// Montre un problème qui ne vient pas d'un endroit du programme.
method showProblem(title: string, message: string) {
    let frame = Frame { color: if (title == "Erreur") "31" else "33", isColored: Ink.isColored() };
    frame.open(title, "gallop");
    frame.say(message);
    eprintln(frame.close());
}

test "met la raison et la solution à part" {
    let frame = Frame { color: "31", isColored: false };
    frame.open("Erreur", "jeu.gp:3:9");
    frame.code(["a / 0", "    ^"]);
    frame.say("On ne peut pas diviser par zéro.\nSolution : teste d'abord ce nombre.\nPourquoi : une division par 0 n'a pas de résultat.");
    frame.note("jeu.gp:1:5", "Déclaré ici", ["let a = 1;", "    ^"]);
    check(frame.close() == """
        ╭─ Erreur ── jeu.gp:3:9
        │
        │  a / 0
        │      ^
        │  On ne peut pas diviser par zéro.
        │
        ├─ jeu.gp:1:5 ── Déclaré ici
        │  let a = 1;
        │      ^
        ├─ Pourquoi : une division par 0 n'a pas de résultat.
        ╰─ Solution : teste d'abord ce nombre.
        """);
}

test "ferme le cadre d'une simple phrase" {
    let frame = Frame { color: "31", isColored: false };
    frame.open("Erreur", "gallop");
    frame.say("Il manque un nom.");
    check(frame.close() == "╭─ Erreur ── gallop\n│\n│  Il manque un nom.\n╰─");
}

test "coupe les longues lignes" {
    check(cutLines("un deux trois", 20) == ["un deux trois"]);
    check(cutLines("un deux trois", 8) == ["un deux", "trois"]);
    check(cutLines("un « deux trois quatre » cinq", 8) == ["un", "« deux trois quatre »", "cinq"]);
    check(cutLines("un deux : trois", 7) == ["un", "deux :", "trois"]);
    check(cutLines("  un deux trois", 7) == ["  un deux trois"]);
    check(cutLines("anticonstitutionnellement", 7) == ["anticonstitutionnellement"]);
}

test "met une majuscule" {
    check(capital("une constante") == "Une constante");
    check(capital("élan") == "Élan");
    check(capital("« x » est null") == "« x » est null");
    check(capital("") == "");
}
