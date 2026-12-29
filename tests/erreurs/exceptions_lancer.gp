// Ce que « throw » et « catch » refusent.
exception Panne { code: int; nom: string? = null; }
exception Autre { }
exception Pas<T> { valeur: T; }
struct Point { x: int; }
class Boite { let n: int; }
enum Sens { Nord }

method lancer(p: Panne?) {
    throw 5; //! « throw » lance une exception, pas un « int ». Solution : déclares-en une, « exception Erreur { message: string; } ».
    throw "texte"; //! Ce code ne sera jamais exécuté. | « throw » lance une exception, pas un « string ». Solution : déclares-en une, « exception Erreur { message: string; } ».
    throw Point { x: 1 }; //! « Point » est une struct, pas une exception. Solution : pour la lancer, déclare-la avec « exception ».
    throw Boite { n: 1 }; //! « throw » lance une exception, pas un « Boite ». Solution : déclares-en une, « exception Erreur { message: string; } ».
    throw Sens.Nord; //! « throw » lance une exception, pas un « Sens ». Solution : déclares-en une, « exception Erreur { message: string; } ».
    throw p; //! Cette erreur est peut-être null. Solution : teste-la avant de la lancer.
    throw null; //! « throw » lance une exception, pas un « null ». Solution : déclares-en une, « exception Erreur { message: string; } ».
    throw Panne; //! « Panne » est un type, pas une valeur. Solution : pour en créer une, écris « Panne { } ».
    throw inconnue; //! Je ne connais pas le nom « inconnue ».
}

method attraper() {
    try { println("a"); } catch (e: Point) { } //! « catch » attrape une exception, et « Point » n'en est pas une.
    try { println("a"); } catch (e: int) { } //! « catch » attrape une exception, et « int » n'en est pas une.
    try { println("a"); } catch (e: Panne?) { } //! Une erreur attrapée n'est jamais null. Solution : écris « Panne ».
    try { println("a"); } catch (e: Inconnu) { } //! Je ne connais pas le type « Inconnu ».
    try { println("a"); } catch (e: Panne) { } catch (e: Panne) { } //! « Panne » est déjà attrapée plus haut.
    try { println("a"); } catch (e) { } catch (e: Panne) { } //! « catch (e) » attrape toutes les erreurs : il doit être le dernier.
    try { println("a"); } catch (e) { } catch (f) { } //! « catch (e) » attrape toutes les erreurs : il doit être le dernier.
    try { println("a"); } catch (Panne) { } //! « Panne » serait ici le nom de l'erreur, quel que soit son type. Solution : écris « catch (e: Panne) ».
}

method main() { }
