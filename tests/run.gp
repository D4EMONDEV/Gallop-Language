// Suite de tests de Gallop.
//
//   tests/ok/X.gp       doit s'exécuter, afficher exactement X.out, sans fuite mémoire ;
//                       X.in, s'il existe, est fourni sur l'entrée standard ; X.args donne un
//                       argument par ligne, où $TMP est un dossier vide propre au test ; X.err est
//                       ce qui doit aller sur la sortie d'erreur, rien s'il n'existe pas ; X.code, le
//                       code de fin, 0 s'il n'existe pas
//   tests/erreurs/X.gp  doit être refusé ; chaque ligne fautive porte « //! texte attendu »
//                       (plusieurs textes séparés par « | »), et aucune autre erreur n'est admise ;
//                       les fichiers du dossier X/, que X.gp importe, suivent la même règle
//   tests/panique/X.gp  doit s'arrêter avec le code 101 et le message « //! texte »
//   tests/natif/X.gp    annonce des fonctions du C qui n'existent pas ainsi : le compilateur C doit signaler chaque ligne
//                       marquée « //! texte », et aucune autre ; le texte, s'il n'est pas vide, est dans le message
//   tests/essais/X.gp   est lancé par « gallop test », qui doit afficher exactement X.out ; X.err comme pour tests/ok
//
// usage : gallop run tests/run.gp COMPILATEUR [--sanitize | --threads | --native] [filtre]
//
// --native lance tests/ok, tests/panique et tests/essais en code machine, sans compilateur C. Les programmes dont parle tests/pas-encore.txt
// doivent être refusés, avec un message qui dit pourquoi ; tous les autres doivent donner le même résultat que d'habitude.
//
// --threads ne lance que les programmes de tests/ok qui ont des tâches, avec ThreadSanitizer : il signale deux tâches qui
// touchent à la même mémoire sans s'attendre.
//
// Il se lance avec un autre compilateur que celui qu'il vérifie : build/seed, la version précédente. Une faute du nouveau ne
// peut donc pas lui faire dire que tout va bien.
import launch;

enum Kind { Ok, Errors, Panic, Native, Tests }

struct Job {
    kind: Kind;
    path: string;       // sans « .gp »
}

// Une ligne d'un fichier, et ce que dit le message à son sujet.
struct Mark {
    line: string;       // « fichier.gp:12 »
    text: string;
}

struct Runner {
    gallop: string[];
    root: string;       // le chemin complet du dossier tests
    settings: string[];
    later: string[string]? = null;  // avec --native : les programmes qui ne sont pas encore possibles ainsi, et ce qui leur manque

    method(Outcome) gallopRun(words: string[], settings: string[], typed: string?) {
        return Launch { command: gallop + words, folder: root, settings: this.settings + settings, typed: typed }.run();
    }

    // Le contenu de « tests/ok/X.out » ; ce texte s'il n'existe pas.
    method(string) companion(path: string, ending: string, otherwise: string) {
        return readFile("${path}.${ending}") ?? otherwise;
    }

    // Ce qui ne va pas ; null si tout va bien.
    method(string?) check(job: Job) {
        if (let later = this.later) { return checkMachine(job, later[job.path.substring(root.length + 1, job.path.length)]); }
        return match (job.kind) {
            Ok => checkOk(job.path);
            Errors => checkErrors(job.path);
            Panic => checkPanic(job.path);
            Native => checkNative(job.path);
            Tests => checkTests(job.path);
        };
    }

    method(string?) checkMachine(job: Job, missing: string?) {
        let isTest = job.kind is Tests;
        if (missing == null) { return if (isTest) checkTests(job.path) else if (job.kind is Panic) checkPanic(job.path) else checkOk(job.path); }
        let r = gallopRun([if (isTest) "test" else "run", "--native", "${job.path}.gp"], [], "/dev/null");
        return if (r.code == 1 && r.out == "" && r.err.startsWith("gallop: pas encore en code machine : ${missing} (")) null
            else "code ${r.code}, attendu « pas encore en code machine : ${missing} », d'après tests/pas-encore.txt\n${r.err}";
    }

    // « gallop run » ou « gallop test », ses options, puis ce programme.
    method(string[]) running(command: string, path: string) {
        return [command, "--leak-check"] + (if (later == null) [] else ["--native"]) + ["${path}.gp"];
    }

