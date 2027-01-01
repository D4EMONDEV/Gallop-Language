class P {
    let nom: string;
    var pv: int;
    let ami: P?;
    let fixe: int = 1;

    constructor() {
        nom = "a";
    } //! Ce constructeur peut se terminer sans donner de valeur à : pv, ami.

    constructor(nom: string) {
        nom = nom; //! « nom » désigne ici le paramètre. Solution : pour changer le champ, écris « this.nom ».
        this.nom = nom;
        pv = pv + 1; //! Tu lis le champ « pv » avant de lui avoir donné une valeur.
        pv += 1;
        salue(); //! L'objet n'est pas encore complet. Solution : donne d'abord une valeur à : ami.
        let moi = this; //! L'objet n'est pas encore complet. Solution : donne d'abord une valeur à : ami.
        ami = null;
        salue();
        ami = this; //! « ami » a peut-être déjà reçu une valeur. Pourquoi : il est déclaré avec « let », et n'en reçoit qu'une.
        fixe = 2; //! Tu ne peux plus changer « fixe » : il est déclaré avec « let » et a déjà une valeur par défaut.
        this.nom += "x"; //! Tu ne peux plus changer « nom » : il est déclaré avec « let ». Solution : déclare-le avec « var ».
    }

    constructor(b: bool) {
        ami = null;
        while (b) { nom = "x"; pv = 1; } //! Tu ne peux pas donner sa valeur à « nom » dans une boucle. Pourquoi : il est déclaré avec « let », et n'en reçoit qu'une.
        if (b) { nom = "y"; pv = 2; return; }
        if (!b) { pv = 3; }
        nom = "z";
    } //! Ce constructeur peut se terminer sans donner de valeur à : pv.

    constructor(n: int) {
        if (n > 1) { nom = "a"; }
        nom = "b"; //! « nom » a peut-être déjà reçu une valeur. Pourquoi : il est déclaré avec « let », et n'en reçoit qu'une.
        pv = n; ami = null;
        return 5; //! Un constructeur ne renvoie pas de valeur. Solution : écris « return; ».
    }

    constructor(autre: int) { nom = ""; pv = 0; ami = null; } //! « P(int) » existe déjà avec ces paramètres.

    constructor(x: int[]) { this("a"); } //! Un constructeur ne peut pas en appeler un autre de la même classe. Solution : donne ici une valeur à chaque champ, ou remplace ce constructeur par une méthode « static » : « static method(P) nom(...) { return P(...); } ».

    method salue() {
        nom = "b"; //! Tu ne peux plus changer « nom » : il est déclaré avec « let ». Solution : déclare-le avec « var ».
    }
}

method main() {
    let a = P { nom: "a", pv: 1 }; //! « P » a un constructeur. Solution : crée l'objet avec « P(...) ».
    let b = P(1.5); //! Aucune méthode « P » n'accepte (double).
    let c = P("a").constructeur(); //! « P » n'a pas de méthode « constructeur ».
}
