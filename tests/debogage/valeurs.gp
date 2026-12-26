struct Point { x: int; y: double; }
struct Case { x: int; y: int; }
struct Fiche { nom: string; age: int?; notes: int[]; ou: Point?; }
enum Sens { Haut, Bas }
enum Forme { Rien, Rond(centre: Point, rayon: double), Mot(texte: string) }
interface Dire { method(string) dire(); }
class Base { protected let nom: string; constructor(n: string) { nom = n; } }
class Chien extends Base implements Dire {
    let age: int;
    let fiche: Fiche;
    constructor(n: string) { super(n); age = 3; fiche = Fiche { nom: n, notes: [1, 2] }; }
    method(string) dire() { return "${nom}${age}"; }
}
extern "libc.so.6" { method(int32) abs(n: int32); }
method arret() { println(""); }
method main() {
    let a = 'é'; let b = true; let c: float = 1.25; let d = 2.5; let e = -7;
    let vide: int? = null; let plein: int? = 12; let pvide: Point? = null; let pplein: Point? = Point { x: 1, y: 2 };
    let s = Sens.Bas; let sn: Sens? = Sens.Haut;
    let f = Fiche { nom: "Zoé", age: 9, notes: [4, 5, 6] };
    let g = Fiche { nom: "", notes: [] };
    let fiches = [f, g];
    let textes = ["un", "deux"];
    let grille = [[1, 2], [3]];
    let fixe: string[2] = ["a", "b"];
    let ffixe: int[2][2] = [[1, 2], [3, 4]];
    let trous: int?[] = [1, null, 3];
    let tl: int[]? = null; let tl2: int[]? = [8, 9];
    let ages = ["Zoé": 12, "Léa": 9];
    let lieux: Fiche[Case] = [Case { x: 1, y: 1 }: f];
    let formes = [Forme.Rien, Forme.Rond(Point { x: 5, y: 6 }, 1.5), Forme.Mot("été")];
    let rex = Chien("Rex");
    let dire: Dire = rex; let base: Base = rex;
    let grand: int[] = [0; 100000].copy();
    let long = "abcdefghij" + "${grand.length}";
    var enorme = "x"; for (let i in 1..18) { enorme = enorme + enorme; }
    var texte = "début"; let ajoute = () => { texte = texte + "!"; };
    ajoute();
    let quand = date(2026, 12, 26);
    let moi = abs(-3);
    arret();
    println("${a}${b}${c}${d}${e}${vide ?? 0}${plein ?? 0}${pvide == null}${pplein == null}${s}${sn == null}${fiches.length}${textes}${grille}${fixe}${ffixe}");
    println("${trous.length}${tl == null}${tl2 == null}${ages.length}${lieux.length}${formes.length}${rex.dire()}${dire.dire()}${base == rex}${long}${enorme.length}${texte}${quand}${moi}");
}
