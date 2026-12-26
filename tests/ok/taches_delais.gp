// Attendre, dormir, dépasser un délai, arrêter ce qui attend.
class Porte { let nom: string; destructor() { println("${nom} se ferme"); } }
exception Non { t: string; }
method main() {
    let debut = clock();
    let t: Task<int>[] = [];
    for (let i in 0..<500) { t.push(start(() => { sleep(0.05); return i; })); }
    var total = 0;
    for (let x in t) { total += x.wait(); }
    println("${total} ${clock() - debut < 5}");
    // un délai trop court, puis assez long
    let lente = start(() => { sleep(0.1); return "fini"; });
    println(lente.wait(0.01) ?? "pas encore");
    println(lente.wait(5) ?? "pas encore");
    let c = Channel<int>();
    println(c.receive(0.01) ?? -1);
    println(c.receive(0) ?? -2);
    println(c.receive(-5) ?? -3);
    start(() => { sleep(0.02); c.send(4); });
    println(c.receive(5) ?? -1);
    // un canal d'une place
    let un = Channel<int>(1);
    let p = start(() => { for (let i in 1..200) { un.send(i); } un.close(); println(un.send(5)); });
    var s = 0;
    for (let m in un) { s += m; }
    p.wait();
    println(s);
    // arrêter ce qui attend un message, une place, une autre tâche
    let vide = Channel<int>();
    let plein = Channel<int>(1);
    plein.send(1);
    let a = start(() => { let q = Porte { nom: "a" }; vide.receive(); println("jamais"); });
    sleep(0.03);
    let b = start(() => { let q = Porte { nom: "b" }; plein.send(2); println("jamais"); });
    sleep(0.03);
    let d = start(() => { let q = Porte { nom: "d" }; lente.wait(); start(() => { sleep(0.3); }).wait(0.01); vide.receive(100); println("jamais"); });
    sleep(0.05);
    for (let x in [a, b, d]) { x.cancel(); try { x.wait(); println("?"); } catch (e: TaskCancelled) { println("arrêtée"); } }
}
