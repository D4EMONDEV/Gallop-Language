const noms = ["cheval", "âne", "poney", "zèbre", "mule", "galop", "trot", "pas"];
let texte = "";
let x = 42;
for (let i = 0; i < 2000000; i++) {
    x = x * 16807 % 2147483647;
    texte += `${noms[x % 8]}${x % 500} `;
}
const compte = new Map();
for (const mot of texte.trim().split(" ")) compte.set(mot, (compte.get(mot) ?? 0) + 1);
const grand = texte.toUpperCase().replaceAll("CHEVAL", "Cheval");
console.log(`${texte.length} ${compte.size} ${compte.get("poney7") ?? 0} ${grand.split("Cheval").length}`);
