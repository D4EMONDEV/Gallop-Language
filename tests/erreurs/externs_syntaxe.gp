// Ce qu'un bloc « extern » n'accepte pas.
extern "stdio.h" {
    method(int) corps(x: int) { return x; } //! « corps » est écrite en C : elle n'a pas de corps ici ; terminez par « ; », ou fermez avant le bloc « extern »
    method(int) suite(x: int) //! « ; » attendu après une fonction du C
    let A = 3; //! « : » attendu après le nom de la constante, dont le type s'écrit toujours : let A: int;
    let B: int = 4; //! la valeur de « B » vient du C : let B: type;
    let C; //! « : » attendu après le nom de la constante, dont le type s'écrit toujours : let C: int;
    var D: int; //! une variable du C se lit avec « let » ; pour la changer, écrivez une fonction dans un fichier .c
    weak var E: int; //! une variable du C se lit avec « let » ; pour la changer, écrivez une fonction dans un fichier .c
    class F { x: int; } //! Gallop ne connaît que l'adresse d'un objet du C, pas ce qu'il contient : class F;
    class G //! « ; » attendu après un type du C
    struct H { method f(); } //! une struct du C n'a que des champs, comme x: float;
    struct I { private x: int; let y: int; } //! une struct du C n'a que des champs, comme x: float;
    struct J implements K { } //! « { » attendu après le nom de la struct, puis ses champs
    enum L { M } //! un enum du C est une suite de nombres : écrivez « let NOM: int; » pour chacun, et « int » pour son type
    static method n(); //! « method », « let », « class » ou « struct » attendu dans un bloc « extern »
    abstract method o(); //! « method », « let », « class » ou « struct » attendu dans un bloc « extern »
    override method p(); //! « method », « let », « class » ou « struct » attendu dans un bloc « extern »
    interface Q { } //! « method », « let », « class » ou « struct » attendu dans un bloc « extern »
    import r; //! « method », « let », « class » ou « struct » attendu dans un bloc « extern »
    s: int; //! « method », « let », « class » ou « struct » attendu dans un bloc « extern »
    method t(x); //! « : » attendu après le nom du paramètre : nom: type
    exception U { }
    ;
    protected method v();
    constructor() { }
    struct W { x: int = 1; }
}
method main() { extern "stdio.h" { } }
let extern = 3;
method link(extern: int) { println(extern); let link = 3; }
