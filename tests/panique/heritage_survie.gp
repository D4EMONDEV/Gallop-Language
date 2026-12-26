//! heritage_survie.gp:8 : un objet « Bout » est encore utilisé après son destructeur
class Garde {
    static var tout: Base[] = [];
}

class Base {
    let n: int = 1;
    destructor() { Garde.tout.push(this); }
}

class Bout extends Base { let t: int[] = [1]; }

method main() {
    if (true) { let b = Bout { }; println(b.n); }
    println(Garde.tout.length);
}
