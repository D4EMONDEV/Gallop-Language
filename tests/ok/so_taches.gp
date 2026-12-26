// Plusieurs tâches appellent la même bibliothèque.
extern "libz.so.1" { method(uint32) crc32(debut: int, texte: string, n: int); }
extern "libc.so.6" {
    struct Nombre { n: int32; }
    method qsort(t: int32[], n: int, taille: int, f: (Nombre?, Nombre?) => int);
}

method(int) resume(n: int) {
    var total = 0;
    for (let i in 0..<2000) { total ^= crc32(i, "tâche ${n}", 7); }
    return total;
}

method(int[]) range(n: int) {
    let t = [for_(n), 3, 1, 2];
    qsort(t, t.length, 4, (a, b) => a!.n - b!.n);
    return t;
}
method(int) for_(n: int) { return n % 5; }

method main() {
    let seul = [1, 2, 3, 4].map(n => resume(n));
    let ensemble = [1, 2, 3, 4].map(n => start(() => resume(n))).map(t => t.wait());
    println(seul == ensemble);
    println([5, 6, 7].map(n => start(() => range(n))).map(t => t.wait()));
}