    method(string?) checkOk(path: string) {
        let folder = createTempFolder()!;
        let words = running("run", path);
        for (let a in readLines("${path}.args") ?? []) { words.push(a.replace("$TMP", folder)); }
        // « exit » arrête le programme sans libérer les objets : ce n'est pas une fuite.
        let settings = if (fileExists("${path}.code")) ["ASAN_OPTIONS=detect_leaks=0"] else [];
        let r = gallopRun(words, settings, if (fileExists("${path}.in")) "${path}.in" else null);
        erase(folder);
        if (r.code != companion(path, "code", "0").trim().toInt()! || r.err != companion(path, "err", "")) {
            return "code ${r.code}\n${r.err}";
        }
        return different(companion(path, "out", ""), r.out);
    }

    method(string?) checkTests(path: string) {
        // Une vérification fausse ne libère pas les objets non plus : seuls comptent ceux que signale --leak-check. Et c'est à
        // gallop, pas à ASan, d'annoncer une récursion sans fin.
        let local = path.substring(root.length + 1, path.length);
        let r = gallopRun(running("test", local), ["ASAN_OPTIONS=detect_leaks=0:handle_segv=0"], null);
        let expected = companion(path, "out", "");
        if (r.code != (if (expected.contains("✗")) 1 else 0) || r.err != companion(path, "err", "")) {
            return "code ${r.code}\n${r.err}${r.out}";
        }
        return different(expected, r.out);
    }

    method(string?) checkPanic(path: string) {
        let marked = readLines("${path}.gp")!.find(l => l.contains("//! "))!;
        let expected = marked.split("//! ")[1].trim();
        // Un arrêt sur erreur ne libère pas les objets : ce n'est pas une fuite.
        let r = gallopRun(running("run", path), ["ASAN_OPTIONS=detect_leaks=0"], null);
        return if (r.code == 101 && r.err.contains(expected)) null else "code ${r.code}, attendu 101 et « ${expected} »\n${r.err}";
    }

    method(string?) checkErrors(path: string) {
        let r = gallopRun(["check", "${path}.gp"], [], null);
        if (r.code != 1) { return "code ${r.code} au lieu de 1\n${r.err}"; }
        let missing = marksIn("${path}.gp");
        for (let f in filesIn(path)) { missing.pushAll(marksIn(f)); }
        let extra: Mark[] = [];
        let lines = r.err.split('\n');
        for (let i, line in lines) {
            let place = if (i + 1 < lines.length) lines[i + 1].trim() else "";
            if (!line.startsWith("erreur: ") && !line.startsWith("attention: ") || !place.startsWith("--> ")) { continue; }
            let words = place.split(':');       // « --> dossier/fichier.gp:12:5 »
            let found = Mark {
                line: "${words[0].split('/').pop().replaceFirst("--> ", "")}:${words[words.length - 2]}",
                text: line.replaceFirst("erreur: ", "").replaceFirst("attention: ", "")
            };
            let known = missing.find(m => m.line == found.line && found.text.contains(m.text));
            if (known == null) { extra.push(found); } else { missing.removeAt(missing.indexOf(known)!); }
        }
        return if (missing.length + extra.length == 0) null else "manquantes : ${missing}\nen trop : ${extra}";
    }

    method(string?) checkNative(path: string) {
        let r = gallopRun(["run", "${path}.gp"], [], null);
        if (r.code != 1 || !r.err.contains("vérifiez ses blocs « extern »")) { return "code ${r.code}, attendu 1\n${r.err}"; }
        let found: string[int] = [];
        for (let line in r.err.split('\n')) {
            if (!line.startsWith("${path}.gp:")) { continue; }
            let words = line.substring(path.length + 4, line.length).split(": ");       // « 12:5: error: ce qui ne va pas »
            if (words.length < 3 || words[1] != "error" && words[1] != "fatal error") { continue; }
            let number = words[0].split(':')[0].toInt()!;
            found[number] = found.get(number, "") + words.slice(2, words.length).join(": ").replace("\\'", "'");
        }
        let missing: int[] = [];
        for (let i, line in readLines("${path}.gp")!) {
            if (!line.contains("//!")) { continue; }
            let said = found[i + 1];
            if (said == null || !said.contains(line.split("//!")[1].trim())) { missing.push(i + 1); }
            found.remove(i + 1);
        }
        return if (missing.length + found.length == 0) null
            else "lignes manquantes : ${missing}, en trop : ${found.keys()}\n${r.err}";
    }
}

method(string?) different(expected: string, got: string) {
    return if (got == expected) null else "sortie inattendue\n--- attendu\n${expected}--- obtenu\n${got}";
}

