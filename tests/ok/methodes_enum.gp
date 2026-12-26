// Méthodes d'enum : elles lisent la valeur avec « match (this) » ou « == », et n'y changent jamais rien.
import imports.saison;

enum Direction {
    Nord, Est, Sud, Ouest

    method(Direction) opposee() { return tourne().tourne(); }
    method(Direction) tourne() {
        return match (this) {
            Nord => Direction.Est;
            Est => Direction.Sud;
            Sud => Direction.Ouest;
            Ouest => Direction.Nord;
        };
    }
    method(Direction) tourne(fois: int) { return if (fois == 0) this else this.tourne().tourne(fois - 1); }
    method(bool) estVerticale() { return this == Direction.Nord || Direction.Sud == this; }
    method(string) texte() { return "vers ${this}"; }
    method(() => string) plusTard(mot: string) { return () => mot + " " + texte() + "${this}"; }
}

enum Forme {
    Point,
    Cercle(rayon: double),
    Groupe(nom: string, formes: Forme[]),

    method(double) aire() {
        match (this) {
            Point => return 0;
            Cercle(r) => return 3 * r * r;
            Groupe(_, formes) => {
                var total = 0.0;
                for (let f in formes) { total += f.aire(); }
                return total;
            }
        }
    }
    method(string) nom() { return match (this) { Point => "point"; Cercle(r) => "cercle " + "${r}"; Groupe(nom, _) => nom; }; }
    method(Forme) moi() { return this; }
    method(Forme) avec(autre: Forme) { return Forme.Groupe(nom() + "+" + autre.nom(), [this, autre]); }
    method(int) compte() { return match (this) { Groupe(_, formes) => formes.map(f => f.compte()).filter(n => n > 0).length + 1; else => 1; }; }
    method(() => string) garde() { return () => "gardé : " + this.nom(); }
    method ajoute(f: Forme) { match (this) { Groupe(_, formes) => formes.push(f); else => println("rien à faire pour " + nom()); } }
    // Vide la variable d'où vient « this » avant de s'en servir.
    method(string) oublie(o: Objet) { o.forme = Forme.Point; return nom() + "/" + o.forme.nom(); }
    method(string) oublie(vide: () => void) { vide(); return nom(); }
}

enum Seul { Unique method(int) un() { return 1; } }

class Objet { var forme: Forme; var peut: Direction?; }

struct Pas {
    vers: Direction;
    method recule() { vers = vers.opposee(); }
}

method main() {
    let d = Direction.Nord;
    println("${d.opposee()} ${d.tourne()} ${d.tourne(3)} ${Direction.Est.opposee()} ${d.tourne(5).texte()}");
    println("${d.estVerticale()} ${d.tourne().estVerticale()} ${Direction.Sud.estVerticale()} ${Seul.Unique.un()}");
    println([d, Direction.Est].map(x => x.opposee().texte()).join(", "));
    let suite = d.tourne().plusTard("alors");
    let nomme = Direction.Ouest.texte;
    println("${suite()} ; ${nomme()}");

    let c = Forme.Cercle(2);
    let g = c.avec(Forme.Point).avec(Forme.Cercle(1));
    println("${g.nom()} ${g.aire()} ${g.compte()} ${g.moi().moi().nom()}");
    g.ajoute(c);
    c.ajoute(g.moi());
    println("${g.aire()} ${g.compte()} ${Forme.Point.moi().aire()}");
    let garde = g.garde();
    println(garde() + " " + [c, g].map(Forme.Cercle(5).avec).map(f => f.nom()).join(" "));

    let o = Objet { forme: Forme.Groupe("l'objet" + "!", []) };
    println(o.forme.oublie(o));
    var v = Forme.Groupe("la variable" + "!", [c]);
    println(v.oublie(() => { v = Forme.Point; }) + " " + v.nom());

    // T?, éléments de tableau, clés et valeurs de dictionnaire, champ de struct.
    println(if (o.peut == null) "sans direction" else "?");
    o.peut = Direction.Est;
    let peut = o.peut;
    if (peut != null) { println(peut.opposee()); }
    println(o.peut!.tourne());
    let ages: int[Direction] = [d.opposee(): 3];
    println(ages[Direction.Sud]!);
    var pas = Pas { vers: d };
    pas.recule();
    println(pas.vers.texte());
    println(Saison.Hiver.suivante().suivante().nom());
}
