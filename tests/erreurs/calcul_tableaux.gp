// sum, min et max ne connaissent que les nombres.
struct P { x: int; }
method g(t: int[], u: int?[], s: string[], p: P[], g: int[3][2], d: int[string]) {
    println(u.sum()); //! « sum » additionne des nombres, pas des « int? » ; obtenez-les d'abord avec map(x => ...)
    println(s.min()); //! « min » compare des nombres, pas des « string »
    println(p.max()); //! « max » compare des nombres, pas des « P »
    println(g.sum()); //! « sum » additionne des nombres, pas des « int[2] »
    println(t.max()); //! une valeur de type « int? » ne peut pas être affichée
    println(t.sum(1)); //! « sum » attend 0 argument, 1 reçu
    let k: int = t.min(); //! « int » attendu, mais cette valeur peut être null
    println(d.max()); //! « int[string] » n'a pas de méthode « max »
    let i: int = [1.5].sum(); //! « int » attendu, « double » reçu
    println(max(inconnu, "a")); //! nom inconnu « inconnu » | « max » attend un nombre, pas « string »
    println(p.map(q => q.x).sum() + g[0].sum());
}
