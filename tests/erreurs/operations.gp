class J { let nom: string; var score: int; }
struct P { x: int; }
method(bool) test(x: int) { return true; }

method main() {
    let t = [3, 1];
    let js = [J { nom: "a", score: 1 }];
    let ps = [P { x: 1 }];
    let x = t.sort(); //! cet appel ne renvoie aucune valeur
    js.sort(); //! « sort » ne sait pas classer des « J » ; donnez un critère : sortBy(x => ...)
    js.sortBy(j => j); //! un critère de tri est un nombre, un char ou une string, pas « J »
    js.sortBy(j => j.score > 1); //! pas « bool »
    js.sortBy(j => j.age); //! « J » n'a pas de champ « age »
    t.sortBy(); //! « sortBy » attend 1 argument, 0 reçu : sortBy(x => critère)
    t.sortBy(3); //! « sortBy » attend une fonction à appeler pour chaque élément : sortBy(x => critère)
    t.sort(x => x); //! « sort » attend 0 argument, 1 reçu
    t.filter(x => x + 1); //! condition de « filter » : « bool » attendu, « int » reçu
    let f = x => x + 1; //! impossible de deviner le type des paramètres ; précisez-le : (x: type) => ...
    println(x => 1); //! une valeur de type « fonction » ne peut pas être affichée
    ps.indexOf(P { x: 1 }); //! « indexOf » ne sait pas comparer des « P »
    t.contains("a"); //! argument de « contains » : « int » attendu, « string » reçu
    t.insert(1); //! « insert » attend 2 arguments, 1 reçu : insert(position, valeur)
    t.insert("a", 1); //! position de « insert » : « int » attendu
    t.any(x => t.push(x)); //! ne renvoie aucune valeur
    println(y); //! nom inconnu « y »
}
