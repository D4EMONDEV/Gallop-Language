// Ce que « throw » et « catch » refusent.
exception Panne { code: int; nom: string? = null; }
exception Autre { }
exception Pas<T> { valeur: T; }
struct Point { x: int; }
class Boite { let n: int; }
enum Sens { Nord }

method lancer(p: Panne?) {
    throw 5; //! « throw » lance une exception, pas une valeur de type « int » ; déclarez-en une : exception Erreur { message: string; }
    throw "texte"; //! ce code ne sera jamais exécuté | « throw » lance une exception, pas une valeur de type « string » ; déclarez-en une : exception Erreur { message: string; }
    throw Point { x: 1 }; //! « Point » est une struct ; pour la lancer, déclarez-la avec « exception »
    throw Boite { n: 1 }; //! « throw » lance une exception, pas une valeur de type « Boite » ; déclarez-en une : exception Erreur { message: string; }
    throw Sens.Nord; //! « throw » lance une exception, pas une valeur de type « Sens » ; déclarez-en une : exception Erreur { message: string; }
    throw p; //! cette erreur peut être null ; testez-la avant de la lancer
    throw null; //! « throw » lance une exception, pas une valeur de type « null » ; déclarez-en une : exception Erreur { message: string; }
    throw Panne; //! « Panne » est un type, pas une valeur ; pour en créer une : Panne { }
    throw inconnue; //! nom inconnu « inconnue »
}

method attraper() {
    try { println("a"); } catch (e: Point) { } //! « catch » attrape une exception, et « Point » n'en est pas une
    try { println("a"); } catch (e: int) { } //! « catch » attrape une exception, et « int » n'en est pas une
    try { println("a"); } catch (e: Panne?) { } //! une erreur attrapée n'est jamais null ; écrivez « Panne »
    try { println("a"); } catch (e: Inconnu) { } //! type inconnu « Inconnu »
    try { println("a"); } catch (e: Panne) { } catch (e: Panne) { } //! « Panne » est déjà attrapée plus haut
    try { println("a"); } catch (e) { } catch (e: Panne) { } //! « catch (e) » attrape toutes les erreurs : il doit être le dernier
    try { println("a"); } catch (e) { } catch (f) { } //! « catch (e) » attrape toutes les erreurs : il doit être le dernier
    try { println("a"); } catch (Panne) { } //! « Panne » serait ici le nom de l'erreur, quel que soit son type ; écrivez catch (e: Panne)
}

method main() { }
