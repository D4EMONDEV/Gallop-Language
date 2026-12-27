// map et filter réservent la place de leur résultat : il est le même si la fonction change le tableau de départ, ou si une erreur l'interrompt.
struct Point { x: int; y: double; }
struct Nomme { nom: string; n: int; }
class Bruit { let n: int; destructor() { println("fin ${n}"); } }
exception Stop { }

method main() {
    for (let n in [0, 1, 3, 4, 5, 100]) {
        let t: int[] = [];
        for (let i in 0..<n) { t.push(i * 7 % 10); }
        let m = t.map(x => x * 2);
        let f = t.filter(x => x > 4);
        m.push(-1); f.push(-2); m.insert(0, -3); f.insert(0, -4);           // il reste un tableau comme les autres
        println("${n} ${m.slice(0, min(8, m.length))} ${f.slice(0, min(8, f.length))} ${m.length} ${f.length}");
        println("${t.map(x => x > 4).length} ${t.map(x => Point { x: x, y: x / 2.0 }).filter(p => p.y > 3).length} ${t.map(x => "${x}").filter(s => s != "7").join("").length}");
    }
    println(['a', 'é', 'b'].filter(c => c != 'a').map(c => c.toUpper()));
    println([true, false, true].filter(b => b).length);

    // La fonction allonge le tableau, ou le vide.
    let grandit = [1, 2, 3];
    println(grandit.map(x => { if (grandit.length < 20) { grandit.push(x + 10); } return x; }));
    println(grandit.filter(x => { if (grandit.length < 50) { grandit.push(x); } return x % 2 == 1; }));
    let fond = [1, 2, 3, 4, 5, 6];
    println(fond.map(x => { if (x % 2 == 0) { fond.pop(); } return x * 10; }));
    let vide = [1, 2, 3];
    println("${vide.filter(x => { vide.clear(); return true; })} ${vide}");
    let mots = ["un", "deux", "trois"];
    println(mots.map(m => { if (mots.length < 12) { mots.push(m + "!"); } return Nomme { nom: m, n: m.length }; }).length);

    // Une erreur en chemin.
    let faux = (n: int) => { if (n == 3) { throw Stop { }; } return n; };
    try { println([1, 2, 3, 4].map(x => faux(x))); } catch (e: Stop) { println("arrêt"); }
    try { println([1, 2, 3, 4].filter(x => faux(x) > 1)); } catch (e: Stop) { println("arrêt"); }
    try { println([1, 2, 3, 4].map(x => Bruit { n: faux(x) }).length); } catch (e: Stop) { println("arrêt"); }
    println([1, 2, 5].map(x => Bruit { n: x }).filter(b => b.n > 1).length);
}
