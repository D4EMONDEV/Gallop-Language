// Compter combien de fois sort chaque nombre : cinq millions d'accès, un peu moins d'un million de clés.
method main() {
    let vus: int[int] = [];
    var x = 42;
    for (let i in 1..5000000) {
        x = x * 16807 % 2147483647;
        (vus[x % 1000003] ?? 0) += 1;
    }
    var total = 0;
    for (let cle, n in vus) { total += cle * n % 7; }
    println("${vus.length} ${total}");
}
