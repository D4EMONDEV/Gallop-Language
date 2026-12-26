// Les tests d'un fichier importé suivent, sous son nom. Un même nom de test peut servir dans deux fichiers.
class Joueur {
    var vie: int = 10;
    method perd(n: int) { vie = max(vie - n, 0); }
}

test "un nombre" { let j = Joueur { }; j.perd(3); check(j.vie == 7); }
test "ne descend pas sous zéro" {
    let j = Joueur { };
    j.perd(30);
    check(j.vie == -20);
}
