//! null.gp:6 : valeur null
class N { var s: N?; }

method main() {
    let n = N {};
    n.s!.s = null;
}
