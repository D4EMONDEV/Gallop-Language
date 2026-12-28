// De petites fonctions données à map et filter, sur un million de nombres, vingt fois.
method main() {
    let nombres = (1..1000000).toArray();
    var total = 0;
    for (let tour in 1..20) {
        total += nombres.map(x => x * tour % 1000).filter(x => x % 3 == 0).map(x => x + 1).sum();
    }
    println(total);
}
