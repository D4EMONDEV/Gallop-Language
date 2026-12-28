// Combien de nombres premiers jusqu'à vingt millions ? Le crible d'Ératosthène.
method main() {
    let n = 20000000;
    let premier = [true; n + 1];
    var compte = 0;
    for (let i in 2..n) {
        if (premier[i]) {
            compte++;
            for (let j in i * i..n by i) { premier[j] = false; }
        }
    }
    println(compte);
}
