// De grands tableaux de taille fixe : Windows n'agrandit la pile que page par page.
struct Gros { a: int[3000]; b: int; }

method(int) remplit(n: int) {
    var t = [n; 2000];
    t[1999] = n + 1;
    return if (n == 0) 0 else remplit(n - 1) + t[0] - t[1998] + t[1999] - n;
}
method(Gros) fait(n: int) { return Gros { a: [n; 3000], b: n }; }

method main() {
    println(remplit(300));
    var s = 0;
    for (let i in 1..5) { let g = fait(i); s += g.a[2999] + g.b; }
    println(s);
    println(start(() => remplit(300)).wait());
}
