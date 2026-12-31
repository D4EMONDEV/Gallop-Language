class A { protected let y: int; let z: int; constructor(y: int) { this.y = y; z = 2; } method f() { } }
class B extends A { constructor() { } } //! Ce constructeur doit d'abord appeler celui de « A ». Solution : ajoute « super(...); ».
class C extends A { constructor() { println(z); f(); super(1); super(2); } } //! « z » vient de « A », qui n'est pas encore construite. Solution : appelle d'abord son constructeur, « super(...) ». | L'objet n'est pas encore complet. Solution : appelle d'abord le constructeur de « A », « super(...) ». | Le constructeur de « A » est déjà appelé plus haut.
class D extends A { constructor() { if (true) { super(1); } } } //! « super(...) » s'exécute toujours, et une seule fois. Solution : écris-le directement dans le constructeur, en dehors de tout autre bloc.
class E extends A { constructor() { super("a"); y = 3; this.z = 4; } } //! Pour l'argument « y » de « A », j'attendais un « int », et tu donnes un « string ». | Tu ne peux plus changer « y » : il est déclaré avec « let ». Solution : déclare-le avec « var ». | Tu ne peux plus changer « z » : il est déclaré avec « let ». Solution : déclare-le avec « var ».
class F extends A { let u: int; } //! « u » n'a pas de valeur. Pourquoi : « F » se crée avec le constructeur de « A », qui ne la donne pas. Solution : écris-la ici, après « = », ou écris un constructeur.
class G extends A { let u: int; constructor() { super(1); f(); u = 1; } } //! L'objet n'est pas encore complet. Solution : donne d'abord une valeur à : u.
class H extends A { let u: int; constructor() { let g = () => f(); super(1); u = 1; let h = () => super(2); } } //! L'objet n'est pas encore complet, et une fonction « => » s'en sert. Solution : appelle d'abord le constructeur de « A », « super(...) ». | « super(...) » ne donne pas de valeur. Solution : écris-le seul sur sa ligne, dans un constructeur.
class I extends A { constructor(x: int) { let s = super(1); super.f(); } } //! « super(...) » ne donne pas de valeur. Solution : écris-le seul sur sa ligne, dans un constructeur. | L'objet n'est pas encore complet. Solution : appelle d'abord le constructeur de « A », « super(...) ». | Ce constructeur doit d'abord appeler celui de « A ». Solution : ajoute « super(...); ».
class J { private constructor() { } }
class K extends J { } //! « K » ne peut pas hériter de « J ». Pourquoi : le constructeur de « J » est « private », et aucune autre classe ne peut l'appeler. Solution : rends-le « protected ».
class L extends J { constructor() { super(); } } //! Le constructeur de « J » est « private » : seules les méthodes de « J » peuvent s'en servir.
class M { constructor() { super(); } method f() { super.f(); } } //! « M » n'hérite d'aucune classe : « super » ne désigne rien.
class N { let a: int; protected var w: int; }
class O extends N { constructor() { super(); } } //! « N » n'a pas de constructeur. Solution : donne directement leur valeur à ses champs. | Ce constructeur peut se terminer sans donner de valeur à : a, w.
class P extends N { constructor() { a = 2; } } //! Ce constructeur peut se terminer sans donner de valeur à : w.
