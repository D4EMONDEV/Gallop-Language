// Un destructeur peut vider le champ qu'on est en train de remplacer. La nouvelle valeur y est déjà et rien d'autre ne la
// garde : elle disparaît donc aussitôt, avant la fin de ce destructeur, quelle que soit la façon de l'écrire.
class Trace {
    let nom: string;
    let gardien: Gardien?;
    destructor() { println("  fin de ${nom}"); }
}
class Gardien { let vide: () => void; destructor() { vide(); println("  vidé"); } }

struct Paire { a: Trace; b: Trace; }
enum Sac { Rien, Plein(t: Trace) }
interface Chose { method(string) dit(); }
class Pierre implements Chose { let t: Trace; method(string) dit() { return t.nom; } }

class Table {
    var trace: Trace?;
    var paire: Paire?;
    var sac: Sac?;
    var chose: Chose?;
    var fixe: Trace[2]?;
}

method(Trace) t(nom: string) { return Trace { nom: nom }; }
method(Trace) garde(vide: () => void) { return Trace { nom: "ancien", gardien: Gardien { vide: vide } }; }
method(Paire) paire(nom: string) { return Paire { a: t(nom + " a"), b: t(nom + " b") }; }
method(Paire?) peutEtre(nom: string) { return paire(nom); }
method(Trace?) trouve(nom: string) { return t(nom); }

method main() {
    let table = Table { };
    println("objet");
    table.trace = garde(() => { table.trace = null; }); table.trace = t("objet");
    println("objet avec !");
    table.trace = garde(() => { table.trace = null; }); table.trace = trouve("objet")!;

    let remet = () => { table.paire = Paire { a: garde(() => { table.paire = null; }), b: t("voisin") }; };
    println("struct");
    remet(); table.paire = Paire { a: t("a"), b: t("b") };
    println("struct d'une méthode");
    remet(); table.paire = paire("méthode");
    println("struct qui peut être null");
    remet(); table.paire = peutEtre("null");
    println("struct avec !");
    remet(); table.paire = peutEtre("sûre")!;

    println("enum");
    table.sac = Sac.Plein(garde(() => { table.sac = null; })); table.sac = Sac.Plein(t("sac"));
    println("interface");
    table.chose = Pierre { t: garde(() => { table.chose = null; }) }; table.chose = Pierre { t: t("pierre") };
    println("taille fixe");
    table.fixe = [garde(() => { table.fixe = null; }), t("voisin")]; table.fixe = [t("un"), t("deux")];
    println("fin");
}
