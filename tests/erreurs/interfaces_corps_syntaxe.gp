override method globale() {} //! « override » ne sert que dans une classe, pour remplacer une méthode de la classe parente ou d'une interface
override let X = 1; //! « override » ne sert que dans une classe, pour remplacer une méthode de la classe parente ou d'une interface
override class Bizarre {} //! « override » ne sert que dans une classe, pour remplacer une méthode de la classe parente ou d'une interface
struct S { x: int; override method f() {} } //! « override » ne sert que dans une classe, pour remplacer une méthode de la classe parente ou d'une interface
enum E { A override method f() {} } //! « override » ne sert que dans une classe, pour remplacer une méthode de la classe parente ou d'une interface
interface I {
    override method f(); //! « override » ne sert que dans une classe, pour remplacer une méthode de la classe parente ou d'une interface
    private method g0(); //! « g0 » est « private » : aucune classe ne pourrait l'écrire ; donnez-lui un corps
    private method g(); //! « g » est « private » : aucune classe ne pourrait l'écrire ; donnez-lui un corps
    private method h() { println("ok"); }
    private let x: int; //! « method » attendu : une interface ne contient que des méthodes
    method l() { let a = ; } //! expression attendue
    method k() //! « ; » attendu après une méthode d'interface, ou « { » pour lui donner un corps
    method m();
}
class C implements I {
    override x: int; //! « method » attendu après « override »
    override var y: int = ; //! « method » attendu après « override » | expression attendue
    override constructor() { let a = ; } //! « method » attendu après « override » | expression attendue
    override private method z() { let a = ; } //! « private » se place avant « override » | expression attendue
    private override method w() {}
    method ouverte() {
        let a = 1;
    override method suite() {} //! « override » dans le corps d'une méthode ; il manque sans doute « } » avant
    private override method fin() {}
}
