method(int) triple(n: int) { return n * 3; }

method corps() {
    let t = [1];
    t.filter((a, b) => true); //! la fonction donnée à « filter » reçoit un seul élément
    t.filter((a: string) => true); //! les éléments de ce tableau sont de type « int », pas « string »
    t.filter(triple); //! condition de « filter » : « bool » attendu, « int » reçu
    t.map(x => { }); //! cet appel ne renvoie aucune valeur
    t.map(x => { return null; }); //! impossible de deviner le type renvoyé par cette fonction
    t.filter(x => { return x; }); //! valeur renvoyée : « bool » attendu, « int » reçu
    t.sortBy(x => { return t; }); //! un critère de tri est un nombre, un char, une string ou une date, pas « int[] »
    let f = (s: string) => true;
    t.any(f); //! « any » attend une fonction qui reçoit un « int », pas « (string) => bool »
    t.map(x => { x = 3; return x; }); //! le paramètre « x » n'est pas modifiable
    let x = 3;
    let g = () => { x = 4; }; //! « x » est déclarée avec « let » et n'est pas modifiable
    while (t.length > 0) {
        let h = () => { break; }; //! « break » hors d'une boucle
    }
    let i = (a: int, a: int) => 1; //! « a » est déjà déclarée dans ce bloc
    let k = (a: Rien) => 1; //! type inconnu « Rien »
    let l = () => inconnu; //! nom inconnu « inconnu »
    let m = () => this; //! « this » n'existe que dans les méthodes d'un type
}

method main() {}
