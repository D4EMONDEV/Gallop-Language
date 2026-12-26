// Ce que « with » ne copie pas, et les champs qu'on ne peut pas y changer.
struct Point { x: int; y: int; private secret: int = 0; }
enum Sens { Haut, Bas(n: int) }
interface Forme { method(int) aire(); }
class Rond implements Forme { let r: int; method(int) aire() { return r; } }

method essais(p: Point, maybe: Point?, forme: Forme) {
    let a = p with { z: 3 }; //! « Point » n'a pas de champ « z »
    let b = p with { x: 3, x: 4 }; //! champ « x » donné deux fois
    let c = p with { x: "un", y: 2.5 }; //! champ « x » : « int » attendu, « string » reçu | champ « y » : « int » attendu, « double » reçu ; conversion explicite : int(...)
    let d = p with { secret: 3 }; //! « secret » est « private » : seules les méthodes de « Point » peuvent s'en servir
    let e = maybe with { x: 1 }; //! cette valeur de type « Point? » peut être null ; testez-la avec « != null », ou utilisez « ?? » ou « ! »
    let f = 3 with { x: 1 }; //! « with » copie une struct ou un objet, pas « int »
    let g = [1, 2] with { x: 1 }; //! « with » copie une struct ou un objet, pas « int[] » ; pour un tableau ou un dictionnaire : copy()
    let h = Sens.Haut with { n: 1 }; //! « with » copie une struct ou un objet, pas « Sens »
    let i = forme with { r: 2 }; //! « Forme » est une interface, dont on ne connaît pas les champs ; « with » copie une struct ou un objet
    let n = absent with { x: 1 }; //! nom inconnu « absent »
    let o = Point with { x: 1 }; //! « Point » est un type, pas une valeur
    let q = p with { x: absent }; //! nom inconnu « absent »
    let r = null with { x: 1 }; //! « with » copie une struct ou un objet, pas « null »
    let s = now() with { weekday: 3 }; //! « weekday » se déduit de la date
}
method main() { }
let CONSTANTE = p with { x: 1 }; //! une constante est calculée avant de lancer le programme : elle ne peut pas copier un objet ou une struct
