struct Jeton { nom: string; private code: int; } //! « code » est « private » : personne ne pourrait lui donner sa valeur à la création. Solution : écris-la ici, après « = ».
class Ticket { private let code: int; private var suite: Ticket?; } //! « code » est « private » : personne ne pourrait lui donner sa valeur à la création. Solution : écris-la ici, après « = », ou dans un constructeur.
class Inconnu { private let code: Absent; } //! Je ne connais pas le type « Absent ».
class Ferme { private let code: int; private constructor(code: int) { this.code = code; } }
class Boite {
    private let code: int;
    constructor(code: int) { this.code = code; }
    private constructor() {} //! Ce constructeur peut se terminer sans donner de valeur à : code.
}
enum Feu { Rouge, Vert
    private method(int) rang() { return 1; }
    method(int) lit() { return Feu.Vert.rang(); }
}

method main() {
    let j = Jeton { nom: "a" };
    let k = Jeton { nom: "a", code: 1 }; //! « code » est « private » : seules les méthodes de « Jeton » peuvent s'en servir.
    let t = Ticket { };
    let f = Ferme(1); //! Le constructeur de « Ferme » est « private » : seules les méthodes de « Ferme » peuvent s'en servir.
    let g = Ferme { code: 1 }; //! Le constructeur de « Ferme » est « private » : seules les méthodes de « Ferme » peuvent s'en servir.
    let b = Boite(); //! « Boite(int) » attend 1 argument, et tu n'en donnes pas.
    let c = Boite { code: 1 }; //! « Boite » a un constructeur. Solution : crée l'objet avec « Boite(...) ».
    println(Feu.Rouge.rang()); //! « rang » est « private » : seules les méthodes de « Feu » peuvent s'en servir.
    let r = Feu.Rouge.rang; //! « rang » est « private » : seules les méthodes de « Feu » peuvent s'en servir.
}
