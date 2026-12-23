enum Forme { Rond(r: double), Vide }
class P {
    let nom: string = "a" + 'b';
    var n: float = 2;
    method(int) f(x: int) { return x; }
    method essai() {
        var total = 0;
        let g = f;
        let h = [3, 4.5].map(x => x * 2);
        [1, 2].filter(estPair).sort();
        let k: (int) => double? = x => { total += x; return if (x > 1) x else null; };
        match (Forme.Rond(1)) { Rond(r) => println(r + total + g(1)); Vide => { return; } }
        for (let c in nom) { n += 1; if (c == 'a') { break; } else { continue; } }
        this.f(h.length);
    }
}
private method(bool) estPair(x: int) { return x % 2 == 0; }
method main() { P { nom: "x" }.essai(); while (true) { } }
