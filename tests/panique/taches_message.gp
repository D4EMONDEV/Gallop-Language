//! taches_message.gp:6 : le programme est bloqué : ce message n'arrivera jamais, car plus personne ne peut l'envoyer ; quand il n'y a plus rien à envoyer, fermez le canal avec close()
// Personne n'enverra rien dans ce canal.
method main() {
    let c = Channel<int>();
    let t = start(() => {
        for (let m in c) { println(m); }
    });
    t.wait();
}