// Les lignes de ce fichier marquées « //! texte | texte ».
method(Mark[]) marksIn(path: string) {
    let marks: Mark[] = [];
    for (let i, line in readFile(path)!.split('\n')) {
        if (!line.contains("//!")) { continue; }
        for (let t in line.split("//!")[1].split('|')) { marks.push(Mark { line: "${path.split('/').pop()}:${i + 1}", text: t.trim() }); }
    }
    return marks;
}

// Les fichiers Gallop de ce dossier et de ceux qu'il contient ; aucun s'il n'existe pas.
method(string[]) filesIn(folder: string) {
    let found: string[] = [];
    for (let name in listFolder(folder) ?? []) {
        let path = "${folder}/${name}";
        if (folderExists(path)) { found.pushAll(filesIn(path)); }
        else if (name.endsWith(".gp")) { found.push(path); }
    }
    return found;
}

// Ce programme a-t-il plusieurs tâches ?
method(bool) hasTasks(path: string) {
    let text = readFile("${path}.gp")!;
    if (text.contains(".parallelMap(")) { return true; }
    for (let word in ["start(", "serve("]) {
        let parts = text.split(word);
        for (let i in 1..<parts.length) {
            let before = parts[i - 1];
            let isWhole = before == "" || !isWord(before[before.length - 1]);
            if (isWhole && parts[i] != "" && !parts[i].startsWith(" ") && !parts[i].startsWith("\n")) { return true; }
        }
    }
    return false;
}

method(bool) isWord(c: char) { return match (c) { 'a'..'z', 'A'..'Z', '0'..'9', '_' => true; else => false; }; }

method(int) main(args: string[]) {
    let words = args.filter(a => !a.startsWith("--"));
    if (words.length == 0) {
        eprintln("usage : gallop run tests/run.gp compilateur [--sanitize | --threads | --native] [filtre]");
        return 2;
    }
    let isThreaded = args.contains("--threads");
    let isMachine = args.contains("--native");
    let pattern = if (words.length > 1) words[1] else "";
    var runner = Runner { gallop: [fullPath(words[0]) ?? words[0]], root: fullPath("tests")!, settings: ["NO_COLOR=1", "LC_ALL=C.UTF-8"] };
    if (isMachine) {
        let later: string[string] = [];
        for (let line in readLines("tests/pas-encore.txt")!) {
            let name = line.split(' ')[0];
            if (!fileExists("tests/${name}.gp")) { eprintln("tests/pas-encore.txt : « ${name} » n'existe pas"); return 1; }
            later[name] = line.replaceFirst("${name} ", "");
        }
        runner.later = later;
    }
    if (args.contains("--sanitize")) {
        runner.settings.push("GALLOP_CFLAGS=-g -fsanitize=address,undefined -fno-sanitize-recover=all");
    }
    if (isThreaded) {
        runner.settings.push("GALLOP_CFLAGS=-O1 -g -fsanitize=thread");
        // Sur certains systèmes, il ne trouve pas sa place parmi des adresses tirées au hasard.
        if (Launch { command: ["setarch", "-R", "true"] }.run().code == 0) { runner.gallop.insert(0, "setarch"); runner.gallop.insert(1, "-R"); }
    }

    let jobs: Job[] = [];
    let folders = ["ok": Kind.Ok, "erreurs": Kind.Errors, "panique": Kind.Panic, "natif": Kind.Native, "essais": Kind.Tests];
    for (let folder, kind in folders) {
        for (let name in listFolder("tests/${folder}") ?? []) {
            let path = "${runner.root}/${folder}/${name}";
            if (!name.endsWith(".gp") || !path.contains(pattern)) { continue; }
            let job = Job { kind: kind, path: path.substring(0, path.length - 3) };
            if (isThreaded && !(kind == Kind.Ok && hasTasks(job.path)) || isMachine && (kind == Kind.Errors || kind == Kind.Native)) { continue; }
            jobs.push(job);
        }
    }
    var failed = 0;
    for (let i, problem in together(jobs, if (isThreaded) 2 else processors(), j => runner.check(j))) {
        if (problem == null) { continue; }
        failed++;
        println("ÉCHEC ${jobs[i].path.substring(runner.root.length + 1, jobs[i].path.length)}.gp\n    ${indented(problem)}");
    }
    println("${jobs.length - failed}/${jobs.length} tests réussis");
    return if (failed > 0 || jobs.length == 0) 1 else 0;
}
