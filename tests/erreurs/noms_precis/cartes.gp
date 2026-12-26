let TAILLE = 3;
class Point { let x: int; let y: int; method(string) toString() { return "carte(${x}, ${y})"; } }
class Pile<T> { let t: T[] = []; method push(x: T) { t.push(x); } static method(Pile<T>) vide() { return Pile<T> { }; } }
enum Couleur { Rouge, Noir, Autre(n: int) }
class Animal { let nom: string; constructor(nom: string) { this.nom = nom; } method(string) crie() { return "..."; } }
class Chien extends Animal { constructor(nom: string) { super(nom); } override method(string) crie() { return "ouaf"; } }
interface Bruit { method(string) bruit(); }
exception Raté { pourquoi: string; }
struct Compteur { static var total: int = 0; static let MAX = 9; n: int; }
method(int) trace(x: int) { return x + 1; }
method(int) somme(a: int, b: int) { return a + b; }
private method secrete() { }
method(T) premier<T>(t: T[]) { return t[0]; }
