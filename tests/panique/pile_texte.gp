class Maison {
    var habitant: Personne? = null;
    method(string) toString() { return "maison de ${habitant!}"; }
}
class Personne {
    weak var maison: Maison? = null;
    method(string) toString() { return "habitant de la ${maison!}"; } //! « toString » s'appelle elle-même trop de fois : il n'y a plus de place pour un appel de plus.
}
method main() {
    let m = Maison { };
    m.habitant = Personne { maison: m };
    println(m);
}
