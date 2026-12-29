//! cle_absente_ajout.gp:7:14 Cette valeur est null, et « ! » disait le contraire.
// L'ajout se fait sur place si la clé est là ; sinon, comme pour toute lecture.
method main() {
    let d: string[string] = ["a": "1"];
    d["a"] = d["a"]! + "2";
    println(d["a"]!);
    d["b"] = d["b"]! + "2";
}
