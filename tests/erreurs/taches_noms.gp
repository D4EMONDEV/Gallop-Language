// Les mots d'autres langages, et ce que Task et Channel ne font pas.
method main() {
    spawn(() => 1); //! Je ne connais pas la méthode « spawn ». Solution : une tâche se lance avec « start(() => ...) ».
    go(() => 1); //! Je ne connais pas la méthode « go ». Solution : une tâche se lance avec « start(() => ...) ».
    let t = start(() => 1);
    await(t); //! Je ne connais pas la méthode « await ». Solution : pour attendre une tâche, écris « let t = start(() => ...); », puis « t.wait() ».
    t.join(); //! « Task » n'a pas de méthode « join ». Solution : utilise « wait() ».
    t.stop(); //! « Task » n'a pas de méthode « stop ». Solution : utilise « cancel() ».
    t.isFinished(); //! « Task » n'a pas de méthode « isFinished ». Solution : utilise « isDone() ».
    let c = Channel<int>();
    c.push(1); //! « Channel » n'a pas de méthode « push ». Solution : utilise « send() ».
    c.recv(); //! « Channel » n'a pas de méthode « recv ». Solution : utilise « receive() ».
    c.join(); //! « Channel » n'a pas de méthode « join ».
    let m: Mutex = c; //! Je ne connais pas le type « Mutex ». Pourquoi : une tâche travaille sur sa propre copie, et n'a donc rien à verrouiller.
    let p: Promise = t; //! Je ne connais pas le type « Promise ». Solution : utilise « Task », ce que renvoie « start(() => ...) ».
    let v = Thread(() => 1); //! Je ne connais pas la méthode « Thread ». Solution : une tâche se lance avec « start(() => ...) ».

    println(start(() => 1)); //! Je ne sais pas afficher un « Task<int> ».
    let r = start(() => { }).wait(); //! Cet appel ne renvoie aucune valeur.
    for (let i, m in Channel<int>()) { } //! Les messages d'un canal n'ont pas de numéro. Solution : compte-les avec une variable.
    let sansType = Channel(); //! Je n'arrive pas à deviner T. Solution : écris-le, comme dans « Channel<int>(...) ».
    let accolades = Channel<int> { }; //! « Channel » a un constructeur. Solution : crée l'objet avec « Channel(...) ».
    Channel<int>().send("a"); //! Pour l'argument « message » de « send », j'attendais un « int », et tu donnes un « string ».
    let autre: Channel = Channel<int>(); //! « Channel » attend un type. Solution : écris par exemple « Channel<int> ».
    Task<int>(); //! Je ne connais pas cette façon de lancer une tâche. Solution : écris « start(() => ...) ».
}
