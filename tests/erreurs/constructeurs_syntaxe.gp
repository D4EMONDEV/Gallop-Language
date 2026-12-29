struct S { x: int; constructor(x: int) {} } //! Une struct n'a pas de constructeur. Solution : pour la créer, écris « S { champ: valeur } ».
class C { constructor C() {} } //! Un constructeur n'a pas de nom. Solution : écris « constructor(...) { ... } ».
constructor() {} //! Un constructeur s'écrit à l'intérieur d'une classe.
class D { var constructor: int; } //! « constructor » est un mot de Gallop : il ne peut pas servir de nom. Solution : choisis un autre nom.
method f() {}
