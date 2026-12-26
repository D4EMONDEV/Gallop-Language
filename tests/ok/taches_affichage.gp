// Des tâches qui affichent toutes en même temps : chaque ligne sort entière.
method main() {
    let pret = Channel<bool>();
    let toutes = [1, 2, 3, 4, 5, 6, 7, 8].map(n => start(() => {
        pret.receive();
        for (let i in 1..1000) { println("ab"); }
    }));
    pret.close();
    for (let t in toutes) { t.wait(); }
}
