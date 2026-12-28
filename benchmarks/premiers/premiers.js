const n = 20000000;
const premier = new Uint8Array(n + 1).fill(1);
let compte = 0;
for (let i = 2; i <= n; i++) {
    if (premier[i]) {
        compte++;
        for (let j = i * i; j <= n; j += i) premier[j] = 0;
    }
}
console.log(compte);
