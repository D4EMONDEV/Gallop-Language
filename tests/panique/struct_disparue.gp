// La méthode vide le tableau où se trouve la struct qu'elle modifie : elle n'a plus de place où être rangée.
struct Pion {
    nom: string;
    method vide(liste: Pion[]) { while (liste.length > 0) { liste.pop(); } nom += "!"; }
}

method main() {
    let pions = [Pion { nom: "a" + "b" }];
    pions[0].vide(pions); //! struct_disparue.gp:9:5 La place 0 n'existe pas : le tableau est vide.
}
