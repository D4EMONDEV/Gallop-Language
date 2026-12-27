// Des canaux de toutes sortes, et beaucoup d'envois et de réceptions mêlés : aucun message perdu, aucun en double, et chacun dans l'ordre.
struct Paire { a: int; b: bool; }
struct Lot { nom: string; n: int; t: int[]; }
struct Vide { }
class Boite { let nom: string; var suivante: Boite? = null; destructor() { println("fin de ${nom}"); } }
class Simple { let n: int; }
enum Forme { Rond(r: int), Texte(s: string), Vide }
enum Sens { Nord, Sud }

method(bool) essai(senders: int, receivers: int, size: int, count: int, pause: bool) {
    let c = if (size == 0) Channel<Lot>() else Channel<Lot>(size);
    let fini = Channel<bool>();
    let envois: Task<bool>[] = [];
    for (let s in 0..<senders) {
        envois.push(start(() => {
            for (let i in 0..<count) {
                if (pause && random(1..20) == 1) { sleep(0.0001); }
                if (!c.send(Lot { nom: "e${s}", n: i, t: [s, i] })) { return false; }
            }
            return true;
        }));
    }
    let recus: Task<Lot[]>[] = [];
    for (let r in 0..<receivers) {
        recus.push(start(() => {
            let tout: Lot[] = [];
            if (r % 3 == 0) { for (let m in c) { tout.push(m); } }
            else if (r % 3 == 1) { while (let m = c.receive()) { tout.push(m); } }
            else {
                while (true) {
                    let m = c.receive(0.0002);
                    if (m != null) { tout.push(m); continue; }
                    if (fini.receive(0) != null) { while (let x = c.receive()) { tout.push(x); } break; }
                }
            }
            return tout;
        }));
    }
    if (!envois.all(t => t.wait())) { return false; }
    c.close();
    fini.send(true);
    let vus: int[string] = [];
    var total = 0;
    for (let i, r in recus) {
        var tout: Lot[] = [];
        tout = r.wait();
        let derniers: int[string] = [];
        for (let m in tout) {
            if ((derniers[m.nom] ?? -1) >= m.n || m.t != [m.nom.substring(1).toInt()!, m.n]) { println("désordre ${m}"); return false; }
            derniers[m.nom] = m.n;
            let k = "${m.nom} ${m.n}";
            if (vus[k] != null) { println("double ${k}"); return false; }
            vus[k] = 1;
            total++;
        }
    }
    if (total != senders * count) { println("${total} au lieu de ${senders * count}"); }
    return total == senders * count;
}

// Les mêmes messages, sortis de trois façons.
method passe<T>(nom: string, messages: T[]) {
    let c = Channel<T>();
    let relais = Channel<T>(2);
    let t = start(() => { for (let m in c) { relais.send(m); } relais.close(); });
    for (let m in messages) { c.send(m); }
    c.close();
    let premiers: T?[] = [relais.receive(), relais.receive(5)];
    let reste: T[] = [];
    for (let m in relais) { reste.push(m); }
    println("${nom} : ${premiers} ${reste} ${relais.receive() == null} ${relais.receive(0) == null} ${c.send(messages[0])}");
}

method main() {
    passe("int", [1, -2, 3, 4]);
    passe("bool", [true, false, true]);
    passe("char", ['é', 'a', '🐎']);
    passe("double", [1.5, -0.0, 1e300]);
    passe("string", ["un", "", "trois", "quatre" + "!"]);
    let trous: int?[] = [null, 0, null, 7];
    passe("int?", trous);
    let absents: string?[] = [null, "", "x"];
    passe("string?", absents);
    passe("Paire", [Paire { a: 1, b: true }, Paire { a: 2, b: false }, Paire { a: 3, b: true }]);
    passe("Vide", [Vide { }, Vide { }, Vide { }]);
    passe("Sens", [Sens.Sud, Sens.Nord, Sens.Sud]);
    passe("Forme", [Forme.Rond(3), Forme.Texte("t"), Forme.Vide]);
    passe("int[]", [[1, 2], [], [3]]);
    passe("int[string]", [["a": 1], ["b": 2, "c": 3], ["d": 4]]);
    let fixe: int[3] = [7, 8, 9];
    passe("int[3]", [fixe, fixe, fixe]);

    // Un objet est recopié avec tout ce qu'il contient, même lui-même ; l'original ne change pas.
    let boites = Channel<Boite>();
    let b = Boite { nom: "boîte" };
    b.suivante = b;
    boites.send(b);
    b.suivante = null;
    let copie = boites.receive()!;
    println("${copie.suivante == copie} ${copie == b} ${b.suivante == null}");
    copie.suivante = null;
    // Une boucle rend chaque message avant d'attendre le suivant.
    boites.send(Boite { nom: "un" });
    boites.send(Boite { nom: "deux" });
    boites.close();
    for (let x in boites) { println("reçu ${x.nom}"); }
    println("après");

    // Une fonction, et un canal, sont aussi des messages.
    let travaux = Channel<(int) => int>();
    let reponses = Channel<Channel<int>>();
    start(() => {
        for (let f in travaux) { let r = Channel<int>(); r.send(f(20)); reponses.send(r); }
        reponses.close();
    });
    let k = 22;
    travaux.send(x => x + k); travaux.send(x => x * 2); travaux.close();
    for (let r in reponses) { println(r.receive()!); }

    // Fermer réveille ceux qui attendent, et arrêter une tâche aussi.
    let plein = Channel<Simple>(1);
    plein.send(Simple { n: 1 });
    let bloques = [1, 2, 3].map(i => start(() => plein.send(Simple { n: i })));
    sleep(0.02);
    plein.close();
    println(bloques.map(t => t.wait()));
    println("${plein.receive()!.n} ${plein.receive() == null}");
    let vide = Channel<int>();
    let attentes = [1, 2, 3].map(i => start(() => vide.receive() ?? -i));
    sleep(0.02);
    attentes[1].cancel();
    try { println(attentes[1].wait()); } catch (e: TaskCancelled) { println("arrêtée"); }
    vide.send(5);
    vide.close();
    println(attentes[0].wait() + attentes[2].wait() > 1);       // l'un des deux a reçu 5

    var bon = 0; var fait = 0;
    for (let s in [1, 2, 5]) { for (let r in [1, 2, 3]) { for (let size in [0, 1, 3, 100]) {
        fait++;
        if (essai(s, r, size, 200, fait % 2 == 0)) { bon++; } else { println("raté : ${s} ${r} ${size}"); }
    } } }
    println("${bon == fait}");
}
