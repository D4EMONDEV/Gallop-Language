//! fonction_null.gp:7:13 Cette valeur est null, et « ! » disait le contraire.
method main() {
    var f: (() => int)? = () => 1;
    let coupe = () => { f = null; };
    println(f!());
    coupe();
    println(f!());
}
