// Des interfaces qui donnent le corps de certaines méthodes.
import imports.animaux;

interface Personne {
    method(string) nom();
    method(int) age() { return 20; }
    method(string) salut() { return cadre("Je suis ${nom()}, ${age()} ans"); }
    method(string) salut(autre: Personne) { return "${nom()} salue ${autre.nom()} (${autre.age()})"; }
    method(string) deux() { return this.salut() + salut(this); }

    private method(string) cadre(texte: string) { return bord(2) + texte + bord(1); }
    private method(string) bord(n: int) { return if (n == 0) "" else "*" + bord(n - 1); }
}

class Zoé implements Personne {
    method(string) nom() { return "Zoé"; }
}

class Max implements Personne {
    var annees: int = 7;
    method(string) nom() { return "Max"; }
    override method(int) age() { return annees; }
    method(string) cadre(texte: string) { return "<${texte}>"; }    // sans rapport avec celle de l'interface
    method(string) tout() { return cadre(salut()) + "!${this.age()}"; }
    method grandit() { annees++; }
}

class Robot implements Personne {
    method(string) nom() { return "R2"; }
    override method(string) salut() { return "Bip"; }
    method(string) salut(fois: int) { return ["Bip"; fois].join("-"); }     // une surcharge de plus
}

// Une interface sans aucune méthode à écrire.
interface Compteur {
    method(int[]) valeurs() { return [1, 2, 3]; }
    method(int) total() {
        var somme = 0;
        for (let v in valeurs()) { somme += v; }
        return somme;
    }
    method(int[]) plusGrands(min: int) { return valeurs().filter(v => v > min && total() > 0); }
    method(() => int) plusTard() { return () => total() * 2; }
    method(Compteur) moi() { return this; }
}

class Simple implements Compteur { }

class Liste implements Compteur, Personne {
    let contenu: int[];
    constructor(contenu: int[]) { this.contenu = contenu; }
    override method(int[]) valeurs() { return contenu; }
    method(string) nom() { return "liste de ${total()}"; }
}

// « nom » vient de Nommé, et convient aussi à Personne, qui la demande sans la donner.
interface Nommé { method(string) nom() { return "sans nom"; } }
class Inconnu implements Personne, Nommé { }
class Autre implements Nommé, Personne { }

// Deux corps : la classe doit écrire le sien.
interface Nageur { method(string) bouge() { return "nage"; } }
interface Oiseau { method(string) bouge() { return "vole"; } }
class Canard implements Nageur, Oiseau { override method(string) bouge() { return "nage et vole"; } }
class Truite implements Nageur { }

// Une interface qui examine la classe de l'objet, et qui garde des références.
interface Noeud {
    method(Noeud?) suivant();
    method(int) longueur() {
        let s = suivant();
        return if (s == null) 1 else 1 + s.longueur();
    }
    method(string) genre() { return match (this) { Bout => "bout"; Maillon(m) => "maillon ${m.n}"; else => "?"; }; }
    method(Noeud) dernier() {
        var ici: Noeud = this;
        while (true) {
            let s = ici.suivant();
            if (s == null) { return ici; }
            ici = s;
        }
    }
    method(bool) estLui(n: Noeud?) { return this == n; }
    method relie(vers: Noeud) { match (this) { Maillon(m) => m.apres = vers; else => {} } }
}
class Bout implements Noeud { method(Noeud?) suivant() { return null; } }
class Maillon implements Noeud {
    let n: int;
    var apres: Noeud?;
    method(Noeud?) suivant() { return apres; }
}

struct Pos { x: int; y: int = 0; }
interface Forme {
    method(Pos) pos() { return Pos { x: 1 }; }
    method(int[2]) coins() { return [pos().x, pos().y]; }
    method(double) aire(facteur: double) { return facteur * pos().x; }
    method affiche() { println("${coins()[0]} ${aire(2)}"); }
    method(Forme[]) copies(n: int) { return [this; n]; }
}
class Point implements Forme { var p: Pos; override method(Pos) pos() { return p; } }
class Origine implements Forme { }

method(string) presente(p: Personne) { return p.salut(); }

method main() {
    let max = Max { };
    let tous: Personne[] = [Zoé { }, max, Robot { }, Liste([4, 5]), Inconnu { }, Autre { }];
    for (let p in tous) { println("${presente(p)} | ${p.salut(max)} | ${p.age()}"); }
    max.grandit();
    println("${max.salut()} ${max.tout()} ${max.deux()}");
    println("${Zoé { }.deux()} ${Robot { }.deux()} ${Robot { }.salut(2)}");

    let c: Compteur = Simple { };
    let liste = Liste([10, 20, 30]);
    println("${c.total()} ${liste.total()} ${Simple { }.total()} ${c.moi().total()}");
    println("${c.plusGrands(1).length} ${liste.plusGrands(10)[1]}");
    let tard = liste.plusTard();
    liste.contenu.push(40);
    println("${tard()} ${c.plusTard()()}");
    let total = liste.total;                // une méthode reçue se désigne aussi par son nom
    let depuis: () => int = c.total;
    println("${total()} ${depuis()}");

    println("${Canard { }.bouge()}, ${Truite { }.bouge()}");
    let oiseaux: Oiseau[] = [Canard { }];
    println(oiseaux[0].bouge());

    let bout = Bout { };
    let chaine = Maillon { n: 1, apres: Maillon { n: 2, apres: bout } };
    println("${chaine.longueur()} ${chaine.genre()} ${chaine.suivant()!.genre()} ${chaine.dernier().genre()}");
    println("${chaine.dernier().estLui(bout)} ${bout.estLui(chaine)} ${bout.estLui(null)}");
    chaine.relie(bout);
    bout.relie(chaine);
    println("${chaine.longueur()} ${Maillon { n: 9, apres: null }.dernier().genre()}");

    let formes: Forme[] = [Point { p: Pos { x: 5, y: 6 } }, Origine { }];
    for (let f in formes) { f.affiche(); }
    Point { p: Pos { x: 7 } }.affiche();
    println("${Origine { }.copies(3).length} ${Origine { }.pos().x}");

    let chat = Chat { };
    println("${chat.nom()} ${chat.répète()} ${hibou().répète()}");  // un corps venu d'un autre fichier
}
