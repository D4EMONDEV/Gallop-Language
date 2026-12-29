// Les objets que « with » ne copie pas, et les champs que garde leur constructeur.
struct Point { x: int; y: int; }
class Fichier { let nom: string; destructor() { println(nom); } }
class Journal extends Fichier { let lignes: int; }
class Base { let a: int; }
class Fermee extends Base { destructor() { } }
class Fraction {
    let haut: int;
    var bas: int;
    protected var garde: int = 0;
    private var secret: int = 0;
    constructor(haut: int, bas: int) { this.haut = haut; this.bas = bas; }
    method(Fraction) plus() { return this with { haut: haut * 2, secret: 1 }; }
}
class Tiers extends Fraction { method(Fraction) autre() { return this with { haut: 1, garde: 2 }; } } //! « haut » est déclaré avec « let » : seul un constructeur de « Fraction » lui donne une valeur. Solution : crée l'objet avec « Fraction(...) ».
class Moitie {
    let a: int;
    var b: Moitie?;
    constructor(a: int) { b = this with { a: 3 }; this.a = a; } //! L'objet n'est pas encore complet. Solution : donne d'abord une valeur à : a.
}

method main() {
    let p = Point { x: 1, y: 2 };
    let j = Fichier { nom: "a" } with { nom: "b" }; //! Les objets « Fichier » ne se copient pas. Pourquoi : leur destructeur servirait alors deux fois.
    let k = Journal { nom: "a", lignes: 1 } with { lignes: 2 }; //! Les objets « Fichier » ne se copient pas. Pourquoi : leur destructeur servirait alors deux fois.
    let l = Base { a: 1 } with { a: 2 }; //! Cet objet ne se copie pas. Pourquoi : c'est peut-être un « Fermee », dont le destructeur servirait alors deux fois.
    let m = Fraction(1, 2) with { haut: 2, bas: 3 }; //! « haut » est déclaré avec « let » : seul un constructeur de « Fraction » lui donne une valeur. Solution : crée l'objet avec « Fraction(...) ».
    let n = Fraction(1, 2) with { garde: 1, secret: 2 }; //! « garde » est « protected » : seules « Fraction » et les classes qui en héritent peuvent s'en servir. | « secret » est « private » : seules les méthodes de « Fraction » peuvent s'en servir.
    let t = println("a") with { x: 1 }; //! Cet appel ne renvoie aucune valeur.
    let u: int = p with { x: 1 }; //! Pour la variable « u », j'attendais un « int », et tu donnes un « Point ».
    (p with { x: 1 }).x = 3; //! On ne peut pas donner une valeur à ceci.
    p with { x: 1 }; //! Cette ligne ne fait rien.
    let canal = Channel<int>() with { }; //! « Channel<int> » désigne quelque chose d'unique, qui ne se copie pas.
}
