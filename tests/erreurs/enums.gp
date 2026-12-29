enum Dir { Nord, Sud }
enum Forme { Point, Cercle(rayon: double, n: int) }
enum Vide {} //! Cet enum n'a aucun cas. Solution : donne-lui au moins un cas.
enum SansCas { method f() {} } //! Cet enum n'a aucun cas. Solution : donne-lui au moins un cas.
enum Double { A, B, A } //! « Double » a déjà un cas « A ».
enum Donnees { C(x: int, x: int) } //! « C » a déjà une donnée « x ».
enum Inconnu { C(x: Truc) } //! Je ne connais pas le type « Truc ».
struct S { d: Dir; f: Forme; }
class W { weak var f: Forme?; } //! Une référence faible désigne un objet qui peut être null. Solution : donne-lui un type de classe suivi de « ? ».

method main() {
    let d = Dir.Nord;
    let a = Nord; //! Je ne connais pas le nom « Nord ». Solution : écris « Dir.Nord ».
    let b = Cercle(1.0, 2); //! Je ne connais pas la méthode « Cercle ». Solution : écris « Forme.Cercle ».
    let c = Dir; //! « Dir » est un enum, pas une valeur. Solution : écris « Dir.Cas ».
    let e = Dir(1); //! « Dir » est un enum. Solution : écris « Dir.Cas ».
    let f = Dir {}; //! « Dir » est un enum. Solution : écris « Dir.Cas ».
    let g = Dir.Est; //! L'enum « Dir » n'a pas de cas « Est ».
    let h = Dir.Nord(1); //! « Nord » ne transporte pas de données. Solution : écris « Dir.Nord ».
    let i = Forme.Cercle; //! « Cercle » attend 2 valeurs, et tu n'en donnes pas. Solution : écris « Forme.Cercle(rayon: double, n: int) ».
    let j = Forme.Cercle(1.0); //! « Cercle » attend 2 valeurs, et tu en donnes 1. Solution : écris « Forme.Cercle(rayon: double, n: int) ».
    let k = Forme.Cercle(1.0, "a"); //! Pour la donnée « n » de « Cercle », j'attendais un « int », et tu donnes un « string ».
    let l = Forme.Cercle(1.0, null); //! Pour la donnée « n » de « Cercle », j'attendais un « int », et tu donnes null. Solution : pour accepter null, déclare le type « int? ».
    let m: Dir = 0; //! Pour la variable « m », j'attendais un « Dir », et tu donnes un « int ».
    let n: Dir = Forme.Point; //! Pour la variable « n », j'attendais un « Dir », et tu donnes un « Forme ».
    let o = int(d); //! Je ne sais pas transformer un « Dir » en « int ».
}
