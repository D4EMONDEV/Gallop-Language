//! taches_fin.gp:5 : le programme est bloqué : ce message n'arrivera jamais, car plus personne ne peut l'envoyer ; quand il n'y a plus rien à envoyer, fermez le canal avec close()
// Le programme principal est terminé, et attend une tâche qui attend toujours.
method main() {
    let c = Channel<int>();
    start(() => c.receive());
}
