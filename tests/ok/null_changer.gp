// a?.b = valeur : si a est null, rien n'est calculé ni changé.
struct Point {
    x: int;
    method avance(d: int) { x += d; }
}
class Objet {
    var nom: string = "a";
    var titre: string? = null;
    var n: int = 0;
    var bits: int = 12;
    var lieu: Point = Point { x: 1 };
    var ami: Objet? = null;
    weak var parent: Objet? = null;
    var liste: int[] = [1, 2, 3];
    var fixe: int[2][2] = [[1, 2], [3, 4]];
    var amis: Objet[] = [];
    let ages: int[string] = ["a": 1];
    var action: () => int = () => 0;
    method(Objet) moi() { println("moi"); return this; }
    destructor() { println("fin de ${nom}"); }
}

method(T) cher<T>(x: T) {
    println("cher ${x}");
    return x;
}

method change(o: Objet?) {
    o?.nom = cher("Zoé");
    o?.nom += cher(" B");
    o?.titre ??= cher("chef");
    o?.titre ??= cher("jamais");
    o?.n += cher(5);
    o?.n++;
    o?.n -= 2;
    o?.bits &= 4;
    o?.bits <<= 1;
    o?.lieu.x = cher(7);
    o?.lieu.avance(3);
    o?.lieu = o.lieu with { x: o.lieu.x + 1 };
    o?.liste[0] = cher(8);
    o?.liste[cher(1)] *= 10;
    o?.fixe[1][0] = 9;
    o?.ages["b"] = cher(3);
    o?.ages["b"] ??= cher(4);
    o?.moi().n = 40;
    o?.ami = Objet { nom: cher("ami") };
    o?.ami?.nom += "!";
    o?.ami?.parent = o;
    o?.ami?.ami?.nom = cher("personne");
    o?.amis.push(Objet { nom: "p" });
    o?.amis[0].nom = "premier";
    o?.action = () => o.n;
    if (o == null) {
        println("null");
        return;
    }
    println("${o.nom}, ${o.titre ?? "?"}, ${o.n}, ${o.bits}, ${o.lieu}, ${o.liste}, ${o.fixe}, ${o.ages}, ${o.action()}");
    println("${o.ami?.nom ?? "?"}, ${o.ami?.parent?.nom ?? "?"}, ${o.amis[0].nom}");
    o.action = () => 0;
    o.ami = null;
}

method main() {
    change(Objet { });
    println("---");
    change(null);
    println("---");
    let o: Objet? = Objet { nom: "boucle" };
    for (var i = 0; i < 3; o?.n += 10) { i++; }
    if (o != null) { o.moi().n++; }
    println(o?.n ?? 0);
    let parNom: Objet[string] = ["un": Objet { nom: "un" }];
    parNom["un"]?.n = 5;
    parNom["deux"]?.n = cher(6);
    println(parNom["un"]?.n ?? 0);
    match (parNom.length) {
        1 => o?.nom = "fin";
        else => o?.nom = "autre";
    }
    let change = () => { o?.n = 100; };
    change();
    println(o?.n ?? 0);
}
