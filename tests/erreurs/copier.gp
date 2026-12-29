// Ce que « with » ne copie pas, et les champs qu'on ne peut pas y changer.
struct Point { x: int; y: int; private secret: int = 0; }
enum Sens { Haut, Bas(n: int) }
interface Forme { method(int) aire(); }
class Rond implements Forme { let r: int; method(int) aire() { return r; } }

method essais(p: Point, maybe: Point?, forme: Forme) {
    let a = p with { z: 3 }; //! « Point » n'a pas de champ « z ».
    let b = p with { x: 3, x: 4 }; //! Tu donnes deux fois le champ « x ».
    let c = p with { x: "un", y: 2.5 }; //! Pour le champ « x », j'attendais un « int », et tu donnes un « string ». | Pour le champ « y », j'attendais un « int », et tu donnes un « double ». Solution : convertis-le avec « int(...) ».
    let d = p with { secret: 3 }; //! « secret » est « private » : seules les méthodes de « Point » peuvent s'en servir.
    let e = maybe with { x: 1 }; //! Cette valeur, de type « Point? », est peut-être null. Solution : teste-la d'abord avec « != null », ou utilise « ?? » ou « ! ».
    let f = 3 with { x: 1 }; //! « with » copie une struct ou un objet, pas un « int ».
    let g = [1, 2] with { x: 1 }; //! « with » copie une struct ou un objet, pas un « int[] ». Solution : pour un tableau ou un dictionnaire, écris « copy() ».
    let h = Sens.Haut with { n: 1 }; //! « with » copie une struct ou un objet, pas un « Sens ».
    let i = forme with { r: 2 }; //! « with » copie une struct ou un objet, et « Forme » est une interface. Pourquoi : on ne connaît pas ses champs.
    let n = absent with { x: 1 }; //! Je ne connais pas le nom « absent ».
    let o = Point with { x: 1 }; //! « Point » est un type, pas une valeur.
    let q = p with { x: absent }; //! Je ne connais pas le nom « absent ».
    let r = null with { x: 1 }; //! « with » copie une struct ou un objet, pas un « null ».
    let s = now() with { weekday: 3 }; //! « weekday » se déduit de la date : tu ne peux pas le choisir.
}
method main() { }
let CONSTANTE = p with { x: 1 }; //! Une constante ne peut pas copier un objet ou une struct. Pourquoi : elle est calculée avant de lancer le programme.
