const nombres = Array.from({ length: 1000000 }, (_, i) => i + 1);
let total = 0;
for (let tour = 1; tour <= 20; tour++) {
    total += nombres.map(x => x * tour % 1000).filter(x => x % 3 === 0).map(x => x + 1).reduce((a, b) => a + b, 0);
}
console.log(total);
