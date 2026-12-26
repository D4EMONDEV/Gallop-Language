// Les mots d'autres langages, et ce que Task et Channel ne font pas.
method main() {
    spawn(() => 1); //! méthode inconnue « spawn » ; une tâche se lance avec start(() => ...)
    go(() => 1); //! méthode inconnue « go » ; une tâche se lance avec start(() => ...)
    let t = start(() => 1);
    await(t); //! méthode inconnue « await » ; pour attendre une tâche, let t = start(() => ...); puis t.wait()
    t.join(); //! « Task » n'a pas de méthode « join » ; utilisez wait()
    t.stop(); //! « Task » n'a pas de méthode « stop » ; utilisez cancel()
    t.isFinished(); //! « Task » n'a pas de méthode « isFinished » ; utilisez isDone()
    let c = Channel<int>();
    c.push(1); //! « Channel » n'a pas de méthode « push » ; utilisez send()
    c.recv(); //! « Channel » n'a pas de méthode « recv » ; utilisez receive()
    c.join(); //! « Channel » n'a pas de méthode « join »
    let m: Mutex = c; //! type inconnu « Mutex » ; une tâche travaille sur sa propre copie, et n'a donc rien à verrouiller
    let p: Promise = t; //! type inconnu « Promise » ; ce que renvoie start(() => ...) est un « Task »
    let v = Thread(() => 1); //! méthode inconnue « Thread » ; une tâche se lance avec start(() => ...)

    println(start(() => 1)); //! une valeur de type « Task<int> » ne peut pas être affichée
    let r = start(() => { }).wait(); //! cet appel ne renvoie aucune valeur
    for (let i, m in Channel<int>()) { } //! les messages d'un canal n'ont pas d'indice ; comptez-les avec une variable
    let sansType = Channel(); //! impossible de deviner T ; écrivez-le, comme dans Channel<int>(...)
    let accolades = Channel<int> { }; //! « Channel » a un constructeur ; créez l'objet avec Channel(...)
    Channel<int>().send("a"); //! argument « message » de « send » : « int » attendu, « string » reçu
    let autre: Channel = Channel<int>(); //! « Channel » attend un type, comme dans Channel<int>
    Task<int>(); //! une tâche se lance avec start(() => ...)
}
