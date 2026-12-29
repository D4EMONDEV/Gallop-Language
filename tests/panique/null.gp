//! null.gp:6:5 Cette valeur est null, et « ! » disait le contraire.
class N { var s: N?; }

method main() {
    let n = N {};
    n.s!.s = null;
}
