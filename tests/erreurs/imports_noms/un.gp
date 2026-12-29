class Jeton { let n: int; }
enum Couleur { Rouge }
private class Secret { let n: int; }
private method(int) cache() { return Secret { n: 1 }.n; }
method(int) pareil(n: int) { return cache(); }
method(double) pareil(n: double) { return n; }
class Mixte { constructor(n: int) {} }
method(Jeton) jetonUn() { return Jeton { n: 1 }; }
method(string) local() { return Local { }; } //! Je ne connais pas le type « Local ». Pourquoi : ce nom vient de imports_noms.gp. Solution : ajoute « import imports_noms; ».
method(int) faux() { return main(); } //! Je ne connais pas la méthode « main ».
