// Avec --leak-check, chaque test signale les objets qu'il ne libère pas.
class Noeud { var suivant: Noeud?; }
test "un cycle" {
    let a = Noeud { };
    let b = Noeud { suivant: a };
    a.suivant = b;
    check(b.suivant == a);
}
test "pas de cycle" { let a = Noeud { }; check(a.suivant == null); }
