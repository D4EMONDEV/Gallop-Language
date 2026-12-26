// Ce qui ne s'affiche pas : une fonction, un objet dont la classe n'écrit pas « toString », et ce qui en contient.
class Chien { let nom: string; }
interface Nage { method nage(); }
struct Niche { place: int; chien: Chien; }
struct Rue { niches: Niche[]; }
struct Bouton { clic: () => int; }
struct Annuaire { gens: Chien[string]; }
struct Caisse { private clic: () => int = () => 1; chien: Chien; }
struct Cache { private clic: () => int = () => 1; private chien: Chien? = null; }
enum Forme { Vide, Boite(c: Chien?) }
struct P { x: int; }

method composes(c: Chien, n: Niche, r: Rue, b: Bouton, a: Annuaire, f: Forme, g: Nage, k: Cache, q: Caisse) {
    println(q); //! le champ « chien » est de type « Chien » ; ajoutez « method(string) toString() » à « Chien »
    println(c); //! une valeur de type « Chien » ne peut pas être affichée ; ajoutez « method(string) toString() » à « Chien »
    println("${n}"); //! « Niche » ne peut pas être affichée : le champ « chien » est de type « Chien » ; ajoutez « method(string) toString() » à « Chien »
    println(r); //! le champ « niches » est de type « Niche[] », dont le champ « chien » est de type « Chien » ; ajoutez
    println(a); //! le champ « gens » est de type « Chien[string] » ; ajoutez « method(string) toString() » à « Chien »
    println(f); //! la donnée « c » de « Boite » est de type « Chien? » ; ajoutez « method(string) toString() » à « Chien »
    println(g); //! ajoutez « method(string) toString() » à « Nage »
    println([c]); //! une valeur de type « Chien[] » ne peut pas être affichée ; ajoutez
    println([b.clic]); //! une valeur de type « (() => int)[] » ne peut pas être affichée
    let s: string = string(b); //! conversion impossible de « Bouton » vers « string » : le champ « clic » est de type « () => int »
    println(k);
    println(n.place);
}
