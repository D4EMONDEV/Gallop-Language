// Les dépôts git d'où viennent les paquets, et leurs versions : la 1.2.0 porte l'étiquette v1.2.0.
import lexer;
import system;

struct Version {
    major: int;
    minor: int;
    patch: int;

    method(string) toString() { return "${major}.${minor}.${patch}"; }
    method(string) tag() { return "v${this}"; }

    method(bool) isAfter(other: Version) {
        if (major != other.major) { return major > other.major; }
        return if (minor != other.minor) minor > other.minor else patch > other.patch;
    }

    // Peut-elle remplacer celle-ci ? Un premier nombre différent annonce des changements qui gênent les programmes.
    method(bool) suits(wanted: Version) { return major == wanted.major && !wanted.isAfter(this); }
}

method(Version?) parseVersion(text: string) {
    let parts = text.split('.');
    if (parts.length != 3 || !parts.all(p => isNumber(p))) { return null; }
    return Version { major: parts[0].toInt()!, minor: parts[1].toInt()!, patch: parts[2].toInt()! };
}

private method(bool) isNumber(text: string) {
    if (text == "" || text.length > 9 || text.length > 1 && text[0] == '0') { return false; }
    for (let c in text) { if (!isDigit(c)) { return false; } }
    return true;
}

// La plus récente ; `like` : parmi celles qui peuvent remplacer celle-là.
method(Version?) latest(versions: Version[], like: Version?) {
    var best: Version? = null;
    for (let v in versions) { if ((like == null || v.suits(like)) && (best == null || v.isAfter(best))) { best = v; } }
    return best;
}

// De la plus récente à la plus ancienne.
method(Version[]) newestFirst(versions: Version[]) {
    let sorted: Version[] = [];
    var left = versions;
    while (let v = latest(left, null)) {
        sorted.push(v);
        left = left.filter(other => other != v);
    }
    return sorted;
}

private let MOST_SHOWN = 8;

// « 1.2.0, 1.1.0, 1.0.0 », ou les plus récentes s'il y en a trop.
method(string) listed(versions: Version[]) {
    let sorted = newestFirst(versions).map(v => string(v));
    let more = sorted.length - MOST_SHOWN;
    return if (more > 1) "${sorted.slice(0, MOST_SHOWN).join(", ")} et ${more} plus anciennes" else sorted.join(", ");
}

// Pour qui demande une version qui n'existe pas : celles qui existent. Vide s'il n'y en a aucune.
method(string) otherwise(versions: Version[]) {
    return if (versions.length == 0) "" else if (versions.length == 1) " ; la seule est la ${versions[0]}" else " ; choisis parmi ${listed(versions)}";
}

// --- Adresses -----------------------------------------------------------------------

// L'adresse complète de ce dépôt, ou null si ce n'en est pas une. « github.com/zoe/couleurs » suffit.
method(string?) addressOf(text: string) {
    for (let c in text) { if (c <= ' ' || c is '"' or '\\') { return null; } }
    let hasScheme = text.contains("://");
    if (!hasScheme) {
        let host = text.split('/')[0];
        let isShort = host.contains("@") && host.contains(":") && !host.startsWith("-");     // git@exemple.fr:zoe/couleurs
        if (isShort) { return text; }
        return if (host.contains(".") && !host.startsWith(".") && !host.startsWith("-") && text.length > host.length + 1) "https://${text}"
            else null;
    }
    let scheme = text.substring(0, text.indexOf("://")!);
    return if (["https", "ssh", "file"].contains(scheme) && text.length > scheme.length + 3) text else null;
}

// Pourquoi cette adresse, pourtant bien écrite, est refusée ; null si elle convient.
method(string?) whyNotAddress(text: string) {
    if (text.startsWith("http://")) { return "Cette adresse n'est pas protégée.\nSolution : écris « https:// »."; }
    if (text.startsWith("https://") && text.split('/')[2].contains("@")) {
        return "Un mot de passe ne s'écrit pas dans gallop.toml, que d'autres liront.\nSolution : retire ce qui précède « @ ».";
    }
    return if (addressOf(text) == null) "Ce n'est pas l'adresse d'un dépôt git.\nSolution : écris-la comme « https://exemple.fr/zoe/couleurs »." else null;
}

