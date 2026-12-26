import imports.note;

// Un type dont tout l'intérieur est caché aux fichiers qui l'importent.
class Coffre {
    private let code: int;
    private var contenu: string[] = [];
    private weak var voisin: Coffre?;
    var essais: int = 0;

    constructor(code: int) { this.code = melange(code); }
    private constructor(modele: Coffre, plus: string) {
        code = modele.code;
        contenu = modele.contenu.copy();
        contenu.push(plus);
    }

    method(bool) range(code: int, objet: string) {
        if (!ouvre(code)) { return false; }
        contenu.push(objet);
        return true;
    }
    method(string) contenu_(code: int) { return if (ouvre(code)) contenu.join(", ") else "fermé"; }
    method(Coffre) avec(plus: string) { return Coffre(this, plus); }
    method lie(autre: Coffre) {
        voisin = autre;
        autre.voisin = this;
    }
    method(string?) chezLeVoisin() {
        let v = voisin;
        return if (v != null) v.contenu.join("+") else null;
    }
    private method(bool) ouvre(code: int) {
        essais++;
        return melange(code) == this.code;
    }
}

private method(int) melange(code: int) { return code * 7 % 1000; }
