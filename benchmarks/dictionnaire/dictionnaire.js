const vus = new Map();
let x = 42;
for (let i = 0; i < 5000000; i++) {
    x = x * 16807 % 2147483647;
    const cle = x % 1000003;
    vus.set(cle, (vus.get(cle) ?? 0) + 1);
}
let total = 0;
for (const [cle, n] of vus) total += cle * n % 7;
console.log(`${vus.size} ${total}`);
