class Jeton { let n: int; }
enum Couleur { Rouge }
method(int) pareil(n: int) { return n; }
method(string) pareil(s: string) { return s; }
method(int) commun(n: int) { return n; }
method(int) Mixte(n: int) { return n; }
method(Jeton) jetonDeux() { return Jeton { n: 2 }; }
class Double {}
class Double {} //! Le type « Double » existe déjà. Solution : donne un autre nom à celui-ci.
method Double() {} //! « Double » est déjà le nom d'un type.
method main() {}
method(int) main() { return "a"; } //! « main() » existe déjà avec ces paramètres. Pourquoi : le type de retour ne suffit pas à distinguer deux méthodes. | Pour la valeur renvoyée, j'attendais un « int », et tu donnes un « string ».
