// Ce qu'un bloc « extern » n'accepte pas.
extern "stdio.h" {
    method(int) corps(x: int) { return x; } //! « corps » est écrite en C : elle n'a pas de corps ici. Solution : termine par « ; », ou ferme avant le bloc « extern ».
    method(int) suite(x: int) //! Il manque « ; » après une fonction du C.
    let A = 3; //! Il manque « : » après le nom de la constante, dont le type s'écrit toujours. Solution : écris « let A: int; ».
    let B: int = 4; //! La valeur de « B » vient du C. Solution : écris « let B: type; ».
    let C; //! Il manque « : » après le nom de la constante, dont le type s'écrit toujours. Solution : écris « let C: int; ».
    var D: int; //! Une variable du C se lit avec « let ». Solution : pour la changer, écris une fonction dans un fichier .c.
    weak var E: int; //! Une variable du C se lit avec « let ». Solution : pour la changer, écris une fonction dans un fichier .c.
    class F { x: int; } //! Je ne connais que l'adresse d'un objet du C, pas ce qu'il contient. Solution : écris « class F; ».
    class G //! Il manque « ; » après un type du C.
    struct H { method f(); } //! Une struct du C n'a que des champs, comme « x: float; ».
    struct I { private x: int; let y: int; } //! Une struct du C n'a que des champs, comme « x: float; ».
    struct J implements K { } //! Il manque « { » après le nom de la struct, puis ses champs.
    enum L { M } //! Un enum du C est une suite de nombres. Solution : écris « let NOM: int; » pour chacun, et « int » pour son type.
    static method n(); //! Je ne comprends pas ce que tu annonces dans ce bloc « extern ». Solution : commence par « method », « let », « class » ou « struct ».
    abstract method o(); //! Je ne comprends pas ce que tu annonces dans ce bloc « extern ». Solution : commence par « method », « let », « class » ou « struct ».
    override method p(); //! Je ne comprends pas ce que tu annonces dans ce bloc « extern ». Solution : commence par « method », « let », « class » ou « struct ».
    interface Q { } //! Je ne comprends pas ce que tu annonces dans ce bloc « extern ». Solution : commence par « method », « let », « class » ou « struct ».
    import r; //! Je ne comprends pas ce que tu annonces dans ce bloc « extern ». Solution : commence par « method », « let », « class » ou « struct ».
    s: int; //! Je ne comprends pas ce que tu annonces dans ce bloc « extern ». Solution : commence par « method », « let », « class » ou « struct ».
    method t(x); //! Il manque « : » après le nom du paramètre. Solution : écris « nom: type ».
    exception U { } //! Je ne comprends pas ce que tu annonces dans ce bloc « extern ». Solution : commence par « method », « let », « class » ou « struct ».
    ; //! Je ne comprends pas ce que tu annonces dans ce bloc « extern ». Solution : commence par « method », « let », « class » ou « struct ».
    protected method v(); //! Je ne comprends pas ce que tu annonces dans ce bloc « extern ». Solution : commence par « method », « let », « class » ou « struct ».
    constructor() { } //! Je ne comprends pas ce que tu annonces dans ce bloc « extern ». Solution : commence par « method », « let », « class » ou « struct ».
    struct W { x: int = 1; }
}
method main() { extern "stdio.h" { } } //! « extern » n'a rien à faire dans une méthode. Solution : il manque sans doute « } » un peu plus haut. | Cette accolade est de trop : elle ne ferme rien. Solution : retire-la, ou retire celle qui a fermé trop tôt un peu plus haut.
let extern = 3;
method link(extern: int) { println(extern); let link = 3; }
