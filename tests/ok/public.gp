// « public » ne change rien : tout l'est déjà, sauf ce qui est « private » ou « protected ».
public let LIMITE = 3;
public interface Bruit { public method cri(); public method deux() { cri(); cri(); } }

public abstract class Animal {
    public let nom: string;
    protected var faim: int = 0;
    private var repas: int = 1;
    public static var total: int = 0;
    public weak var ami: Animal?;

    public constructor(nom: string) { this.nom = nom; total++; }
    public destructor() { println("adieu ${nom}"); }
    public abstract method(int) pattes();
    public method mange() { faim -= repas; repas++; }
}

public class Chien extends Animal implements Bruit {
    public constructor(nom: string) { super(nom); }
    public method cri() { println("ouaf"); }
    public override method(int) pattes() { return 4; }
    public static method(Chien) rex() { return Chien("Rex"); }
    method(int) appetit() { return faim; }
}

public struct Point { public x: int; public method(int) double2() { return 2 * x; } }
public enum Sens { Haut, Bas public method(string) mot() { return "sens ${this}"; } }
public exception Rate { public n: int; }
extern "stdlib.h" { public method(int) abs(x: int); }
public method(int) Point.triple() { return 3 * x; }
public method(T) garde<T>(x: T) { return x; }

public method main() {
    let c = Chien.rex();
    c.deux();
    c.mange();
    c.mange();
    c.ami = c;
    println("${c.nom} ${c.pattes()} ${c.appetit()} ${Animal.total} ${LIMITE} ${c.ami?.nom ?? "seul"}");
    println("${Point { x: 2 }.double2()} ${Point { x: 2 }.triple()} ${Sens.Bas.mot()} ${abs(-3)} ${garde("ici")}");
    try { throw Rate { n: 7 }; } catch (e: Rate) { println("raté ${e.n}"); }
}
