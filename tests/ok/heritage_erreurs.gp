// Une erreur qui n'a qu'un chemin pour sortir, à travers l'héritage. Rien ne doit s'exécuter après l'appel.
exception Non { de: string; }

// Par un constructeur reçu.
class Refus { let n: int; constructor(n: int) { if (n > 1) { throw Non { de: "Refus" }; } this.n = n; } }
class Suite extends Refus { }
class Fin extends Suite { var x: int = 4; }
method recu() { let s = Fin(2); println("après ${s.n} ${s.x}"); }

// Par super(...).
class Porte { constructor(n: int) { if (n > 1) { throw Non { de: "Porte" }; } } }
class Volet extends Porte { let n: int; constructor(n: int) { super(n); println("après super"); this.n = n; } }
method parent() { let v = Volet(2); println("après ${v.n}"); }

// Par une classe qui hérite : celle que l'on voit ne lance jamais rien.
class Calme { method agit() { println("calme"); } method lance() { agit(); println("après agit"); } }
class Vif extends Calme { override method agit() { throw Non { de: "Vif" }; } }
method heritiere(c: Calme) { c.agit(); println("après"); }

// Par une classe « abstract », puis par super.agit().
abstract class Vide { abstract method(int) vaut(); method(int) deux() { return vaut() + vaut(); } }
class Plein extends Vide { override method(int) vaut() { throw Non { de: "Plein" }; } }
class Encore extends Vif { override method agit() { super.agit(); println("après super.agit()"); } }

// Par la valeur par défaut d'un champ de la classe parente.
method(int) rate() { throw Non { de: "rate" }; }
class Champ { let n: int = rate(); }
class Sous extends Champ { let m: int = 2; }
class Creee extends Champ { constructor() { println("jamais"); } }

method essai(f: () => void) { try { f(); println("rien"); } catch (e: Non) { println("non : ${e.de}"); } }

method main() {
    println(Fin(1).n + Volet(1).n);
    essai(recu);
    essai(parent);
    essai(() => heritiere(Calme { }));
    essai(() => heritiere(Vif { }));
    essai(() => heritiere(Encore { }));
    essai(() => Vif { }.lance());
    essai(() => { println(Plein { }.deux()); });
    essai(() => { println(Sous { }.m); });
    essai(() => { println(Creee().n); });
}
