// t.last() : le dernier élément, sans le retirer.
class J { let nom: string; }
method main() {
    let t = [1, 2, 3]; println(t.last()); t.push(9); println(t.last()); println(t.length);
    let f: string[3] = ["a", "b" + "${t.length}", "c${t[0]}"]; println(f.last());
    let js = [J { nom: "x" }, J { nom: "y" }]; println(js.last().nom); let garde = js.last(); js.clear(); println(garde.nom);
    let n: int?[] = [null, 4, null]; println(n.last() ?? -1);
    let m = [[1], [2, 3]]; m.last().push(4); println(m);
    let mots = ["un"];
    for (let i in 0..<3) { mots.push(mots.last() + "!"); }
    println(mots);
    let paires = [(x: int) => x + 1, (x: int) => x * 2];
    println(paires.last()(21));
    println([1.5, 2.5].map(x => [x, -x]).last().last());
}
