method(int) triple(n: int) { return n * 3; }

method corps() {
    let t = [1];
    t.filter((a, b) => true); //! La fonction donnée à « filter » reçoit un seul élément. Solution : écris « filter(x => condition) ».
    t.filter((a: string) => true); //! Les éléments de ce tableau sont de type « int », pas « string ».
    t.filter(triple); //! Pour la condition de « filter », j'attendais un « bool », et tu donnes un « int ».
    t.map(x => { }); //! Cet appel ne renvoie aucune valeur.
    t.map(x => { return null; }); //! Je n'arrive pas à deviner le type que renvoie cette fonction.
    t.filter(x => { return x; }); //! Pour la valeur renvoyée, j'attendais un « bool », et tu donnes un « int ».
    t.sortBy(x => { return t; }); //! Un critère de tri est un nombre, un caractère, un texte ou une date, et tu donnes un « int[] ».
    let f = (s: string) => true;
    t.any(f); //! « any » attend une fonction qui reçoit un « int », et tu donnes un « (string) => bool ».
    t.map(x => { x = 3; return x; }); //! Tu ne peux pas changer le paramètre « x ». Solution : copie-le dans une « var ».
    let x = 3;
    let g = () => { x = 4; }; //! Tu ne peux plus changer « x » : il est déclaré avec « let ». Solution : déclare-le avec « var ».
    while (t.length > 0) {
        let h = () => { break; }; //! « break » ne s'écrit que dans une boucle.
    }
    let i = (a: int, a: int) => 1; //! « a » est déjà déclaré dans ce bloc. Solution : choisis un autre nom.
    let k = (a: Rien) => 1; //! Je ne connais pas le type « Rien ».
    let l = () => inconnu; //! Je ne connais pas le nom « inconnu ».
    let m = () => this; //! « this » n'existe que dans les méthodes d'un type.
}

method main() {}
