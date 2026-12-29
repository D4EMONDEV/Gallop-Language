struct S { a: int; destructor() { let x = ; } } //! Une struct n'a pas de destructeur. Pourquoi : elle est copiée, et chaque copie le lancerait. Solution : utilise une classe. | Il manque une valeur ici.
enum E { A, B(x: int) destructor() { } } //! Un enum n'a pas de destructeur. Solution : range dans un cas un objet qui a le sien.
interface I { destructor() { } method f(); } //! Une interface n'a pas de destructeur : chaque classe écrit le sien.
interface I2 { destructor(); } //! Une interface n'a pas de destructeur : chaque classe écrit le sien.
class A { let n: int; destructor() { println(n); } destructor() { } } //! « A » a déjà un destructeur.
class B { private destructor() { } let k: int; } //! Un destructeur n'est pas « private ». Pourquoi : personne ne l'appelle, il se lance tout seul. Solution : retire « private ».
class C { destructor { } let k: int; } //! Il manque « ( » après « destructor ».
class D { destructor(force: bool) { let x = ; } } //! Un destructeur n'a pas de paramètres. Pourquoi : personne ne l'appelle, il se lance tout seul. | Il manque une valeur ici.
class F { override destructor() { let x = ; } } //! Il manque « method » après « override ». | Il manque une valeur ici.
class G { method destructor() { } } //! « destructor » est un mot de Gallop : il ne peut pas servir de nom. Solution : choisis un autre nom.
class H { var destructor: int; } //! « destructor » est un mot de Gallop : il ne peut pas servir de nom. Solution : choisis un autre nom.
class J { destructor J() { } } //! Un destructeur n'a pas de nom. Solution : écris « destructor() { ... } ».
class K { destructor(); let p: int; } //! Il manque « { » pour ouvrir le bloc.
class L { x destructor() { } } //! Je ne comprends pas ce que tu déclares dans cette classe. Solution : commence par « let », « var », « method », « constructor » ou « destructor ».
destructor() { } //! Un destructeur s'écrit à l'intérieur d'une classe.
method main() { }
