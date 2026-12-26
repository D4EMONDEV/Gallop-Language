// Interfaces : une classe s'utilise partout où l'on attend une interface qu'elle implémente.
import imports.animaux;

interface Nageur {
    method(string) nage(mètres: double);
}

interface Vide { }              // toute classe peut l'annoncer
interface SansClasse {          // aucune ne l'implémente
    method(int) rien(x: int);
    method seul();
}

class Chien implements Animal, Nageur, Vide {
    let surnom: string;
    var place: int = 0;
    method(string) nage(mètres: double) { return "${surnom} nage ${mètres} m"; }    // dans l'ordre que l'on veut
    method avance(pas: int) { place += pas * 2; }
    method(string) nom() { return surnom; }
    method(string) cri(fois: int) { return ["Ouaf"; fois].join(" "); }              // surcharge propre à la classe
    method(string) cri() { return "Ouaf"; }
    method(string) rapporte() { return "${surnom} rapporte la balle, case ${place}"; }
}

class Poisson implements Nageur {
    method(string) nage(mètres: double) { return "le poisson nage ${mètres * 10} m"; }
}

// Une liste chaînée, dont chaque maillon peut être d'une autre classe.
interface Noeud {
    method(Noeud?) suivant();
    method(int) valeur();
}

class Maillon implements Noeud {
    let nombre: int;
    var apres: Noeud?;
    weak var avant: Noeud?;
    constructor(nombre: int, apres: Noeud?) { this.nombre = nombre; this.apres = apres; }
    method(Noeud?) suivant() { return apres; }
    method(int) valeur() { return nombre; }
    method(Noeud) moi() { return this; }
}

struct Pos {
    x: int;
    nom: string = "p";
}

interface Calcul {
    method(double) total(x: double, p: Pos, t: int[], n: string?);
    method(Pos) pos();
    method(int[2]) paire();
    method((int) => int) fonction();
}

class Fin implements Noeud, Calcul {
    method(Noeud?) suivant() { return null; }
    method(int) valeur() { return -1; }
    method(double) total(x: double, p: Pos, t: int[], n: string?) {
        t.push(p.x);
        return x + p.x + (if (n != null) n.length else 0);
    }
    method(Pos) pos() { return Pos { x: 4 }; }
    method(int[2]) paire() { return [1, 2]; }
    method((int) => int) fonction() { return x => x * valeur(); }
}

struct Garde {
    noeud: Noeud;
    autre: Noeud?;
}

enum Arbre { Feuille(n: Noeud), Rien }

method presente(a: Animal) { println("${a.nom()} : ${a.cri()}"); }

method(string) joue(a: Animal?) {
    return match (a) {
        null => "personne";
        Chien(c) => c.rapporte();
        Chat => "il dort";
        else => a.cri();        // a n'est pas null ici
    };
}

method(Chien?) peutEtre(oui: bool) { return if (oui) Chien { surnom: "Médor" } else null; }

method(int) somme(debut: Noeud?) {
    var total = 0;
    var ici = debut;
    while (ici != null) {
        total += ici.valeur();
        ici = ici.suivant();
    }
    return total;
}

method(Noeud) donne(oui: bool) { return if (oui) Fin { } else Maillon(7, null); }
method(string) decrit(n: Noeud) { return "un noeud"; }
method(string) decrit(n: Maillon) { return "le maillon ${n.nombre}"; }
method(string) precis(n: Noeud?) { return "peut-être un noeud"; }
method(string) precis(n: Maillon?) { return "peut-être un maillon"; }
method(string) taille(n: Noeud?, x: double) { return "noeud ${x}"; }
method(string) taille(n: Maillon?, x: double) { return "maillon ${x}"; }
method(int) inutile(s: SansClasse?) { return if (s != null) s.rien(1) else 0; }

