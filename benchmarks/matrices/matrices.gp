// Le produit de deux tableaux de 500 sur 500 nombres à virgule : 125 millions de multiplications.
method(double[][]) remplit(n: int, k: int) {
    let m: double[][] = [];
    for (let i in 0..<n) {
        let ligne: double[] = [];
        for (let j in 0..<n) { ligne.push(double((i * k + j) % 10)); }
        m.push(ligne);
    }
    return m;
}

method main() {
    let n = 500;
    let a = remplit(n, 3);
    let b = remplit(n, 7);
    let c = remplit(n, 0);
    for (let i in 0..<n) {
        for (let j in 0..<n) {
            var somme = 0.0;
            for (let k in 0..<n) { somme += a[i][k] * b[k][j]; }
            c[i][j] = somme;
        }
    }
    var total = 0.0;
    for (let i in 0..<n) { total += c[i][i]; }
    println(int(total));
}
