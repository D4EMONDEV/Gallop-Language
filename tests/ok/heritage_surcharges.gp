// Entre deux surcharges, celle qui demande la classe la plus proche de l'objet l'emporte.
interface Vu { method(string) nom(); }
class Animal implements Vu { method(string) nom() { return "animal"; } }
class Chien extends Animal { override method(string) nom() { return "chien"; } }
class Chiot extends Chien { }
class Bebe extends Chiot { override method(string) nom() { return "bébé"; } }
class Seul { }

method voir(a: Animal) { println("Animal ${a.nom()}"); }
method voir(c: Chien) { println("Chien ${c.nom()}"); }
method voir(c: Bebe) { println("Bebe ${c.nom()}"); }
method voir(v: Vu) { println("Vu ${v.nom()}"); }

method peut(a: Animal?) { println("Animal? ${a?.nom() ?? "-"}"); }
method peut(c: Chien?) { println("Chien? ${c?.nom() ?? "-"}"); }

method deux(a: Animal, b: Chien) { println("Animal, Chien"); }
method deux(a: Chien, b: Chien) { println("Chien, Chien"); }

class Niche {
    constructor(a: Animal) { println("niche Animal"); }
    constructor(c: Chien) { println("niche Chien"); }
}

method main() {
    voir(Animal { }); voir(Chien { }); voir(Chiot { }); voir(Bebe { });
    let a: Animal = Bebe { };           // le type connu compte, pas la classe de l'objet
    voir(a);
    let v: Vu = a;
    voir(v);
    peut(Chiot { }); peut(a);
    deux(Animal { }, Bebe { }); deux(Chiot { }, Chiot { });
    let n = Niche(Bebe { }); let m = Niche(a);
}
