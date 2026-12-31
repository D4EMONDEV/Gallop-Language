// « new » et « lambda » sont des noms comme les autres, même devant « is », « by » et « with ».
class Animal { }
class Chat extends Animal { let nom: string; }
struct Point { x: int; y: int; }
enum Forme { Rond(rayon: int), Vide }

method main() {
    let new: Animal = Chat { nom: "Mimi" };
    if (new is Chat) { println("un chat"); }
    if (new is Chat(c)) { println(c.nom); }
    let lambda = 3;
    if (lambda is 1 or 3) { println("un ou trois"); }
    for (let i in 0..lambda by 2) { println(i); }
    let formes = [Forme.Rond(2), Forme.Vide];
    for (let new in formes) { println(if (new is Rond(r)) r else 0); }
    let place = Point { x: 1, y: 2 };
    let copie = (new: Point) => new with { x: 5 };
    println(copie(place));
    println(lambda is 0..5 && !(lambda is 4));
}
