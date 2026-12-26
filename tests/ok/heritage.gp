// Une classe et celle dont elle hérite, avec super(...), super.nom(...), match et les constructeurs reçus.
class Animal {
    let nom: string;
    var age: int = 1;
    constructor(nom: string) { this.nom = nom; println("Animal ${nom}"); }
    method cri() { println("..."); }
    method presente() { printf("${nom} : "); cri(); }
    destructor() { println("adieu ${nom}"); }
}
class Chien extends Animal {
    let race: string;
    constructor(nom: string, race: string) {
        super(nom);
        this.race = race;
    }
    override method cri() { super.cri(); println("ouaf (${race})"); }
    destructor() { println("adieu, chien ${race}"); }
}
class Chiot extends Chien {
    constructor(nom: string) { super(nom, "chiot"); age = 0; }
    override method cri() { println("kaï"); super.cri(); }
}
class Chat extends Animal {
    override method cri() { println("miaou"); }
}
abstract class Forme {
    abstract method(double) aire();
    method montre() { println("aire ${aire()}"); }
}
class Carre extends Forme { let cote: double; override method(double) aire() { return cote * cote; } }
method main() {
    let animaux: Animal[] = [Chien("Rex", "berger"), Chat("Félix"), Animal("Truc"), Chiot("Titi")];
    for (let a in animaux) {
        a.presente();
        println(match (a) { Chiot(c) => "un chiot de ${c.age} an"; Chien(c) => "un ${c.race}"; Chat => "un chat"; else => "autre"; });
    }
    Carre { cote: 3.0 }.montre();
    println(animaux[0] == animaux[1]);
}
