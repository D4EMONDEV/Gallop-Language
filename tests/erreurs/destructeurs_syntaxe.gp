struct S { a: int; destructor() { let x = ; } } //! une struct n'a pas de destructeur : elle est copiée | expression attendue
enum E { A, B(x: int) destructor() { } } //! un enum n'a pas de destructeur
interface I { destructor() { } method f(); } //! une interface n'a pas de destructeur : chaque classe écrit le sien
interface I2 { destructor(); } //! une interface n'a pas de destructeur
class A { let n: int; destructor() { println(n); } destructor() { } } //! « A » a déjà un destructeur
class B { private destructor() { } let k: int; } //! un destructeur n'est pas « private »
class C { destructor { } let k: int; } //! « ( » attendu après « destructor »
class D { destructor(force: bool) { let x = ; } } //! un destructeur n'a pas de paramètres | expression attendue
class F { override destructor() { let x = ; } } //! « method » attendu après « override » | expression attendue
class G { method destructor() { } } //! « destructor » est un mot-clé
class H { var destructor: int; } //! « destructor » est un mot-clé
class J { destructor J() { } } //! un destructeur n'a pas de nom : destructor() { ... }
class K { destructor(); let p: int; } //! « { » attendu pour ouvrir le bloc
class L { x destructor() { } } //! « let », « var », « method », « constructor » ou « destructor » attendu dans une classe
destructor() { } //! un destructeur se déclare à l'intérieur d'une classe
method main() { }
