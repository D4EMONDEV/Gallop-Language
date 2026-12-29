//! taches_fin.gp:5:17 Le programme est bloqué : ce message n'arrivera jamais.
// Le programme principal est terminé, et attend une tâche qui attend toujours.
method main() {
    let c = Channel<int>();
    start(() => c.receive());
}
