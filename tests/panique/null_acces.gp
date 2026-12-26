//! null_acces.gp:7 : indice 9 hors limites (longueur 3)
class J { let t: int?[] = [1, 2, 3]; method(int) f() { return 1; } }
method main() {
    let j: J? = J { };
    let rien: J? = null;
    println((rien?.t ?? j?.t ?? []).length);
    j?.t?.push(j?.t![9] ?? 0);
}
