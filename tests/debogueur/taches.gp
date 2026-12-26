method(int) compte(n: int) {
    var total = 0;
    for (let i in 1..200) {
        total += i * n;                         // calcul
    }
    return total;                               // résultat
}
method main() {
    let toutes = [1, 2, 3, 4, 5, 6].map(n => start(() => compte(n)));     // départ
    var somme = 0;
    for (let t in toutes) { somme += t.wait(); }    // attente
    println(somme);                             // fin
}
