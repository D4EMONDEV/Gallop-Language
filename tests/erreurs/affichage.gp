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
    println(q); //! Je ne sais pas afficher un « Caisse ». Pourquoi : le champ « chien » est de type « Chien ». Solution : ajoute « method(string) toString() » à « Chien ».
    println(c); //! Je ne sais pas afficher un « Chien ». Solution : ajoute « method(string) toString() » à « Chien ».
    println("${n}"); //! Je ne sais pas afficher un « Niche ». Pourquoi : le champ « chien » est de type « Chien ». Solution : ajoute « method(string) toString() » à « Chien ».
    println(r); //! Je ne sais pas afficher un « Rue ». Pourquoi : le champ « niches » est de type « Niche[] », dont le champ « chien » est de type « Chien ». Solution : ajoute « method(string) toString() » à « Chien ».
    println(a); //! Je ne sais pas afficher un « Annuaire ». Pourquoi : le champ « gens » est de type « Chien[string] ». Solution : ajoute « method(string) toString() » à « Chien ».
    println(f); //! Je ne sais pas afficher un « Forme ». Pourquoi : la donnée « c » de « Boite » est de type « Chien? ». Solution : ajoute « method(string) toString() » à « Chien ».
    println(g); //! Je ne sais pas afficher un « Nage ». Solution : ajoute « method(string) toString() » à « Nage ».
    println([c]); //! Je ne sais pas afficher un « Chien[] ». Solution : ajoute « method(string) toString() » à « Chien ».
    println([b.clic]); //! Je ne sais pas afficher un « (() => int)[] ».
    let s: string = string(b); //! Je ne sais pas faire un texte avec un « Bouton ». Pourquoi : le champ « clic » est de type « () => int ».
    println(k);
    println(n.place);
}
