import interfaces.voisin;
import interfaces.autre;

interface Animal { method(string) cri(); }
interface Nageur { method nage(); }
class Chien implements Animal, Nageur { method(string) cri() { return ""; } method nage() {} }
class Chat implements Animal { method(string) cri() { return ""; } }
class Pierre { }

let Faux = 3; //! « Faux » est déjà le nom d'un type.
class Faux implements Animal { method(string) cri() { return ""; } }
method doubles(a: Voisine) {
    match (a) { Jumeau => {} else => {} } //! « Jumeau » est déclaré dans interfaces/voisin.gp et dans interfaces/autre.gp : je ne sais pas lequel choisir. Solution : écris « voisin.Jumeau » ou « autre.Jumeau ».
}
method faux(a: Animal) { match (a) { Faux => {} else => {} } }
method motifs(a: Animal, b: Animal?) {
    match (b) { Chien => {} else => { println(b.cri()); } } //! Cette valeur, de type « Animal? », est peut-être null. Solution : teste-la d'abord avec « != null », ou utilise « ?. », « ?? » ou « ! ».
    match (a) { Animal.Chien => {} else => {} } //! Pour un « Animal », un cas est le nom d'une classe, et « Animal.Chien » n'en est pas une. Pourquoi : « Animal » n'est pas un fichier importé ici.
    match (a) { else => {} Chien => {} } //! « else » doit être le dernier cas du « match ».
    match (Pierre { }) { Pierre => {} else => {} } //! « match » n'a rien à distinguer : aucune classe n'hérite de « Pierre ».
    match (a) { Chien(c) => { c = Chien { }; } else => {} } //! Tu ne peux pas changer « c » : ce nom vient d'un cas.
    match (a) { Chien(_) => { a.nage(); } else => {} } //! « Animal » n'a pas de méthode « nage ». Solution : pour appeler celle de « Chien », retrouve d'abord cette classe, « if (x is Chien(c)) { ... } ».
}
method main() { }
