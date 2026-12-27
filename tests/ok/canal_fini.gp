// canal.isDone() : plus rien à recevoir, et plus personne pour envoyer.
method main() {
    let canal: Channel<int> = Channel();
    println(canal.isDone());        // aucune tâche ne s'en sert encore
    canal.send(1); canal.send(2); canal.close();
    println("${canal.isDone()} ${canal.receive()!} ${canal.isDone()} ${canal.receive()!} ${canal.isDone()}");
    println(canal.receive() == null && canal.isDone() && !canal.send(3));

    // Une tâche remplit le canal ; on regarde de temps en temps, sans jamais attendre. Elle n'a pas à le fermer.
    let nombres: Channel<int> = Channel(4);
    let tache = start(() => { for (let i in 1..1000) { nombres.send(i); } });
    var somme = 0;
    while (!nombres.isDone()) { while (let n = nombres.receive(0)) { somme += n; } }
    println(somme);
    tache.wait();

    // Fermé, alors que la tâche continue.
    let court: Channel<int> = Channel();
    let longue = start(() => { court.send(1); court.close(); while (!isCancelled()) { sleep(0.001); } });
    println(court.receive()!);
    while (!court.isDone()) { sleep(0.001); }
    println("${longue.isDone()}");
    longue.cancel();

    // Même si on l'arrête en route, ou avant qu'elle ne commence.
    let canaux = [0; 30].map(n => {
        let textes: Channel<string> = Channel();
        let t = start(() => { while (true) { textes.send("encore"); sleep(0.001); } });
        if (random(0..1) == 0) { println(textes.receive()!.length == 6); } else { println(true); }
        t.cancel();
        return textes;
    });
    for (let c in canaux) { while (!c.isDone()) { c.receive(0); } }
    println("fini");
}
