import interfaces.voisin;

interface Animal { method(string) cri(); }
interface Nageur { method nage(); }
class Chien implements Animal, Nageur { method(string) cri() { return ""; } method nage() {} }
class Chat implements Animal { method(string) cri() { return ""; } }
class Pierre { }
struct Point { x: int; }
let CHIFFRE = 3;

method motifs(a: Animal, b: Animal?) {
    match (a) { Chien => {} Chat => {} } //! un « match » sur « Animal » doit se terminer par « else »
    match (b) { null => {} Chien => {} } //! doit se terminer par « else »
    match (a) { Pierre => {} else => {} } //! ce cas n'arrive jamais : « Pierre » n'implémente pas « Animal »
    match (a) { Point => {} else => {} } //! un motif sur « Animal » est le nom d'une classe ; « Point » n'en est pas une
    match (a) { Zut => {} else => {} } //! un motif sur « Animal » est le nom d'une classe ; « Zut » n'en est pas un
    match (a) { Cachee(c) => { c.bonjour(); } else => {} } //! ce nom est « private » dans
    match (a) { Animal => {} else => {} } //! cette valeur est toujours de type « Animal » ; écrivez « else »
    match (a) { CHIFFRE => {} else => {} } //! ce motif est de type « int », mais la valeur examinée est de type « Animal »
    match (a) { "a" => {} else => {} } //! ce motif est de type « string »
    match (a) { Chien => {} Chien(c) => {} else => {} } //! ce cas est déjà traité plus haut
    match (a) { Nageur => {} Chien => {} else => {} } //! ce cas est déjà traité plus haut
    match (a) { Chien => {} Nageur => {} else => {} }
    match (a) { Chien(c, d) => {} else => {} } //! « Chien(x) » donne un seul nom, celui de l'objet
    match (a) { Chat() => {} else => {} } //! « Chat(x) » donne un seul nom, celui de l'objet
    match (a) { Chien(c), Chat => {} else => {} } //! un cas qui nomme ses données doit être seul
    match (a) { null => {} else => {} } //! n'est jamais null
}

method main() { }
