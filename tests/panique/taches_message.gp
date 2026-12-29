//! taches_message.gp:6:23 Le programme est bloqué : ce message n'arrivera jamais. Attendent aussi : tests/panique/taches_message.gp:8:5 (wait)
// Personne n'enverra rien dans ce canal.
method main() {
    let c = Channel<int>();
    let t = start(() => {
        for (let m in c) { println(m); }
    });
    t.wait();
}
