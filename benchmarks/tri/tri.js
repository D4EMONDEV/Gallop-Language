let x = 42;
const nombres = [];
for (let i = 0; i < 3000000; i++) {
    x = x * 16807 % 2147483647;
    nombres.push(x);
}
nombres.sort((a, b) => a - b);
const joueurs = [];
for (let i = 0; i < 500000; i++) {
    x = x * 16807 % 2147483647;
    joueurs.push({ nom: "j", score: x % 100000 });
}
joueurs.sort((a, b) => a.score - b.score);
console.log(`${nombres[0]} ${nombres[1500000]} ${joueurs[250000].score}`);
