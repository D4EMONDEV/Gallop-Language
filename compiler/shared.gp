// Les bibliothèques déjà compilées du système, comme libz.so.1 : où elles sont, et les noms que l'on peut y utiliser.
//
// Une telle bibliothèque ne dit rien de ses fonctions, sinon leur nom. C'est assez pour signaler une faute de frappe avant de lancer le
// programme.

import frame;

enum Exported { Function, Variable }

// Ce que l'on lit dans un fichier .h, et qui n'est pas dans la bibliothèque.
method(string) whyNoConstants(name: string) { return capital(noConstants(name)); }

method(string) noConstants(name: string) {
    return "une bibliothèque ne contient pas les constantes de son fichier .h.\nSolution : écris « let ${name} = 1; », avec sa valeur, en dehors de ce bloc.";
}

// Le chemin de cette bibliothèque sur cet ordinateur, cherchée comme le fera Linux au départ du programme ; null si elle n'y est pas.
method(string?) findShared(name: string) {
    let places = (getEnv("LD_LIBRARY_PATH") ?? "").split(':').filter(p => p != "").map(p => "${p}/${name}");
    // Les chemins de toutes les bibliothèques installées sont dans ce fichier, au milieu d'autres octets.
    let known = (readFile("/etc/ld.so.cache") ?? "").split('\0').filter(p => p.startsWith("/") && p.endsWith("/${name}"));
    let usual = ["/lib64", "/usr/lib64", "/lib", "/usr/lib", "/lib/x86_64-linux-gnu", "/usr/lib/x86_64-linux-gnu", "/lib/aarch64-linux-gnu", "/usr/lib/aarch64-linux-gnu"]
        .map(p => "${p}/${name}");
    return (places + known + usual).find(isShared);
}

// Une bibliothèque pour les programmes de 64 bits, et non de 32 : ses noms sont alors les mêmes avec chaque processeur.
private method(bool) isShared(path: string) {
    let head = readBytes(path, 0, 20);
    return head != null && head.length == 20 && head.littleIntAt(0, 4) == 0x464C457F && head[4] == 2 && head.littleIntAt(16, 2) == 3
        && head.littleIntAt(18, 2) is 62 or 183;
}

// Les noms que cette bibliothèque met à la disposition des programmes ; null si on ne peut pas les lire.
method(Exported[string]?) exportedBy(path: string) {
    let head = readBytes(path, 0, 64);
    if (head == null || head.length < 64) { return null; }
    let size = head.littleIntAt(58, 2);
    let count = head.littleIntAt(60, 2);
    let sections = readBytes(path, head.littleIntAt(40, 8), size * count);
    if (sections == null || size < 64 || sections.length < size * count) { return null; }
    let partOf = (section: int) => readBytes(path, sections.littleIntAt(section * size + 24, 8), sections.littleIntAt(section * size + 32, 8)) ?? [];
    for (let i in 0..<count) {
        if (sections.littleIntAt(i * size + 4, 4) != 11) { continue; }      // la table des noms utiles aux programmes
        let table = partOf(i);
        let texts = partOf(sections.littleIntAt(i * size + 40, 4));
        let found: Exported[string] = [];
        for (var at = 0; at + 24 <= table.length; at += 24) {
            if (table.littleIntAt(at + 6, 2) == 0) { continue; }            // elle s'en sert, mais il vient d'une autre
            let kind = table[at + 4] & 15;
            let start = table.littleIntAt(at, 4);
            var end = start;
            while (end < texts.length && texts[end] != 0) { end++; }
            if (end > start) { found[texts.slice(start, end).toText() ?? ""] = if (kind is 1 or 6) Exported.Variable else Exported.Function; }
        }
        return found;
    }
    return null;
}

test "trouve les noms d'une bibliothèque" {
    if (getEnv("SystemRoot") != null && findShared("libc.so.6") == null) { return; }     // un vrai Windows n'en a pas ; Wine montre celles de Linux
    let path = findShared("libc.so.6")!;
    let names = exportedBy(path)!;
    check(names["strlen"] == Exported.Function);
    check(names["stdout"] == Exported.Variable);
    check(names["strlenn"] == null);
    check(findShared("libabsente.so.1") == null);
    check(exportedBy("/etc/passwd") == null);
}
