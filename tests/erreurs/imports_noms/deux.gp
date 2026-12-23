class Jeton { let n: int; }
enum Couleur { Rouge }
method(int) pareil(n: int) { return n; }
method(string) pareil(s: string) { return s; }
method(int) commun(n: int) { return n; }
method(int) Mixte(n: int) { return n; }
method(Jeton) jetonDeux() { return Jeton { n: 2 }; }
class Double {}
class Double {} //! le type « Double » est déjà défini
method Double() {} //! « Double » est déjà le nom d'un type
method main() {}
method(int) main() { return "a"; } //! « main() » est déjà définie avec ces paramètres | « int » attendu, « string » reçu
