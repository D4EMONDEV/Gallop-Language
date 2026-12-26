// Lancer une tâche, l'attendre, l'arrêter.
exception Trouble { n: int; }

class Porte {
    let nom: string;
    destructor() { println("${nom} se ferme"); }
}

class Compteur {
    static var total: int = 0;
    static let PAS: int = 10;
    var n: int = 0;
    method(Task<int>) lance() { return start(() => n + total + PAS); }
    method(Task<string>) decrit() { return start(decrire); }
    method(string) decrire() { return "compteur à ${n}"; }
}

method(int) compte(n: int) {
    var total = 0;
    for (let i in 1..n) { total += i % 7; }
    return total;
}

method travail(n: int) { if (n == 3) { throw Trouble { n: n }; } }
method bonjour() { println("bonjour"); }
method(int) six() { return 6; }

// Ce nom ne sert pas qu'aux tâches.
class Course {
    var estPartie: bool = false;
    method start() { estPartie = true; }
    method go() { start(); }
}

method erreurs() {
    let t = start(() => { travail(3); return 5; });
    try { println(t.wait()); } catch (e: Trouble) { println("attrapée ${e.n}"); }
    try { println(t.wait()); } catch (e) { println("encore ${e}"); }
    println(t.isDone());

    // Une tâche peut en attendre une autre, et l'erreur traverse les deux.
    let dehors = start(() => { start(() => { throw Trouble { n: 7 }; }).wait(); });
    try { dehors.wait(); } catch (e: Trouble) { println("venue de loin : ${e.n}"); }

    // Une erreur attrapée dans la tâche ne regarde qu'elle.
    println(start(() => { try { travail(3); } catch (e: Trouble) { return e.n; } return 0; }).wait());
}

method arrets() {
    let u = start(() => {
        let p = Porte { nom: "la porte" };
        try { sleep(60); } catch (e) { println("jamais"); } finally { println("finally de ${p.nom}"); }
        println("jamais");
    });
    sleep(0.05);
    println(u.isDone());
    u.cancel();
    try { u.wait(); } catch (e: TaskCancelled) { println("arrêtée : ${e}"); }
    println(u.isDone());
    u.cancel();     // sans effet

    // Un calcul s'arrête quand il le veut bien.
    let x = start(() => { var i = 0; while (!isCancelled()) { i++; } return "arrêt demandé"; });
    x.cancel();
    try { println(x.wait()); } catch (e: TaskCancelled) { println("arrêt demandé"); }   // peut-être avant d'avoir commencé
    println(isCancelled());

    // Arrêtée pendant qu'elle attend une autre tâche, ou un message.
    let longue = start(() => { while (!isCancelled()) { sleep(0.001); } });
    let attend = start(() => longue.wait());
    sleep(0.02);
    attend.cancel();
    try { attend.wait(); } catch (e: TaskCancelled) { println("n'attend plus"); }
    println(longue.isDone());
    longue.cancel();
    let muet = Channel<int>();
    let ecoute = start(() => { for (let m in muet) { println(m); } println("jamais"); });
    sleep(0.02);
    ecoute.cancel();
    try { ecoute.wait(); } catch (e: TaskCancelled) { println("n'écoute plus"); }

    // Le destructeur va au bout de ses attentes, et l'arrêt traverse les méthodes qui attrapent tout.
    let avis = Channel<string>();
    let lente = start(() => {
        let f = Fermeture { avis: avis };
        prudente();
        avis.send("jamais");
    });
    sleep(0.05);
    lente.cancel();
    println(avis.receive()!);
    println(avis.receive()!);
    try { lente.wait(); } catch (e: TaskCancelled) { println(avis.receive(0) ?? "rien d'autre"); }

    // Arrêtée pendant qu'elle attend son tour, une tâche ne commence jamais.
    let occupees: Task[] = [];
    for (let i in 1..600) { occupees.push(start(() => { while (!isCancelled()) { } })); }
    let derniere = start(() => { avis.send("jamais"); });
    derniere.cancel();
    for (let o in occupees) { o.cancel(); }
    try { derniere.wait(); } catch (e: TaskCancelled) { println(avis.receive(0) ?? "jamais commencée"); }
}

