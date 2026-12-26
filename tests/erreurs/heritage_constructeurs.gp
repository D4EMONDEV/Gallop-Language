class A { protected let y: int; let z: int; constructor(y: int) { this.y = y; z = 2; } method f() { } }
class B extends A { constructor() { } } //! le constructeur doit appeler celui de « A » : super(...)
class C extends A { constructor() { println(z); f(); super(1); super(2); } } //! « z » vient de « A » ; appelez d'abord son constructeur : super(...) | l'objet n'est pas encore complet ; appelez d'abord le constructeur de « A » : super(...) | le constructeur de « A » est déjà appelé plus haut
class D extends A { constructor() { if (true) { super(1); } } } //! « super(...) » s'exécute toujours, et une seule fois : écrivez-le directement dans le constructeur, en dehors de tout autre bloc
class E extends A { constructor() { super("a"); y = 3; this.z = 4; } } //! argument « y » de « A » : « int » attendu, « string » reçu | le champ « y » est déclaré avec « let » et n'est pas modifiable | le champ « z » est déclaré avec « let » et n'est pas modifiable
class F extends A { let u: int; } //! « F » se crée avec le constructeur de « A », qui ne donne pas de valeur à « u » ; écrivez-la ici, après « = », ou écrivez un constructeur
class G extends A { let u: int; constructor() { super(1); f(); u = 1; } } //! l'objet n'est pas encore complet ; donnez d'abord une valeur à : u
class H extends A { let u: int; constructor() { let g = () => f(); super(1); u = 1; let h = () => super(2); } } //! l'objet n'est pas encore complet et une fonction « => » l'utilise ; appelez d'abord le constructeur de « A » : super(...) | « super(...) » ne donne pas de valeur : c'est une instruction, qui s'écrit seule dans un constructeur
class I extends A { constructor(x: int) { let s = super(1); super.f(); } } //! « super(...) » ne donne pas de valeur : c'est une instruction, qui s'écrit seule dans un constructeur | l'objet n'est pas encore complet ; appelez d'abord le constructeur de « A » : super(...) | le constructeur doit appeler celui de « A » : super(...)
class J { private constructor() { } }
class K extends J { } //! le constructeur de « J » est « private » : aucune classe ne peut l'appeler, ni hériter de « J » ; « protected » le permettrait
class L extends J { constructor() { super(); } } //! le constructeur de « J » est « private » : seules les méthodes de « J » peuvent s'en servir
class M { constructor() { super(); } method f() { super.f(); } } //! « M » n'hérite d'aucune classe | « M » n'hérite d'aucune classe
class N { let a: int; protected var w: int; }
class O extends N { constructor() { super(); } } //! « N » n'a pas de constructeur ; donnez directement leur valeur à ses champs
class P extends N { constructor() { a = 2; } }
