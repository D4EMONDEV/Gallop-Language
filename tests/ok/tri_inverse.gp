// sortDown et sortDownBy : du plus grand au plus petit. À critère égal, l'ordre d'origine reste.
struct Note { nom: string; points: int; }
enum Dir { Nord, Sud }

method main() {
    var t = [3, 1, 2, 3, -5]; t.sortDown(); println(t);
    let mots = ["loup", "âne", "Zèbre", "abeille", "abeilles", "", "loup"]; mots.sortDown(); println(mots);
    let c = ['g', 'a', 'l', 'é', 'o']; c.sortDown(); println(c);
    let d = [1.5, -0.5, 0.0 / 0.0, 3.0, -1.0 / 0.0, 1.0 / 0.0]; d.sortDown(); println(d); d.sort(); println(d);
    let jours = [date(2026, 12, 25), date(2026, 1, 2), date(2027, 1, 1)]; jours.sortDown(); println(jours.map(j => j.year * 100 + j.month));
    let notes = [Note { nom: "a", points: 3 }, Note { nom: "b", points: 5 }, Note { nom: "c", points: 3 }, Note { nom: "d", points: 5 }];
    notes.sortDownBy(n => n.points); println(notes.map(n => n.nom));
    notes.sortDownBy(n => n.nom); println(notes.map(n => n.nom));
    notes.sortDownBy(n => if (n.points > 3) "même" else "autre"); println(notes.map(n => n.nom));
    notes.sortDownBy(n => date(2026, n.points, 1)); println(notes.map(n => n.nom));
    notes.sortDownBy(n => n.points / 2.0); println(notes.map(n => n.nom));
    notes.sortDownBy(n => n.nom[0]); println(notes.map(n => n.nom));
    var fixe = [1, 3, 2]; fixe.sortDown(); println(fixe);
    var trois: int[3] = [1, 3, 2]; trois.sortDown(); println(trois); trois.sortDownBy(x => -x); println(trois);
    let vide: string[] = []; vide.sortDown(); vide.sortDownBy(s => s.length); println(vide);

    // Beaucoup de nombres et de textes : comme sort, puis à l'envers.
    seedRandom(7);
    let grand: int[] = []; for (let i in 1..3000) { grand.push(random(-500..500)); }
    let rang: int[] = []; for (let i in 0..<3000) { rang.push(i); }
    rang.sortDownBy(i => grand[i]);
    var bon = true;
    for (let i in 1..<3000) {
        let a = grand[rang[i - 1]]; let b = grand[rang[i]];
        if (a < b || a == b && rang[i - 1] > rang[i]) { bon = false; }
    }
    println(bon);
    let textes = grand.map(n => "n${n}"); let place = rang.copy(); place.sort(); place.sortDownBy(i => textes[i]);
    bon = true;
    let triés = textes.copy(); triés.sort(); triés.reverse();
    for (let i in 0..<3000) {
        if (textes[place[i]] != triés[i] || i > 0 && triés[i] == triés[i - 1] && place[i - 1] > place[i]) { bon = false; }
    }
    println(bon);
}