method animaux() {
    let rex = Chien { surnom: "Rex" };
    let liste: Animal[] = [rex, Chat { }, Chien { surnom: "Milou" }, hibou()];
    for (let a in liste) {
        a.avance(3);
        presente(a);
        println("  ${joue(a)}, ${lieu(a)}");
    }
    println("${rex.place} ${rex.cri(2)}");              // c'est bien le même objet
    println("${liste[0] == rex} ${rex == liste[2]} ${liste.contains(rex)}");
    println("${joue(null)}, ${joue(peutEtre(true))}, ${joue(peutEtre(false))}");
    let trouve = liste.find(a => a.nom() == "Milou");
    println(joue(trouve));
    let parNom: Animal[string] = ["a": rex, "b": Chat { }];
    parNom["b"] = hibou();
    println("${parNom["b"]!.cri()} ${parNom.get("c", rex).cri()}");
    let f = liste[1].cri;
    let g: (Chien) => void = presente;                  // un Chien est un Animal
    g(rex);
    println(f());

    let nageurs: Nageur[] = [rex, Poisson { }];
    println(nageurs.map(n => n.nage(2.5)).join(", "));
    for (let n in nageurs) {
        match (n) {                                     // une autre interface sert aussi de motif
            Animal(a) => { let crie = () => a.cri(); println("un animal : ${crie()}"); }
            else => println("autre chose");
        }
    }
    let memes: Nageur = rex;
    println("${memes == liste[0]} ${nageurs[1] == liste[0]}");
    let choix: Animal = if (liste.length > 9) Chat { } else rex;
    presente(choix);
    var v: Animal = Chien { surnom: "Bref" };
    match (v) {
        Chien(c) => { v = rex; println("${c.nom()} ${v.nom()}"); }      // c reste en vie
        else => {}
    }
    let vide: Vide = rex;
    println(match (vide) { Calcul => "un calcul"; Chien(_) => "chien"; else => "?"; });
}

method noeuds() {
    let fin = Fin { };
    let a = Maillon(3, fin);
    let b = Maillon(4, a);
    a.avant = b;
    println("${somme(b)} ${a.avant == b} ${b.avant == null}");
    println("${decrit(a)}, ${decrit(fin)}, ${decrit(a.moi())}");
    let c: Calcul = fin;
    let t = [1];
    println("${c.total(1.5, Pos { x: 2 }, t, "abc")} ${c.total(2, c.pos(), t, null)} ${t.length}");
    println("${c.pos().nom} ${c.paire()[1]} ${c.fonction()(5)}");
    let garde = Garde { noeud: donne(true), autre: donne(false) };
    var copie = garde;
    copie.noeud = b;
    println("${garde.noeud.valeur()} ${garde.autre!.valeur()} ${copie.noeud.valeur()}");
    match (Arbre.Feuille(a)) { Feuille(n) => println(n.valeur()); Rien => {} }
    let table: Noeud[2] = [a, fin];
    println("${table.map(n => n.valeur())[0]} ${table.contains(fin)}");
    let trous: Noeud?[] = [a, null, fin];
    println(trous.map(n => string(somme(n))).join(","));
    let grille: Noeud[][] = [[a, fin], [b]];
    println(grille.map(ligne => string(ligne.length)).join(","));
    let mesure: (Noeud) => int = n => match (n) { Maillon(m) => m.nombre * 10; Calcul => 1; else => 0; };
    println("${mesure(a)} ${mesure(fin)}");
    weak var faible: Noeud? = donne(true);
    println(faible == null);
    var ici: Noeud = a;
    let change = () => { ici = fin; };
    match (ici) { Maillon(m) => { change(); println("${m.nombre} ${ici.valeur()}"); } else => {} }
    println(inutile(null));
    let peut: Maillon? = a;
    println("${precis(peut)}, ${precis(a.suivant())}, ${taille(peut, 1)}");  // la surcharge la plus précise
    println("${peut == a.avant!.suivant()} ${b.suivant() == peut} ${a.suivant() == peut}");
    weak var sansType = c;                                      // de type Calcul?
    println(sansType != null);
    println(match (c) { SansClasse => "jamais"; else => "aucune classe"; });
}

method main() {
    animaux();
    noeuds();
}
