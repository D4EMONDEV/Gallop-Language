//! tranche_a_l_envers.gp:5:13 « slice(5, 2) » finit avant de commencer.
method main() {
    let t = [1, 2, 3, 4, 5, 6, 7, 8];
    println(t.slice(4, 7).length);
    println(t.slice(5, 2).length);
}
