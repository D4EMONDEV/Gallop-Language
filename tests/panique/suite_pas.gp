//! suite_pas.gp:4 : le pas d'une suite ne peut pas être 0
method main() {
    let pas = "0".toInt() ?? 1;
    for (let i in 5..1 by pas) { println(i); }
}