// Deux adresses du même dépôt ?
method(bool) isSameRepository(a: string, b: string) { return shortAddress(a) == shortAddress(b); }

private method(string) shortAddress(address: string) {
    var text = address;
    while (text.endsWith("/")) { text = text.substring(0, text.length - 1); }
    return if (text.endsWith(".git")) text.substring(0, text.length - 4) else text;
}

// Le dernier mot de cette adresse.
method(string) lastWord(address: string) { return shortAddress(address).replace(":", "/").split('/').pop(); }

// --- Commandes ----------------------------------------------------------------------

struct Output {
    isOk: bool;
    text: string;
    problem: string;    // pourquoi la commande a échoué, en une ligne
}

// Lance un programme et garde ce qu'il affiche.
method(Output) capture(program: string, args: string[]) {
    let folder = createTempFolder();
    if (folder == null) { return Output { isOk: false, text: "", problem: "impossible de créer un dossier temporaire ; vérifie TMPDIR" }; }
    let code = runInto(folder, program, args);
    let text = readFile("${folder}/out") ?? "";
    let errors = (readFile("${folder}/err") ?? "").split('\n').map(l => l.trim()).filter(l => l != "");
    deleteWholeFolder(folder);
    // git en écrit souvent plusieurs, dans la langue de l'ordinateur : « fatal: », « erreur : ». La première dit l'essentiel.
    let marked = errors.find(l => ["fatal", "error", "erreur"].any(word => l.startsWith(word)) && l.contains(": "));
    var problem = if (marked != null) marked.substring(marked.indexOf(": ")! + 2) else if (errors.length > 0) errors.pop() else "code ${code}";
    if (code == 127) { problem = "« ${program} » est introuvable.\nSolution : installe-le."; }
    return Output { isOk: code == 0, text: text, problem: problem };
}

method(Output) git(args: string[]) {
    let result = capture("git", args);
    return Output { isOk: result.isOk, text: result.text, problem: clearer(result.problem) };
}

// Pour un dépôt qu'il ne trouve pas, un site demande un nom et un mot de passe, au cas où il serait privé.
private method(string) clearer(problem: string) {
    return if (problem.contains("Username for") || problem.contains("Password for"))
        "il n'existe pas à cette adresse, ou il est privé et git ne sait pas s'y connecter" else problem;
}

// Dans ce dossier ; vide : le dossier courant.
method(Output) gitIn(folder: string, args: string[]) {
    return git(["-C", if (folder == "") "." else folder] + args);
}

// Les versions publiées dans ce dépôt, ou null après avoir noté pourquoi dans `problems`.
method(Version[]?) versionsOf(address: string, problems: string[]) {
    let found = git(["ls-remote", "--tags", "--refs", address]);
    if (!found.isOk) { problems.push(found.problem); return null; }
    return versionsIn(found.text);
}

// Chaque ligne donne un commit, puis refs/tags/v1.2.0.
private method(Version[]) versionsIn(text: string) {
    let versions: Version[] = [];
    for (let line in text.split('\n')) {
        let version = if (line.contains("refs/tags/v")) parseVersion(line.split('/').pop().trim().substring(1)) else null;
        if (version != null) { versions.push(version); }
    }
    return versions;
}

// Le commit dont ce dossier contient les fichiers ; null si ce n'est pas un dépôt que gallop a téléchargé.
method(string?) commitIn(folder: string) {
    let head = readFile("${folder}.git/HEAD")?.trim();
    return if (head == null || head.startsWith("ref:")) null else head;
}

// --- Tests --------------------------------------------------------------------------

