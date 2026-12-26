// Chercher un nom dans tous les fichiers d'un projet, même ceux que l'on n'a pas ouverts.
import outline;
import source;
import workspace;

struct Found {
    path: string;
    name: string;
    entry: Entry;
    span: Span;
    container: string;      // son type, ou son fichier
}

private let MOST = 500;

// Les types, les méthodes et les constantes dont le nom contient ces lettres, dans cet ordre : « nvj » trouve nouveauJeu.
method(Found[]) search(w: Workspace, files: string[], letters: string) {
    let found: Found[] = [];
    let wanted = letters.trim().toLower();
    for (let path in files) {
        let place = path.split('/').pop();
        for (let i in w.file(path)?.outline() ?? []) {
            add(found, path, i, if (i.host != "") i.host else place, wanted);
            for (let child in i.children) { add(found, path, child, i.name, wanted); }
        }
    }
    found.sortBy(f => rankOf(f.name.toLower(), wanted));
    return found.slice(0, min(found.length, MOST));
}

private method add(found: Found[], path: string, i: Item, container: string, wanted: string) {
    let isSkipped = match (i.entry) { Field, Case, Constructor, Test => true; else => false; };
    if (!isSkipped && isIn(wanted, i.name.toLower())) {
        found.push(Found { path: path, name: i.name, entry: i.entry, span: i.nameSpan, container: container });
    }
}

// D'abord le nom exact, puis ceux qui commencent ainsi, puis ceux qui contiennent ces lettres d'affilée.
private method(int) rankOf(name: string, wanted: string) {
    return if (name == wanted) 0 else if (name.startsWith(wanted)) 1 else if (name.contains(wanted)) 2 else 3;
}

private method(bool) isIn(letters: string, name: string) {
    var at = 0;
    for (let c in name) { if (at < letters.length && letters[at] == c) { at++; } }
    return at == letters.length;
}

test "cherche un nom" {
    let w = Workspace { };
    w.openFiles["/a/jeu.gp"] = "class Jeu { let nom: string; method nouveauTour() { } }\nlet TOURS = 3;\nmethod tour() { }\ntest \"tour\" { }\n";
    let names = (letters: string) => search(w, ["/a/jeu.gp"], letters).map(f => "${f.container}.${f.name}");
    check(names("tour") == ["jeu.gp.tour", "jeu.gp.TOURS", "Jeu.nouveauTour"]);
    check(names("nvt") == ["Jeu.nouveauTour"]);
    check(names("NVT") == ["Jeu.nouveauTour"]);
    check(names("nom") == []);
    check(names("").length == 4);
}
