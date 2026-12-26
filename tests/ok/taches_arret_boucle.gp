// Une boucle qui attend qu'on l'arrête relit la réponse à chaque tour, même si elle ne fait rien d'autre.
method(int) tourne() { var n = 0; while (!isCancelled()) { n = (n + 1) % 1000; } return 7; }
method(int) attend(c: Channel<int>) { var s = 0; while (!isCancelled()) { s += c.receive() ?? 0; if (s > 5) { break; } } return s; }
method main() {
    let t = start(() => tourne());
    sleep(0.05);
    t.cancel();
    println(t.wait());
    let c = Channel<int>();
    let u = start(() => attend(c));
    for (let i in 1..3) { c.send(i); }
    println(u.wait());
}
