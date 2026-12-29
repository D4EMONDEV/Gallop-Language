// Ce que l'on ne peut pas donner à start ni à parallelMap, et ce qu'ils ne renvoient pas.
extern "stdio.h" { class FILE; method(FILE) fopen(chemin: string, mode: string); method(int) feof(f: FILE); }

struct Etui { f: FILE; }

method(int) deuxFois(n: int) { return n * 2; }
method(int) choix() { return 1; }
method(int) choix(n: int) { return n; }

method lancer() {
    start(3); //! « start » attend une fonction, et tu donnes un « int ». Solution : écris « start(() => ...) » pour que ce calcul se fasse dans la tâche.
    start(deuxFois(3)); //! « start » attend une fonction, et tu donnes un « int ». Solution : écris « start(() => ...) » pour que ce calcul se fasse dans la tâche.
    start(deuxFois); //! La fonction donnée à « start » n'attend aucun argument. Solution : donne-les toi-même, « start(() => travail(x)) ».
    start(x => x); //! La fonction donnée à « start » n'attend aucun argument. Solution : donne-les toi-même, « start(() => travail(x)) ».
    start(() => 1, 2); //! « start » attend une seule fonction, et tu en donnes 2. Solution : écris « start(() => ...) ».
    start(); //! « start » attend une seule fonction, et tu n'en donnes pas. Solution : écris « start(() => ...) ».
    start(choix).wait();
    [1].parallelMap(); //! « parallelMap » attend 1 argument, et tu n'en donnes pas. Solution : écris « parallelMap(x => valeur) ».
    [1].parallelMap(3); //! « parallelMap » attend une fonction à appeler pour chaque élément. Solution : écris « parallelMap(x => valeur) ».
    [1].parallelMap(choix);
    println([1].parallelMap(x => { })); //! Cette fonction ne renvoie rien, et « parallelMap » attend une valeur par élément. Solution : écris « parallelMap(x => valeur) ».
    println([1].parallelMap((x: string) => 2)); //! Les éléments de ce tableau sont de type « int », pas « string ».
    println([1].parallelMap((x, y) => 2)); //! La fonction donnée à « parallelMap » reçoit un seul élément. Solution : écris « parallelMap(x => valeur) ».
    println(["a"].parallelMap(deuxFois)); //! « parallelMap » attend une fonction qui reçoit un « string », et tu donnes un « (int) => int ».
    println([1].parallelMap(x => null)); //! Je n'arrive pas à deviner le type que renvoie cette fonction.
    let peutEtre: ((int) => int)? = null;
    println([1].parallelMap(peutEtre)); //! « peutEtre », de type « ((int) => int)? », est peut-être null. Solution : teste-le d'abord avec « != null », ou utilise « ?? » ou « ! ».
}

method main() {
    let f = fopen("a", "r");
    let e = Etui { f: f };
    start(() => feof(f)); //! Une tâche ne peut pas se servir de « f ». Pourquoi : « FILE » vient du C, et reste à la tâche qui l'a créé.
    start(() => feof(e.f)); //! Une tâche ne peut pas se servir de « e ». Pourquoi : « Etui » contient un objet du C, qui reste à la tâche qui l'a créé.
    let w = Window("a", 100, 100);
    start(() => { w.clear(Color.Red); }); //! Une tâche ne peut pas se servir de « w ». Pourquoi : une fenêtre ne se dessine que dans le programme principal. Solution : envoie-lui ce qu'il faut montrer, par exemple dans un Channel.
    start(() => { let mienne = fopen("b", "r"); feof(mienne); });

    let a: Task = start(() => 1); //! Pour la variable « a », j'attendais un « Task », et tu donnes un « Task<int> ».
    let b: Task<int> = start(() => { }); //! Pour la variable « b », j'attendais un « Task<int> », et tu donnes un « Task ».
    let d: Task<string> = start(() => 1); //! Pour la variable « d », j'attendais un « Task<string> », et tu donnes un « Task<int> ».
}
