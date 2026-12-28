const lignes = require("fs").readFileSync(process.argv[2], "utf8").trimEnd().split("\n");
let total = 0, longs = 0;
for (const ligne of lignes) {
    const bouts = ligne.split(";");
    total += parseInt(bouts[1]);
    if (bouts[0].length > 8) longs++;
}
console.log(`${total} ${longs}`);
