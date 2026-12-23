struct V { x: int; }
class P { let nom: string; var v: V; let fixe: V; }

method(V) cree() { return V { x: 1 }; }

method f(a: int, v: V) {
    a = 2; //! le paramètre « a » n'est pas modifiable
    v.x = 1; //! le paramètre « v » n'est pas modifiable
    let a = 3; //! déjà déclarée
}

method main() {
    let n = 1;
    n = 2; //! déclarée avec « let »
    n++; //! déclarée avec « let »
    let v = V { x: 1 };
    v.x = 2; //! « v » est déclarée avec « let »
    let p = P { nom: "a", v: v, fixe: v };
    p.v.x = 3;
    p.nom = "b"; //! le champ « nom » est déclaré avec « let »
    p.fixe.x = 1; //! le champ « fixe » est déclaré avec « let »
    cree().x = 5; //! copie temporaire
    "abc".length = 2; //! n'est pas modifiable
    var s = "a";
    s -= "b"; //! « -= » ne s'applique pas à « string »
    var i = 1;
    i += 1.5; //! conversion explicite
    i /= 0; //! division par zéro
    let n = 3; //! déjà déclarée
    { let n = 4; }
}
