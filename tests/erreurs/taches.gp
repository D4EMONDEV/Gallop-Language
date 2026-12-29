// Une tâche travaille sur une copie de ce qui l'entoure : ces changements seraient perdus.
struct Point {
    x: int;
    method avance() { x++; }
    method(int) lit() { return x; }
}

class Compteur {
    static var total: int = 0;
    var n: int = 0;
    var p: Point = Point { x: 0 };
    var t: int[2] = [1, 2];
    method lance() {
        start(() => {
            n = 3; //! Ce changement serait perdu. Pourquoi : une tâche n'a qu'une copie de l'objet qui contient « n ». Solution : renvoie plutôt le résultat, ou envoie-le dans un Channel.
            this.n++; //! Ce changement serait perdu. Pourquoi : une tâche n'a qu'une copie de l'objet qui contient « n ». Solution : renvoie plutôt le résultat, ou envoie-le dans un Channel.
            total = 2; //! Ce changement serait perdu. Pourquoi : une tâche n'a qu'une copie de « Compteur.total ». Solution : renvoie plutôt le résultat, ou envoie-le dans un Channel.
            Compteur.total++; //! Ce changement serait perdu. Pourquoi : une tâche n'a qu'une copie de « Compteur.total ». Solution : renvoie plutôt le résultat, ou envoie-le dans un Channel.
            p.x = 1; //! Ce changement serait perdu. Pourquoi : une tâche n'a qu'une copie de l'objet qui contient « p ». Solution : renvoie plutôt le résultat, ou envoie-le dans un Channel.
            p.avance(); //! Ce changement par « avance » serait perdu. Pourquoi : une tâche n'a qu'une copie de l'objet qui contient « p ». Solution : renvoie plutôt le résultat, ou envoie-le dans un Channel.
            t.sort(); //! Ce changement par « sort » serait perdu. Pourquoi : une tâche n'a qu'une copie de l'objet qui contient « t ». Solution : renvoie plutôt le résultat, ou envoie-le dans un Channel.
            println("${n} ${total} ${p.lit()}");
        });
    }
}

method main() {
    var total = 0;
    var p = Point { x: 1 };
    var t: int[2] = [1, 2];
    let c = Compteur { };
    let noms: string[] = [];
    start(() => {
        total++; //! Ce changement serait perdu. Pourquoi : une tâche n'a qu'une copie de « total ». Solution : renvoie plutôt le résultat, ou envoie-le dans un Channel.
        total = 1; //! Ce changement serait perdu. Pourquoi : une tâche n'a qu'une copie de « total ». Solution : renvoie plutôt le résultat, ou envoie-le dans un Channel.
        p.x = 2; //! Ce changement serait perdu. Pourquoi : une tâche n'a qu'une copie de « p ». Solution : renvoie plutôt le résultat, ou envoie-le dans un Channel.
        p.avance(); //! Ce changement par « avance » serait perdu. Pourquoi : une tâche n'a qu'une copie de « p ». Solution : renvoie plutôt le résultat, ou envoie-le dans un Channel.
        t[0] = 1; //! Ce changement serait perdu. Pourquoi : une tâche n'a qu'une copie de « t ». Solution : renvoie plutôt le résultat, ou envoie-le dans un Channel.
        t.reverse(); //! Ce changement par « reverse » serait perdu. Pourquoi : une tâche n'a qu'une copie de « t ». Solution : renvoie plutôt le résultat, ou envoie-le dans un Channel.
        let g = () => { total = 2; }; //! Ce changement serait perdu. Pourquoi : une tâche n'a qu'une copie de « total ». Solution : renvoie plutôt le résultat, ou envoie-le dans un Channel.
        g();
        c.n = 5;            // un objet : seule la copie change
        noms.push("Léa");
        var k = 0;
        k++;
        let h = () => { k++; };
        h();
    });
    var q: int? = null;
    start(() => { q ??= 4; }); //! Ce changement serait perdu. Pourquoi : une tâche n'a qu'une copie de « q ». Solution : renvoie plutôt le résultat, ou envoie-le dans un Channel.
    println([1, 2].parallelMap(x => { total += x; return x; })); //! Ce changement serait perdu. Pourquoi : une tâche n'a qu'une copie de « total ». Solution : renvoie plutôt le résultat, ou envoie-le dans un Channel.
}
