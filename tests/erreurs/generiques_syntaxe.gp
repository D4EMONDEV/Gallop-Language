// L'écriture des types génériques.
class A<> { } //! Il manque le nom du type que l'on choisira plus tard. Solution : écris « <T> ».
method f(x: int<int>) { } //! « int » n'attend aucun type entre « < » et « > ».
class Fini { }
method g<3>(x: int) { } //! Il manque le nom du type que l'on choisira plus tard. Solution : écris « <T> ».
class B<T { } //! Il manque « > » après les noms de types. Solution : écris « <T> ».
class Fini2 { }
method h() { let x = Pile<int>=3; } //! Il manque « ( » après le type. Solution : écris « type(valeur) ».
method i(x: Pile<>) { } //! Il manque un type ici.
method j(x: Pile<int) { } //! Il manque « > » après les types choisis. Solution : écris « Pile<int> ».
method k() { let a = 1; let b: Pile<int = 3; } //! Il manque « > » après les types choisis. Solution : écris « Pile<int> ».
class C<int> { } //! « int » est déjà un type. Pourquoi : entre « < » et « > », tu inventes un nom pour un type que l'on choisira plus tard. Solution : écris « <T> ».
method l() { let a: Pile<int>= Pile { }; } //! « >= » se lit ici comme « plus grand ou égal ». Solution : mets une espace entre « > » et « = ».
