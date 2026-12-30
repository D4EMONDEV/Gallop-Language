// Une méthode choisie selon la classe de l'objet ne connaît que les classes dont le programme crée des objets. Certaines ne le sont qu'en
// passant par la méthode d'une autre : le compilateur s'en aperçoit en cours de route.
abstract class Etape {
    abstract method(string) nom();
    method(Etape?) suivante() { return null; }
}
class Jamais extends Etape { override method(string) nom() { return "jamais"; } }
class Debut extends Etape {
    override method(string) nom() { return "début"; }
    override method(Etape?) suivante() { return Milieu { }; }
}
class Milieu extends Etape {
    override method(string) nom() { return "milieu"; }
    override method(Etape?) suivante() { return Fin("fin"); }
}
class Fin extends Etape {
    let texte: string;
    constructor(texte: string) { this.texte = texte; }
    override method(string) nom() { return texte; }
}
interface Bruit { method(string) bruit(); }
class Chat implements Bruit { method(string) bruit() { return "miaou"; } }

method(string) parle(b: Bruit?) { return b?.bruit() ?? "rien"; }

method main() {
    var e: Etape? = Debut { };
    while (let etape = e) {
        println(etape.nom());
        e = etape.suivante();
    }
    println(parle(null));
    let tous: Etape[] = [Debut { }, Milieu { }, Fin("dernière")];
    println(tous.map(t => t.nom()).join(", "));
    println(tous.any(t => t is Jamais));
}
