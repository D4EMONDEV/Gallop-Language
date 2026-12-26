// L'écriture des types génériques.
class A<> { } //! nom attendu pour le type que l'on choisira plus tard : <T>
method f(x: int<int>) { } //! « int » n'attend aucun type entre « < » et « > »
class Fini { }
method g<3>(x: int) { } //! nom attendu pour le type que l'on choisira plus tard : <T>
class B<T { } //! « > » attendu après les noms de types : <T>
class Fini2 { }
method h() { let x = Pile<int>=3; } //! « ( » attendu après le type : une conversion s'écrit type(valeur)
method i(x: Pile<>) { } //! type attendu
method j(x: Pile<int) { } //! « > » attendu après les types choisis : Pile<int>
method k() { let a = 1; let b: Pile<int = 3; } //! « > » attendu après les types choisis : Pile<int>
class C<int> { } //! « int » existe déjà ; donnez un nom au type que l'on choisira plus tard : <T>
method l() { let a: Pile<int>= Pile { }; } //! séparez « > » et « = » par une espace
