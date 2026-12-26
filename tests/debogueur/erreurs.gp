exception Vide { }
exception Trop { n: int; pourquoi: string; }

method lance(n: int) {
    if (n > 5) { throw Trop { n: n, pourquoi: "grand" }; }  // lance
    println("bien ${n}");
}
method attrape(n: int) {
    try { lance(n); }
    catch (e: Trop) { println("attrapé ${e.n}"); }          // attrape
}
method relance() {
    try { lance(7); }
    catch (e: Trop) { throw Vide { }; }                     // relance
}
method autre() {
    try { lance(8); }                                       // autre
    catch (e: Vide) { println("jamais"); }
}

method main(args: string[]) {
    attrape(1);
    attrape(6);
    try { relance(); } catch (e) { println("tout"); }
    try { autre(); } finally { println("finally"); }
}
