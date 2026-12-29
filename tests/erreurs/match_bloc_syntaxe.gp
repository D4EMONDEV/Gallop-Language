// Les écritures auxquelles on pense d'abord, dans le bloc d'un cas.
method(int) essais(n: int) {
    let a = match (n) {
        1 => return 1; //! Ce « match » donne une valeur, et ce cas n'en donne pas. Solution : pour t'en aller dans ce cas, écris « => { return ...; } ».
        else => 2;
    };
    let b = match (n) {
        1 => { give 3; }; //! Le bloc d'un cas se termine par « } ». Solution : retire ce « ; ».
        2 => give 3; //! Sans accolades, la valeur du cas s'écrit seule. Solution : retire « give ».
        else => { let c = 4; c } //! Cette valeur ne sert à rien toute seule. Solution : pour que le cas la donne, écris « give valeur; ».
    };
    let d = match (n) {
        1 => { give; } //! « give » attend une valeur. Solution : écris « give x; ».
        else => 4;
    };
    return a + b + d;
}

method main() { println(essais(1)); }
