// Les bibliothèques déjà compilées du système, comme libz.so.1 ou SDL3.dll : où elles sont, et les noms que l'on peut y utiliser.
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

// De même pour une bibliothèque de Windows, parmi celles du système.
method(string?) findDll(name: string) {
    let place = "${(getEnv("SystemRoot") ?? return null).replace("\\", "/")}/System32/${name}";
    return if (fileExists(place)) place else null;
}

// Ce qui reste de libz.so.1, de pont.c ou de SDL3.dll : z, pont, SDL3. Pour en proposer un autre nom.
method(string) plainName(file: string) {
    let name = file.substring(0, file.indexOf(".so") ?? file.lastIndexOf('.') ?? file.length);
    return if (name.startsWith("lib") && name.length > 3) name.substring(3) else name;
}

// Le nom que cette bibliothèque de Linux a sans doute sous Windows.
method(string) dllLike(file: string) {
    let name = plainName(file);
    return match (name) { "c", "m" => "msvcrt"; "z" => "zlib1"; "vulkan" => "vulkan-1"; "GL" => "opengl32"; else => name; } + ".dll";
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
    if (head[0] == 0x4D && head[1] == 0x5A) { return exportedByDll(path, head.littleIntAt(60, 4)); }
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

// Dans une DLL, une adresse se compte à partir du début du programme en mémoire : chaque partie du fichier dit où elle y va.
private method(Exported[string]?) exportedByDll(path: string, start: int) {
    let head = readBytes(path, start, 264);
    if (head == null || head.length < 264 || head.littleIntAt(0, 4) != 0x4550 || head.littleIntAt(4, 2) != 0x8664) { return null; }
    let count = head.littleIntAt(6, 2);
    let parts = readBytes(path, start + 24 + head.littleIntAt(20, 2), count * 40) ?? return null;
    if (parts.length < count * 40) { return null; }
    let partAt = (address: int) => (0..<count).map(i => i * 40).find(p => address >= parts.littleIntAt(p + 12, 4) && address < parts.littleIntAt(p + 12, 4) + max(parts.littleIntAt(p + 8, 4), parts.littleIntAt(p + 16, 4)));
    let from = head.littleIntAt(136, 4);
    let part = partAt(from) ?? return null;
    let table = readBytes(path, from - parts.littleIntAt(part + 12, 4) + parts.littleIntAt(part + 20, 4), head.littleIntAt(140, 4)) ?? return null;
    if (table.length < 40) { return null; }
    let places = table.littleIntAt(28, 4) - from; let names = table.littleIntAt(32, 4) - from; let ranks = table.littleIntAt(36, 4) - from;
    let found: Exported[string] = [];
    for (let i in 0..<table.littleIntAt(24, 4)) {
        if (names + i * 4 + 4 > table.length || ranks + i * 2 + 2 > table.length) { return null; }
        let text = table.littleIntAt(names + i * 4, 4) - from;
        let place = places + table.littleIntAt(ranks + i * 2, 2) * 4;
        if (text < 0 || text >= table.length || place < 0 || place + 4 > table.length) { return null; }
        var end = text;
        while (end < table.length && table[end] != 0) { end++; }
        let owner = partAt(table.littleIntAt(place, 4));
        let isCode = owner == null || owner == part || (parts.littleIntAt(owner + 36, 4) & 0x20000000) != 0;    // ou renvoyée à une autre DLL
        found[table.slice(text, end).toText() ?? ""] = if (isCode) Exported.Function else Exported.Variable;
    }
    return found;
}

test "tire un nom simple de celui d'une bibliothèque" {
    check(plainName("libz.so.1") == "z" && plainName("SDL3.dll") == "SDL3" && plainName("pont.c") == "pont" && plainName("lib.so") == "lib");
    check(dllLike("libSDL3.so.0") == "SDL3.dll" && dllLike("libm.so.6") == "msvcrt.dll");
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
