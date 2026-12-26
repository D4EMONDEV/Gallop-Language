//! taches_plein.gp:7 : le programme est bloqué : ce canal est plein, et plus personne ne peut y recevoir
// Le canal ne garde que deux messages.
method main() {
    let c = Channel<int>(2);
    c.send(1);
    c.send(2);
    c.send(3);
}