class Fermeture {
    let avis: Channel<string>;
    destructor() {
        avis.send("ferme...");
        sleep(0.02);
        println(start(() => "à temps").wait());
        avis.send("fermée");
    }
}

method prudente() {
    try { sleep(60); } catch (e) { println("jamais"); }
}

method delais() {
    let v = start(() => { sleep(0.2); return "tard"; });
    println(v.wait(0.01) ?? "pas encore");
    println(v.wait(-5) ?? "pas encore");
    println(v.wait(60) ?? "pas encore");
    println(v.wait(0) ?? "pas encore");
    let w = start(() => { sleep(0.1); });
    println("${w.wait(0.01)} ${w.wait(60)} ${w.isDone()}");
    let rien: int? = start(() => { let z: int? = null; return z; }).wait();
    println(rien ?? -1);
}

method(int) calcule(n: int) {
    var x = n;
    for (let i in 1..2000) { x = (x * 31 + i) % 1000003; }
    return x;
}

// Bien plus de tâches que de processeurs, et une seule que l'on attend.
method tours() {
    let toutes: Task<int>[] = [];
    for (let i in 1..300) { toutes.push(start(() => calcule(i))); }
    println(toutes[299].wait() == calcule(300));

    // Une tâche avance même si le programme n'attend jamais.
    let seule = start(() => calcule(5));
    let debut = clock();
    while (!seule.isDone() && clock() - debut < 20) { }
    println(seule.isDone());

    // Seize tâches se passent la même Task au même moment.
    let commune = start(() => "commune");
    let pret = Channel<bool>();
    let groupe: Task<bool>[] = [];
    for (let i in 1..16) {
        groupe.push(start(() => {
            pret.receive();
            var bon = true;
            for (let j in 1..20) { bon = bon && start(() => commune.wait()).wait() == "commune"; }
            return bon;
        }));
    }
    pret.close();
    println(groupe.all(t => t.wait()));
}

method(int) tire() { return random(1..1000000); }

method hasard() {
    // Une tâche qui fixe ses tirages ne fixe pas ceux des tâches suivantes.
    let deuxieme = start(() => { seedRandom(1); tire(); return tire(); }).wait();
    let tirages: Task<int>[] = [];
    for (let i in 1..200) {
        start(() => { seedRandom(1); tire(); });
        tirages.push(start(tire));
    }
    println(tirages.map(t => t.wait()).filter(n => n == deuxieme).length < 3);

    // Fixés avant de les lancer, ceux de toutes les tâches se rejouent.
    seedRandom(42);
    let avant = [1, 2, 3].map(n => start(tire)).map(t => t.wait());
    seedRandom(42);
    let apres = [1, 2, 3].map(n => start(tire)).map(t => t.wait());
    println("${avant == apres} ${avant[0] != avant[1]}");
}

method main() {
    let t = start(() => compte(1000000));
    println("Je continue pendant ce temps...");
    println("${t.wait()} mots");
    println([10, 20, 30].map(n => start(() => compte(n))).map(x => x.wait()));
    start(bonjour).wait();
    println(start(six).wait());
    let suivant: Task<int> = start(six);
    let muet: Task = start(bonjour);
    muet.wait();
    println(suivant.wait());

    let noms = ["Zoé"];
    start(() => { noms.push("Léa"); println(noms); }).wait();
    println(noms);

    var n = 1;
    let voit = start(() => n);
    n = 2;
    println("${voit.wait()} ${n}");     // la valeur au moment du lancement

    erreurs();
    arrets();
    delais();

    Compteur.total = 100;
    let c = Compteur { n: 2 };
    let d = c.lance();
    Compteur.total = 0;
    println("${d.wait()} ${c.decrit().wait()}");

    // Des tâches dans des tâches.
    println(start(() => [1, 2, 3].map(i => start(() => i * 10)).map(x => x.wait()).sum()).wait());

    let course = Course { };
    course.go();
    println(course.estPartie);

    tours();
    hasard();

    // Le programme attend ses tâches avant de se terminer.
    start(() => { sleep(0.05); println("la dernière"); });
}
