override method globale() {} //! « override » ne sert que dans une classe. Pourquoi : il remplace une méthode de la classe parente ou d'une interface.
override let X = 1; //! « override » ne sert que dans une classe. Pourquoi : il remplace une méthode de la classe parente ou d'une interface.
override class Bizarre {} //! « override » ne sert que dans une classe. Pourquoi : il remplace une méthode de la classe parente ou d'une interface.
struct S { x: int; override method f() {} } //! « override » ne sert que dans une classe. Pourquoi : il remplace une méthode de la classe parente ou d'une interface.
enum E { A override method f() {} } //! « override » ne sert que dans une classe. Pourquoi : il remplace une méthode de la classe parente ou d'une interface.
interface I {
    override method f(); //! « override » ne sert que dans une classe. Pourquoi : il remplace une méthode de la classe parente ou d'une interface.
    private method g0(); //! « g0 » est « private » : aucune classe ne pourrait l'écrire. Solution : donne-lui un corps ici.
    private method g(); //! « g » est « private » : aucune classe ne pourrait l'écrire. Solution : donne-lui un corps ici.
    private method h() { println("ok"); }
    private let x: int; //! Une interface ne contient que des méthodes. Solution : commence par « method ».
    method l() { let a = ; } //! Il manque une valeur ici.
    method k() //! Il manque « ; » après une méthode d'interface, ou « { » pour lui donner un corps.
    method m();
}
class C implements I {
    override x: int; //! Il manque « method » après « override ».
    override var y: int = ; //! Il manque « method » après « override ». | Il manque une valeur ici.
    override constructor() { let a = ; } //! Il manque « method » après « override ». | Il manque une valeur ici.
    override private method z() { let a = ; } //! Ces mots ne sont pas dans le bon ordre. Solution : écris « private » avant « override ». | Il manque une valeur ici.
    private override method w() {}
    method ouverte() {
        let a = 1;
    override method suite() {} //! « override » n'a rien à faire dans une méthode. Solution : il manque sans doute « } » un peu plus haut.
    private override method fin() {}
}
