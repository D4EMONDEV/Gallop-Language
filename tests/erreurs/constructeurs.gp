class P {
    let nom: string;
    var pv: int;
    let ami: P?;
    let fixe: int = 1;

    constructor() {
        nom = "a";
    } //! se terminer sans donner de valeur à : pv, ami

    constructor(nom: string) {
        nom = nom; //! écrivez this.nom
        this.nom = nom;
        pv = pv + 1; //! « pv » est lu avant d'avoir reçu une valeur
        pv += 1;
        salue(); //! n'est pas encore complet ; donnez d'abord une valeur à : ami
        let moi = this; //! n'est pas encore complet
        ami = null;
        salue();
        ami = this; //! a peut-être déjà reçu une valeur
        fixe = 2; //! a déjà une valeur par défaut
        this.nom += "x"; //! est déclaré avec « let »
    }

    constructor(b: bool) {
        ami = null;
        while (b) { nom = "x"; pv = 1; } //! ne peut pas être affecté dans une boucle
        if (b) { nom = "y"; pv = 2; return; }
        if (!b) { pv = 3; }
        nom = "z";
    } //! sans donner de valeur à : pv

    constructor(n: int) {
        if (n > 1) { nom = "a"; }
        nom = "b"; //! a peut-être déjà reçu une valeur
        pv = n; ami = null;
        return 5; //! un constructeur ne renvoie pas de valeur
    }

    constructor(autre: int) { nom = ""; pv = 0; ami = null; } //! déjà définie avec ces paramètres

    method salue() {
        nom = "b"; //! est déclaré avec « let »
    }
}

method main() {
    let a = P { nom: "a", pv: 1 }; //! créez l'objet avec P(...)
    let b = P(1.5); //! aucune surcharge de « P » n'accepte (double)
    let c = P("a").constructeur(); //! n'a pas de méthode
}