test "lit et compare les versions" {
    check("${parseVersion("1.2.0")!}" == "1.2.0");
    check(["1.2", "1.2.3.4", "v1.2.3", "1.02.3", "1..3", "1.2.-3", "1.2.3-beta", "", "1.2.12345678901"].all(t => parseVersion(t) == null));
    let version = (text: string) => parseVersion(text)!;
    check(version("1.10.0").isAfter(version("1.9.9")));
    check(version("2.0.0").isAfter(version("1.9.9")));
    check(version("1.2.3").isAfter(version("1.2.2")));
    check(!version("1.2.3").isAfter(version("1.2.3")));
    check(version("1.2.3").suits(version("1.2.3")));
    check(version("1.3.0").suits(version("1.2.3")));
    check(!version("1.2.2").suits(version("1.2.3")));
    check(!version("2.0.0").suits(version("1.2.3")));
    check(version("1.2.3").tag() == "v1.2.3");
    let all = versionsIn("abc\trefs/tags/v1.2.0\ndef\trefs/tags/v1.10.0\n012\trefs/tags/v2.0.0-beta\n345\trefs/tags/autre\n678\trefs/tags/v2.0.1\n");
    check("${all}" == "[1.2.0, 1.10.0, 2.0.1]");
    check("${latest(all, null)!}" == "2.0.1");
    check("${latest(all, all[0])!}" == "1.10.0");
    check(latest([], null) == null);
}

test "reconnaît l'adresse d'un dépôt" {
    check((addressOf("https://exemple.fr/zoe/couleurs") ?? "") == "https://exemple.fr/zoe/couleurs");
    check((addressOf("exemple.fr/zoe/couleurs") ?? "") == "https://exemple.fr/zoe/couleurs");
    check((addressOf("git@exemple.fr:zoe/couleurs.git") ?? "") == "git@exemple.fr:zoe/couleurs.git");
    check((addressOf("ssh://git@exemple.fr/zoe/couleurs") ?? "") == "ssh://git@exemple.fr/zoe/couleurs");
    for (let text in ["../outils", "outils", "couleurs.gp", "/a.b/c", "http://exemple.fr/a", "ext::sh -c x", "--upload-pack=x", "-a.b/c",
        "-x@a:b", "https://", "https://a b", "", "ftp://a.b/c"]) {
        check(addressOf(text) == null);
    }
    check(whyNotAddress("https://exemple.fr/zoe/couleurs") == null);
    check(whyNotAddress("https://zoe:secret@exemple.fr/a") != null);
    check(whyNotAddress("http://exemple.fr/a") != null);
    check(isSameRepository("https://exemple.fr/a/b.git", "https://exemple.fr/a/b/"));
    check(!isSameRepository("https://exemple.fr/a/b", "https://exemple.fr/a/c"));
    check(lastWord("https://exemple.fr/zoe/couleurs.git") == "couleurs");
    check(lastWord("git@exemple.fr:couleurs") == "couleurs");
}

test "explique un dépôt introuvable" {
    check(clearer("could not read Username for 'https://exemple.fr': terminal prompts disabled").startsWith("il n'existe pas à cette adresse"));
    check(clearer("autre chose") == "autre chose");
}

test "garde ce qu'affiche un programme" {
    if (!ON_WINDOWS) { check(capture("printf", ["%s-%s", "a b", "$c"]).text == "a b-$c"); }
    let shell = (script: string) => if (ON_WINDOWS) capture("cmd", ["/c", script]) else capture("sh", ["-c", script]);
    let ok = shell("echo a b");
    check(ok.isOk);
    check(ok.text.trim() == "a b");
    let bad = shell("echo avant >&2&& echo fatal: pourquoi >&2&& echo fin >&2&& exit 3");
    check(!bad.isOk);
    check(bad.problem == "pourquoi");
    check(shell("exit 3").problem == "code 3");
    check(capture("gallop-absent", []).problem == "« gallop-absent » est introuvable.\nSolution : installe-le.");
}
