import imports.note;
import imports.liste;

private class Compteur {
    let limite: int = plafond();
    let rang: int = [7, 8][1];
    var vus: string[] = [];
}
private method(int) plafond() { return 10; }

class Jugement {
    let note: Note;
}

method(Note) jugement(n: int) {
    if (n >= plafond()) { return Note.Bon(n); }
    return Note.Mauvais;
}

method(string) mesure() {
    let c = Compteur { };
    parcours(liste([1, 2]), n => { c.vus.push("${n}"); });
    return "${c.limite} ${c.vus.join("+")}";
}
