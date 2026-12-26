import interfaces.voisin;
import interfaces.autre;

interface Animal { method(string) cri(); }
interface Nageur { method nage(); }
class Chien implements Animal, Nageur { method(string) cri() { return ""; } method nage() {} }
class Chat implements Animal { method(string) cri() { return ""; } }
class Pierre { }

let Faux = 3; //! « Faux » est déjà le nom d'un type
class Faux implements Animal { method(string) cri() { return ""; } }
method doubles(a: Voisine) {
    match (a) { Jumeau => {} else => {} } //! « Jumeau » est déclaré dans
}
method faux(a: Animal) { match (a) { Faux => {} else => {} } }
method motifs(a: Animal, b: Animal?) {
    match (b) { Chien => {} else => { println(b.cri()); } } //! peut être null
    match (a) { Animal.Chien => {} else => {} } //! « Animal.Chien » n'en est pas un
    match (a) { else => {} Chien => {} } //! « else » doit être le dernier cas
    match (Pierre { }) { Pierre => {} else => {} } //! aucune classe n'hérite de « Pierre » : « match » n'a rien à distinguer
    match (a) { Chien(c) => { c = Chien { }; } else => {} } //! « c »
    match (a) { Chien(_) => { a.nage(); } else => {} } //! « Animal » n'a pas de méthode « nage » ; pour appeler celle de « Chien »
}
method main() { }
