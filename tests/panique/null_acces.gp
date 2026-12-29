//! null_acces.gp:7:16 La place 9 n'existe pas : le tableau a 3 éléments, de 0 à 2.
class J { let t: int?[] = [1, 2, 3]; method(int) f() { return 1; } }
method main() {
    let j: J? = J { };
    let rien: J? = null;
    println((rien?.t ?? j?.t ?? []).length);
    j?.t?.push(j?.t![9] ?? 0);
}
