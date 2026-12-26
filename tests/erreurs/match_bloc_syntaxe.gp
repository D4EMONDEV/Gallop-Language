// Les écritures auxquelles on pense d'abord, dans le bloc d'un cas.
method(int) essais(n: int) {
    let a = match (n) {
        1 => return 1; //! ce « match » produit une valeur ; pour s'en aller dans ce cas : => { return ...; }
        else => 2;
    };
    let b = match (n) {
        1 => { give 3; }; //! le bloc d'un cas se termine par « } », sans « ; »
        2 => give 3; //! sans accolades, la valeur du cas s'écrit seule, sans « give »
        else => { let c = 4; c } //! pour donner cette valeur au cas, écrivez « give valeur; »
    };
    let d = match (n) {
        1 => { give; } //! « give » donne une valeur : give x;
        else => 4;
    };
    return a + b + d;
}

method main() { println(essais(1)); }
