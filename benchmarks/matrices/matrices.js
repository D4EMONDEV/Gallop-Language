function remplit(n, k) {
    const m = [];
    for (let i = 0; i < n; i++) {
        const ligne = [];
        for (let j = 0; j < n; j++) ligne.push((i * k + j) % 10);
        m.push(ligne);
    }
    return m;
}

const n = 500;
const a = remplit(n, 3), b = remplit(n, 7), c = remplit(n, 0);
for (let i = 0; i < n; i++) {
    for (let j = 0; j < n; j++) {
        let somme = 0;
        for (let k = 0; k < n; k++) somme += a[i][k] * b[k][j];
        c[i][j] = somme;
    }
}
let total = 0;
for (let i = 0; i < n; i++) total += c[i][i];
console.log(total);
