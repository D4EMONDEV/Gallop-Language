class Jeton { let n: int; }
enum Outil { Marteau, Scie }
method(int) pareil(n: int) { return n; }
method(double) pareil(n: double) { return n; }
class Mixte { constructor(n: int) {} }
method(Jeton) jetonUn() { return Jeton { n: 1 }; }
method(Outil) outil() { return Outil.Scie; }
