// Ce que partagent les vérifications écrites en Gallop : lancer un programme, et lire tout ce qu'il affiche.

struct Outcome {
    code: int;
    out: string;
    err: string;
}

struct Launch {
    command: string[];
    folder: string = ".";
    settings: string[] = [];    // des variables d'environnement, « NOM=valeur »
    typed: string? = null;      // le fichier lu au clavier ; sans lui, rien
    isMixed: bool = false;      // la sortie d'erreur rejoint l'autre, dans l'ordre
    seconds: int = 60;          // au-delà, il est arrêté, et ce qu'il a lancé aussi (KILL seul n'atteindrait que lui)

    method(Outcome) run() {
        let place = createTempFolder()!;
        createFolder("${place}/tmp");
        let script = "typed=$1; place=$2; shift 2; exec \"$@\" < \"$typed\" > \"$place/out\" 2>${if (isMixed) "&1" else "\"$place/err\""}";
        let limits = ["sh", "-c", script, "sh", typed ?? "/dev/null", place, "timeout", "-k", "2", "${seconds}"];
        // Un programme arrêté n'efface pas ses fichiers provisoires : ils sont donc dans notre dossier.
        let code = runProgram("env", ["-C", folder] + settings + ["TMPDIR=${place}/tmp"] + limits + command);
        let late = if (code != null && (code! == 124 || code! == 137)) "ne se termine pas\n" else "";
        let outcome = Outcome { code: code ?? -1, out: readFile("${place}/out") ?? "", err: late + (readFile("${place}/err") ?? "") };
        deleteWholeFolder(place);
        return outcome;
    }
}

struct Done<R> {
    rank: int;
    result: R;
}

// Fait ce travail pour chaque élément, avec ce nombre de tâches à la fois. Les résultats sont dans l'ordre.
method(R[]) together<T, R>(items: T[], count: int, work: (T) => R) {
    let turns = Channel<int>(items.length);
    for (let i in 0..<items.length) { turns.send(i); }
    turns.close();
    let tasks: Task<Done<R>[]>[] = [];
    for (let n in 1..count) {
        tasks.push(start(() => {
            let done: Done<R>[] = [];
            for (let i in turns) { done.push(Done<R> { rank: i, result: work(items[i]) }); }
            return done;
        }));
    }
    let all = tasks.map(t => t.wait()).flatten();
    all.sortBy(d => d.rank);
    return all.map(d => d.result);
}

// Le nombre de processeurs.
method(int) processors() { return Launch { command: ["nproc"] }.run().out.trim().toInt() ?? 4; }

// Le début de chaque ligne en retrait, pour ce qui explique un échec.
method(string) indented(text: string) { return text.trim().replace("\n", "\n    "); }

// Un message, sorti de son cadre : voir compiler/frame.gp et runtime/engine/frame.gp.
struct Framed {
    title: string;      // Erreur, Attention ou Conseil
    place: string;      // jeu.gp:8:9
    text: string;       // sur une seule ligne, sans les autres endroits qu'il montre
}

method(Framed[]) framesIn(shown: string) {
    let found: Framed[] = [];
    var title = "";
    var place = "";
    let words: string[] = [];
    var isCode = false;         // la ligne du programme, et ce qui la souligne
    var isNote = false;         // un autre endroit
    var isOpen = false;
    for (let line in shown.split('\n') + ["╭─"]) {
        let isEnd = line.startsWith("╭─") || line == "╰─" || isOpen && !line.startsWith("│") && !line.startsWith("├─") && !line.startsWith("╰─") && !line.startsWith("   ");
        if (isEnd) {
            if (isOpen) { found.push(Framed { title: title, place: place, text: words.join(" ") }); }
            isOpen = line.startsWith("╭─ ");
            title = if (isOpen) line.substring(3).split(" ── ")[0] else "";
            place = if (isOpen && line.contains(" ── ")) line.split(" ── ")[1] else "";
            words.clear();
            isCode = place.split(':').length > 2;
            isNote = false;
            continue;
        }
        if (!isOpen) { continue; }
        let text = line.replaceFirst("│", "").replaceFirst("├─", "").replaceFirst("╰─", "").trim();
        if (isCode) { isCode = text == "" || !text.all(c => c == '^'); continue; }
        if (!line.startsWith("│") && !line.startsWith("   ")) { isNote = !text.startsWith("Pourquoi : ") && !text.startsWith("Solution : "); }
        if (!isNote && text != "") { words.push(text); }
    }
    return found;
}
