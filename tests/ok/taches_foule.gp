// Des milliers de tâches et de messages, et des objets recopiés en grand nombre.
class Noeud { let nom: string; var suivant: Noeud? = null; weak var avant: Noeud? = null; let t: int[] = []; }
exception Rate { n: int; }
enum Forme { Rond(r: int), Texte(s: string), Vide }

method(int) fib(n: int) { return if (n < 2) n else fib(n - 1) + fib(n - 2); }
method(Noeud) liste(n: int) {
    let tete = Noeud { nom: "tete" };
    var dernier = tete;
    for (let i in 1..n) {
        let x = Noeud { nom: "n${i}" };
        x.avant = dernier;
        x.t.pushAll([i, i * 2]);
        dernier.suivant = x;
        dernier = x;
    }
    return tete;
}
method(int) somme(n: Noeud) {
    var total = 0;
    var x: Noeud? = n;
    while (x != null) {
        total += x!.t.sum() + x!.nom.length;
        if (x!.avant != null) { total += x!.avant!.nom.length; }
        x = x!.suivant;
    }
    return total;
}
method main() {
    // 1. dix mille petites tâches
    let taches: Task<int>[] = [];
    for (let i in 0..<10000) { taches.push(start(() => i * 2)); }
    println(taches.map(t => t.wait()).sum());
    // 2. une chaîne de canaux
    let premier = Channel<string>();
    var entree = premier;
    for (let i in 0..<50) {
        let a = entree;
        let b = Channel<string>(4);
        start(() => { for (let m in a) { b.send(m + "."); } b.close(); });
        entree = b;
    }
    let source = premier;
    start(() => { for (let i in 0..<500) { source.send("m${i}"); } source.close(); });
    var longueur = 0; var recus = 0;
    for (let m in entree) { longueur += m.length; recus++; }
    println("${recus} ${longueur}");
    // 3. des listes chaînées recopiées
    let l = liste(3000);
    let r = [1, 2, 3, 4, 5, 6, 7, 8].parallelMap(k => somme(l) * k);
    println(r);
    let listes: Noeud[] = [];
    for (let i in 1..200) { listes.push(liste(i)); }
    println(listes.parallelMap(n => somme(n)).sum());
    // 4. des erreurs
    var rates = 0;
    let e: Task<int>[] = [];
    for (let i in 0..<2000) { e.push(start(() => { if (i % 3 == 0) { throw Rate { n: i }; } return i; })); }
    for (let t in e) { try { t.wait(); } catch (x: Rate) { rates += x.n; } }
    println(rates);
    // 5. des enums, des dictionnaires
    let d: Forme[string] = [];
    for (let i in 0..<300) { d["k${i}"] = if (i % 3 == 0) Forme.Rond(i) else if (i % 3 == 1) Forme.Texte("t${i}") else Forme.Vide; }
    let tt = start(() => {
        var n = 0;
        for (let k, f in d) { match (f) { Rond(r) => n += r; Texte(s) => n += s.length; Vide => n++; } }
        d["autre"] = Forme.Vide;
        return d;
    });
    println("${tt.wait().length} ${d.length}");
    // 6. on arrête : chacune est coupée dans son attente, ou sort d'elle-même si la demande arrive juste après
    let arrets: Task<int>[] = [];
    for (let i in 0..<300) { arrets.push(start(() => { while (!isCancelled()) { sleep(0.001); } return 1; })); }
    for (let t in arrets) { t.cancel(); }
    var n = 0;
    for (let t in arrets) { try { n += t.wait(); } catch (x: TaskCancelled) { n++; } }
    println(n);
    println([20, 21, 22, 23].parallelMap(x => fib(x)));
}
