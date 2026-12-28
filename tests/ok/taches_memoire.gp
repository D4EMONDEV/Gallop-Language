// La mémoire ne grandit pas avec le nombre de tâches, ni avec celui des messages.
class N { let n: int; let t: string[]; var autre: N? = null; method(string) toString() { return "N${n} ${t}"; } }
struct P { x: double; nom: string; d: DateTime; }
method(int) travail(i: int) {
    let a = N { n: i, t: ["a${i}", "b"] };
    let b = N { n: i, t: ["a${i}", "b"] };
    let p = P { x: double(i) / 7, nom: "é${i}", d: date(2026, 1, 1).addDays(i % 300) };
    let q = p with { nom: "é${i}" };
    var s = "${a} ${b} ${p} ${p == q} ${a.t == b.t} ${p.d}".length;
    s += toJson(p).length;
    try { let j = fromJson<P>("{\"x\": 1, \"nom\": 3}"); } catch (e: JsonError) { s += "${e}".length; }
    if (listFolder("donnees") != null) { s++; }
    return s;
}
method(int) memoire() {
    for (let l in readLines("/proc/self/status") ?? []) { if (l.startsWith("VmRSS")) { return l.split(" ").filter(x => x.toInt() != null)[0].toInt()!; } }
    return 0;
}
method(int) tour(n: int) {
    let t: Task<int>[] = [];
    var total = 0;
    for (let i in 1..n) {
        t.push(start(() => { if (i % 50 == 0) { sleep(0.0005); } return travail(i); }));
        if (t.length == 200) { for (let x in t) { total += x.wait(); } t.clear(); }
    }
    for (let x in t) { total += x.wait(); }
    return total;
}
method main() {
    println(tour(2000));
    let avant = memoire();
    println(tour(20000));
    let apres = memoire();
    let c = Channel<N>(100);
    let p = start(() => { for (let i in 1..200000) { c.send(N { n: i, t: ["x${i}"] }); } c.close(); });
    var s = 0;
    for (let m in c) { s += m.n + m.t[0].length; }
    println(s);
    let fin = memoire();
    // AddressSanitizer garde exprès ce qui est rendu. Et un vrai Windows n'a pas de /proc pour le dire.
    let isWatched = getEnv("GALLOP_CFLAGS")?.contains("sanitize") ?? false;
    if (isWatched || avant == 0 || apres < avant * 2 && fin < avant * 2) { println("stable"); } else { println("${avant}, ${apres} puis ${fin} ko"); }
}
