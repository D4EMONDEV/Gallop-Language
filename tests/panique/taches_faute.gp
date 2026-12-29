//! taches_faute.gp:5:25 La place 5 n'existe pas : le tableau n'a qu'un élément, à la place 0.
// Une faute dans une tâche arrête tout le programme.
method main() {
    let t = [1];
    let u = start(() => t[5]);
    sleep(60);
    println(u.wait());
}
