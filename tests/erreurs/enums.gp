enum Dir { Nord, Sud }
enum Forme { Point, Cercle(rayon: double, n: int) }
enum Vide {} //! doit avoir au moins un cas
enum SansCas { method f() {} } //! doit avoir au moins un cas
enum Double { A, B, A } //! « Double » a déjà un cas « A »
enum Donnees { C(x: int, x: int) } //! « C » a déjà une donnée « x »
enum Inconnu { C(x: Truc) } //! type inconnu « Truc »
struct S { d: Dir; f: Forme; }
class W { weak var f: Forme?; } //! doit avoir un type de classe

method main() {
    let d = Dir.Nord;
    let a = Nord; //! nom inconnu « Nord » ; écrivez Dir.Nord
    let b = Cercle(1.0, 2); //! écrivez Forme.Cercle
    let c = Dir; //! « Dir » est un enum ; écrivez Dir.Cas
    let e = Dir(1); //! « Dir » est un enum ; écrivez Dir.Cas
    let f = Dir {}; //! « Dir » est un enum ; écrivez Dir.Cas
    let g = Dir.Est; //! l'enum « Dir » n'a pas de cas « Est »
    let h = Dir.Nord(1); //! ne transporte pas de données ; écrivez Dir.Nord
    let i = Forme.Cercle; //! « Cercle » attend 2 valeurs, 0 reçue : Forme.Cercle(rayon: double, n: int)
    let j = Forme.Cercle(1.0); //! attend 2 valeurs, 1 reçue
    let k = Forme.Cercle(1.0, "a"); //! donnée « n » de « Cercle » : « int » attendu, « string » reçu
    let l = Forme.Cercle(1.0, null); //! ne peut pas être null
    let m: Dir = 0; //! « Dir » attendu, « int » reçu
    let n: Dir = Forme.Point; //! « Dir » attendu, « Forme » reçu
    let o = int(d); //! conversion impossible de « Dir » vers « int »
}
