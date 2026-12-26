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
            n = 3; //! une tâche n'a qu'une copie de l'objet qui contient « n », et ce changement serait perdu ; renvoyez plutôt le résultat, ou envoyez-le dans un Channel
            this.n++; //! une tâche n'a qu'une copie de l'objet qui contient « n », et ce changement serait perdu ; renvoyez plutôt le résultat, ou envoyez-le dans un Channel
            total = 2; //! une tâche n'a qu'une copie de « Compteur.total », et ce changement serait perdu ; renvoyez plutôt le résultat, ou envoyez-le dans un Channel
            Compteur.total++; //! une tâche n'a qu'une copie de « Compteur.total », et ce changement serait perdu ; renvoyez plutôt le résultat, ou envoyez-le dans un Channel
            p.x = 1; //! une tâche n'a qu'une copie de l'objet qui contient « p », et ce changement serait perdu ; renvoyez plutôt le résultat, ou envoyez-le dans un Channel
            p.avance(); //! une tâche n'a qu'une copie de l'objet qui contient « p », et ce changement par « avance » serait perdu ; renvoyez plutôt le résultat, ou envoyez-le dans un Channel
            t.sort(); //! une tâche n'a qu'une copie de l'objet qui contient « t », et ce changement par « sort » serait perdu ; renvoyez plutôt le résultat, ou envoyez-le dans un Channel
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
        total++; //! une tâche n'a qu'une copie de « total », et ce changement serait perdu ; renvoyez plutôt le résultat, ou envoyez-le dans un Channel
        total = 1; //! une tâche n'a qu'une copie de « total », et ce changement serait perdu ; renvoyez plutôt le résultat, ou envoyez-le dans un Channel
        p.x = 2; //! une tâche n'a qu'une copie de « p », et ce changement serait perdu ; renvoyez plutôt le résultat, ou envoyez-le dans un Channel
        p.avance(); //! une tâche n'a qu'une copie de « p », et ce changement par « avance » serait perdu ; renvoyez plutôt le résultat, ou envoyez-le dans un Channel
        t[0] = 1; //! une tâche n'a qu'une copie de « t », et ce changement serait perdu ; renvoyez plutôt le résultat, ou envoyez-le dans un Channel
        t.reverse(); //! une tâche n'a qu'une copie de « t », et ce changement par « reverse » serait perdu ; renvoyez plutôt le résultat, ou envoyez-le dans un Channel
        let g = () => { total = 2; }; //! une tâche n'a qu'une copie de « total », et ce changement serait perdu ; renvoyez plutôt le résultat, ou envoyez-le dans un Channel
        g();
        c.n = 5;            // un objet : seule la copie change
        noms.push("Léa");
        var k = 0;
        k++;
        let h = () => { k++; };
        h();
    });
    var q: int? = null;
    start(() => { q ??= 4; }); //! une tâche n'a qu'une copie de « q », et ce changement serait perdu ; renvoyez plutôt le résultat, ou envoyez-le dans un Channel
    println([1, 2].parallelMap(x => { total += x; return x; })); //! une tâche n'a qu'une copie de « total », et ce changement serait perdu ; renvoyez plutôt le résultat, ou envoyez-le dans un Channel
}
