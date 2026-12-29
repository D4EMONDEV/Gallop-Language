struct A { b: B; }
struct B { a: A; } //! La struct « A » se contient elle-même. Pourquoi : sa taille serait infinie. Solution : utilise une classe.
struct C { c: C; } //! La struct « C » se contient elle-même. Pourquoi : sa taille serait infinie. Solution : utilise une classe.
class D { var d: D?; var d: int; } //! « D » a déjà un champ « d ».
class D { } //! Le type « D » existe déjà. Solution : donne un autre nom à celui-ci.
class E { weak var x: int; weak let y: E?; } //! Une référence faible désigne un objet qui peut être null. Solution : donne-lui un type de classe suivi de « ? ». | Une référence faible doit être « var ». Pourquoi : elle devient null toute seule.
class F { var a: int = this.b; var b: int = a; } //! « this » n'existe que dans les méthodes d'un type. | Je ne connais pas le nom « a ».
class G { var x: int; method x() {} } //! « G » a déjà un champ « x ».

method f(a: int) {}
method(int) f(b: int) { return 1; } //! « f(int) » existe déjà avec ces paramètres. Pourquoi : le type de retour ne suffit pas à distinguer deux méthodes.
method g(a: int, a: int) {} //! Deux paramètres s'appellent « a ».
method printf(a: int) {} //! « printf » est déjà une méthode de Gallop. Solution : choisis un autre nom.
method A() {} //! « A » est déjà le nom d'un type.
method(string) main(a: int) { return ""; } //! « main » ne prend aucun paramètre, ou un seul. Solution : écris « main(args: string[]) ». | « main » ne renvoie rien, ou un « int » pour un code de sortie.
