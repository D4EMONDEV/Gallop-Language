// Les nombres à virgule, tels que le processeur les range : 8 octets sans perte, 4 octets arrondis.
method(bool) garde(x: double) {
    let o: int[] = [];
    o.pushDouble(x, 8);
    o.pushLittleDouble(x, 8);
    return o.length == 16 && o.doubleAt(0, 8) == x && o.littleDoubleAt(8, 8) == x && o.slice(0, 8) == a(o.slice(8));
}

method(int[]) a(octets: int[]) {
    let retourne = octets.copy();
    retourne.reverse();
    return retourne;
}

method main() {
    let o: int[] = [];
    o.pushDouble(1.5, 8);
    o.pushLittleDouble(1.5, 8);
    o.pushDouble(-0.1, 4);
    o.pushLittleDouble(3, 4);
    println(o);
    println("${o.doubleAt(0, 8)} ${o.littleDoubleAt(8, 8)} ${o.doubleAt(16, 4)} ${o.littleDoubleAt(20, 4)}");
    println([0.0, 1.0, -1.0, 0.1, 1.0e300, -2.5e-300, 5.0e-324, sqrt(2), PI].all(x => garde(x)));

    let infini = 1.0 / 0.0;
    let bords: int[] = [];
    bords.pushDouble(infini, 4);
    bords.pushDouble(-infini, 8);
    bords.pushDouble(infini - infini, 4);
    bords.pushDouble(-0.0, 4);
    bords.pushDouble(1.0e-50, 4);
    println("${bords.doubleAt(0, 4)} ${bords.doubleAt(4, 8)} ${bords.doubleAt(12, 4)} ${1 / bords.doubleAt(16, 4)} ${bords.doubleAt(20, 4)}");
    println(bords.slice(16));

    let fixe: int[4] = [63, 128, 0, 0];
    let largeur = 4;
    println(fixe.doubleAt(0, largeur) + fixe.littleDoubleAt(0, 4));
}
