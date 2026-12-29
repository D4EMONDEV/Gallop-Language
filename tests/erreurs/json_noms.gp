// prenom: string as "first-name"
struct A { nom: string as "name"; name: int; }                  //! « nom » et « name » auraient le même nom en JSON.
struct B { a: int as "x"; b: int as "x"; }                      //! « a » et « b » auraient le même nom en JSON.
class C { private let secret: int as "s" = 1; }                 //! Ce nom en JSON ne sert à rien. Pourquoi : un champ « private » n'est ni lu ni écrit en JSON.
class D { weak var ami: D? as "ami"; }                          //! Ce nom en JSON ne sert à rien. Pourquoi : un champ « weak » n'est ni lu ni écrit en JSON.
class E { protected var p: int as "p" = 1; }                    //! Ce nom en JSON ne sert à rien. Pourquoi : un champ « protected » n'est ni lu ni écrit en JSON.
class F extends E { var x: int as "y" = 1; var z: int as "y" = 2; } //! « x » et « z » auraient le même nom en JSON.
enum G { H(a: int as "n", n: int) }                             //! « a » et « n » auraient le même nom en JSON.
struct Ok { a: int as "b"; b: int as "a"; private c: int = 1; d: int as "c"; }

method main() { }
