//! taches_soi.gp:5 : une tâche ne peut pas attendre sa propre fin
method main() {
    let c = Channel<Task>();
    let t = start(() => {
        c.receive()!.wait();
    });
    c.send(t);
    t.wait();
}
