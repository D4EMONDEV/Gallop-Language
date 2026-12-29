//! taches_plein.gp:7:5 Le programme est bloqué : ce canal est plein.
// Le canal ne garde que deux messages.
method main() {
    let c = Channel<int>(2);
    c.send(1);
    c.send(2);
    c.send(3);
}
