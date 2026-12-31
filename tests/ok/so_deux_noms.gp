// Une bibliothèque a deux noms : un sous Linux, et un sous Windows. Le même programme se fait pour les deux.
extern "libc.so.6" or "msvcrt.dll" {
    struct Division { quotient: int32; reste: int32; }
    method(int64) strlen(text: string);
    method(int32) abs(n: int32);
    method(Division) div(a: int32, b: int32);
    method(string?) getenv(name: string);
    method qsort(t: int32[], n: int64, size: int64, by: (int64, int64) => int32);
}

// Des nombres à virgule, seuls ou mêlés aux autres : chaque système a ses propres règles.
extern "libm.so.6" or "msvcrt.dll" {
    method(double) ldexp(x: double, n: int32);
    method(double) pow(x: double, y: double);
    method(double) fabs(x: double);
    method(float) sqrtf(x: float);
}

class Tri {
    static var count: int = 0;
    static method(int) compare(a: int, b: int) { Tri.count++; return if (a < b) -1 else if (a > b) 1 else 0; }
    static method(int) countFor(t: int[]) { count = 0; qsort(t, t.length, 4, (a, b) => Tri.compare(a, b)); return count; }
}

method main() {
    println("${strlen("été")} ${abs(-12)} ${div(17, 5)} ${div(-17, 5).reste}");
    println("${ldexp(1.5, 4)} ${pow(2.0, 0.5)} ${fabs(-0.25)} ${sqrtf(16.0)}");
    println(getenv("GALLOP_QUI_N_EXISTE_PAS") ?? "rien");
    let t = [5, 3, 9, 1];
    qsort(t, 4, 4, (a, b) => Tri.compare(a, b));
    println("${t.length} ${Tri.count > 0} ${t.sum()}");
    println([1, 2, 3, 4].parallelMap(n => abs(-n) + strlen("tâche ${n}")));
    let all = (2..6).map(n => start(() => {         // chaque tâche a son propre compte
        let u = (1..n).toArray();
        return "${Tri.countFor(u) >= n - 1} ${u.sum()}";
    }));
    println(all.map(x => x.wait()));
}
