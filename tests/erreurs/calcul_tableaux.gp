// sum, min et max ne connaissent que les nombres.
struct P { x: int; }
method g(t: int[], u: int?[], s: string[], p: P[], g: int[3][2], d: int[string]) {
    println(u.sum()); //! « sum » additionne des nombres, pas des « int? ». Solution : obtiens-les d'abord avec « map(x => ...) ».
    println(s.min()); //! « min » compare des nombres, pas des « string ». Solution : obtiens-les d'abord avec « map(x => ...) ».
    println(p.max()); //! « max » compare des nombres, pas des « P ». Solution : obtiens-les d'abord avec « map(x => ...) ».
    println(g.sum()); //! « sum » additionne des nombres, pas des « int[2] ». Solution : obtiens-les d'abord avec « map(x => ...) ».
    println(t.max()); //! Je ne sais pas afficher un « int? ». Solution : teste d'abord qu'il n'est pas null, ou donne une autre valeur avec « ?? ».
    println(t.sum(1)); //! « sum » attend 0 argument, et tu en donnes 1.
    let k: int = t.min(); //! Pour la variable « k », j'attendais un « int », mais cette valeur, de type « int? », est peut-être null. Solution : teste-la en la nommant, « if (let x = ...) », ou utilise « ?? » ou « ! ».
    println(d.max()); //! « int[string] » n'a pas de méthode « max ».
    let i: int = [1.5].sum(); //! Pour la variable « i », j'attendais un « int », et tu donnes un « double ». Solution : convertis-le avec « int(...) ».
    println(max(inconnu, "a")); //! Je ne connais pas le nom « inconnu ». | « max » attend un nombre, et tu donnes un « string ».
    println(p.map(q => q.x).sum() + g[0].sum());
}
