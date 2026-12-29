import interfaces.voisin;

interface Animal { method(string) cri(); }
interface Nageur { method nage(); }
class Chien implements Animal, Nageur { method(string) cri() { return ""; } method nage() {} }
class Chat implements Animal { method(string) cri() { return ""; } }
class Pierre { }
struct Point { x: int; }
let CHIFFRE = 3;

method motifs(a: Animal, b: Animal?) {
    match (a) { Chien => {} Chat => {} } //! Un « match » sur un « Animal » doit se terminer par « else ».
    match (b) { null => {} Chien => {} } //! Un « match » sur un « Animal? » doit se terminer par « else ».
    match (a) { Pierre => {} else => {} } //! Ce cas n'arrive jamais : « Pierre » n'implémente pas « Animal ».
    match (a) { Point => {} else => {} } //! Pour un « Animal », un cas est le nom d'une classe, et « Point » n'en est pas une.
    match (a) { Zut => {} else => {} } //! Pour un « Animal », un cas est le nom d'une classe, et « Zut » n'en est pas une.
    match (a) { Cachee(c) => { c.bonjour(); } else => {} } //! Pour un « Animal », un cas est le nom d'une classe, et « Cachee » n'en est pas une. Pourquoi : ce nom est « private » dans interfaces/voisin.gp.
    match (a) { Animal => {} else => {} } //! Cette valeur est toujours de type « Animal ». Solution : écris « else ».
    match (a) { CHIFFRE => {} else => {} } //! Ce cas est de type « int », mais la valeur examinée est de type « Animal ».
    match (a) { "a" => {} else => {} } //! Ce cas est de type « string », mais la valeur examinée est de type « Animal ».
    match (a) { Chien => {} Chien(c) => {} else => {} } //! Ce cas est déjà traité plus haut.
    match (a) { Nageur => {} Chien => {} else => {} } //! Ce cas est déjà traité plus haut.
    match (a) { Chien => {} Nageur => {} else => {} }
    match (a) { Chien(c, d) => {} else => {} } //! « Chien(x) » donne un seul nom, celui de l'objet.
    match (a) { Chat() => {} else => {} } //! « Chat(x) » donne un seul nom, celui de l'objet.
    match (a) { Chien(c), Chat => {} else => {} } //! Un cas qui nomme ses données doit être seul avant « => ».
    match (a) { null => {} else => {} } //! Une valeur de type « Animal » n'est jamais null.
}

method main() { }
