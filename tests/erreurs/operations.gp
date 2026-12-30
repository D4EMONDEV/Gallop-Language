class J { let nom: string; var score: int; }
struct P { x: int; }
method(bool) test(x: int) { return true; }

method main() {
    let t = [3, 1];
    let js = [J { nom: "a", score: 1 }];
    let ps = [P { x: 1 }];
    let x = t.sort(); //! Cet appel ne renvoie aucune valeur. Pourquoi : « sort » trie le tableau lui-même, au lieu d'en donner un autre. Solution : écris d'abord « t.sort(); », puis sers-toi de « t ».
    js.sort(); //! « sort » ne sait pas classer des « J ». Solution : donne un critère, « sortBy(x => ...) ».
    js.sortBy(j => j); //! Un critère de tri est un nombre, un caractère, un texte ou une date, et tu donnes un « J ».
    js.sortBy(j => j.score > 1); //! Un critère de tri est un nombre, un caractère, un texte ou une date, et tu donnes un « bool ».
    js.sortBy(j => j.age); //! « J » n'a pas de champ « age ».
    t.sortBy(); //! « sortBy » attend 1 argument, et tu n'en donnes pas. Solution : écris « sortBy(x => critère) ».
    t.sortBy(3); //! « sortBy » attend une fonction à appeler pour chaque élément. Solution : écris « sortBy(x => critère) ».
    t.sort(x => x); //! « sort » attend 0 argument, et tu en donnes 1. Solution : écris « sortBy(x => ...) ».
    t.filter(x => x + 1); //! Pour la condition de « filter », j'attendais un « bool », et tu donnes un « int ».
    let f = x => x + 1; //! Je n'arrive pas à deviner le type des paramètres. Solution : écris « (x: type) => ... ».
    println(x => 1); //! Je ne sais pas afficher un « fonction ».
    ps.indexOf(1); //! Pour l'argument de « indexOf », j'attendais un « P », et tu donnes un « int ».
    t.contains("a"); //! Pour l'argument de « contains », j'attendais un « int », et tu donnes un « string ».
    t.insert(1); //! « insert » attend 2 arguments, et tu en donnes 1. Solution : écris « insert(position, valeur) ».
    t.insert("a", 1); //! Pour la position de « insert », j'attendais un « int », et tu donnes un « string ».
    t.any(x => t.push(x)); //! Cet appel ne renvoie aucune valeur.
    println(y); //! Je ne connais pas le nom « y ».
}
