//! valeur null utilisée avec « ! »
method main() {
    var f: (() => int)? = () => 1;
    let coupe = () => { f = null; };
    println(f!());
    coupe();
    println(f!());
}
