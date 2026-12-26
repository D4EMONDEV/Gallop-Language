// Ce que l'on ne peut pas donner à start ni à parallelMap, et ce qu'ils ne renvoient pas.
extern "stdio.h" { class FILE; method(FILE) fopen(chemin: string, mode: string); method(int) feof(f: FILE); }

struct Etui { f: FILE; }

method(int) deuxFois(n: int) { return n * 2; }
method(int) choix() { return 1; }
method(int) choix(n: int) { return n; }

method lancer() {
    start(3); //! « start » attend une fonction, pas une valeur de type « int » ; écrivez start(() => ...) pour que ce calcul se fasse dans la tâche
    start(deuxFois(3)); //! « start » attend une fonction, pas une valeur de type « int » ; écrivez start(() => ...) pour que ce calcul se fasse dans la tâche
    start(deuxFois); //! la fonction donnée à « start » n'attend aucun argument ; donnez-les vous-même : start(() => travail(x))
    start(x => x); //! la fonction donnée à « start » n'attend aucun argument ; donnez-les vous-même : start(() => travail(x))
    start(() => 1, 2); //! « start » attend une seule fonction, 2 arguments reçus : start(() => ...)
    start(); //! « start » attend une seule fonction, 0 argument reçu : start(() => ...)
    start(choix).wait();
    [1].parallelMap(); //! « parallelMap » attend 1 argument, 0 reçu : parallelMap(x => valeur)
    [1].parallelMap(3); //! « parallelMap » attend une fonction à appeler pour chaque élément : parallelMap(x => valeur)
    [1].parallelMap(choix);
    println([1].parallelMap(x => { })); //! cette fonction ne renvoie aucune valeur, et « parallelMap » en attend une par élément : parallelMap(x => valeur)
    println([1].parallelMap((x: string) => 2)); //! les éléments de ce tableau sont de type « int », pas « string »
    println([1].parallelMap((x, y) => 2)); //! la fonction donnée à « parallelMap » reçoit un seul élément : parallelMap(x => valeur)
    println(["a"].parallelMap(deuxFois)); //! « parallelMap » attend une fonction qui reçoit un « string », pas « (int) => int »
    println([1].parallelMap(x => null)); //! impossible de deviner le type renvoyé par cette fonction
    let peutEtre: ((int) => int)? = null;
    println([1].parallelMap(peutEtre)); //! cette valeur de type « ((int) => int)? » peut être null ; testez-la avec « != null », ou utilisez « ?? » ou « ! »
}

method main() {
    let f = fopen("a", "r");
    let e = Etui { f: f };
    start(() => feof(f)); //! une tâche ne peut pas se servir de « f » : « FILE » vient du C, et reste à la tâche qui l'a créé
    start(() => feof(e.f)); //! une tâche ne peut pas se servir de « e » : « Etui » contient un objet du C, qui reste à la tâche qui l'a créé
    let w = Window("a", 100, 100);
    start(() => { w.clear(Color.Red); }); //! une tâche ne peut pas se servir de « w » : une fenêtre ne se dessine que dans le programme principal ; envoyez-lui ce qu'il faut montrer, par exemple dans un Channel
    start(() => { let mienne = fopen("b", "r"); feof(mienne); });

    let a: Task = start(() => 1); //! variable « a » : « Task » attendu, « Task<int> » reçu
    let b: Task<int> = start(() => { }); //! variable « b » : « Task<int> » attendu, « Task » reçu
    let d: Task<string> = start(() => 1); //! variable « d » : « Task<string> » attendu, « Task<int> » reçu
}
