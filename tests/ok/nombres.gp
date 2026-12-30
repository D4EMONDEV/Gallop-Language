struct R { f: float; d: double; }

method main() {
    println("${7 / 2} ${-7 / 2} ${7 % 3} ${-7 % 3} ${7 / -1}");
    println("${7.0 / 2} ${7 / 2.0} ${1 + 0.5}");
    println("${2 + 3 * 4 - 10 / 5} ${(2 + 3) * 4} ${10 - 3 - 2} ${-(3 + 4)} ${- -5}");
    println("${9223372036854775807} ${-9223372036854775808} ${0xFF} ${0b1010} ${1_000_000}");
    var max = 9223372036854775807;
    max = wrap(max + 1);
    println("${max} ${wrap(max / -1)} ${max % -1}");
    let grand = 3000000000;
    println("${2000000000 * 2} ${grand * grand / grand}");

    println("${0.1} ${0.1 + 0.2} ${100.0} ${1e20} ${1.5e-7} ${123456789.125} ${-0.0} ${1e15} ${0.00001}");
    let zero = 0.0;
    println("${1.0 / zero} ${-1.0 / zero} ${zero / zero}");
    let f: float = 0.1;
    let d: double = f;
    println("${f} ${d} ${f == 0.1} ${d == 0.1} ${f * 3} ${f + 0.2}");
    let r = R { f: 1, d: 2 };
    println("${r.f} ${r.d} ${r.f / 3} ${r.d / 3}");
    let demi: float = 1 / 2; //! Cette division entre deux int oublie ce qui est après la virgule. Solution : écris « 1.0 / 2 ».
    println("${demi} ${16777216.0} ${float(16777217)}");

    println("${int(3.99)} ${int(-3.99)} ${int(1e30)} ${int(-1e30)} ${int(zero / zero)} ${float(7) / 2} ${double(1) / 3}");
    println(string(42) + string(true) + string(2.5) + string("s"));
    println("${1 < 2} ${2 <= 2} ${1.5 > 2} ${3 >= 4} ${1 == 1.0} ${1 != 2}");

    var x = 10;
    x += 5; x -= 3; x *= 4; x /= 5; x %= 5; x--;
    var y: float = 1.0;
    y += 1; y *= 2.5; y /= 2; y++;
    println("${x} ${y}");
    println("${1e5-3} ${1e2+1} ${2.5e-1-1} ${1E+2-1e-2}"); // l'exposant s'arrête à ses chiffres
    println(0.00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000001e551); // 551 chiffres

    // À côté d'un float, les littéraux décimaux sont des float, quels que soient leur nombre et leur ordre.
    let un: float = 1;
    let debut = [un, 0.1, 0.1, 0.1, 0.1];
    let fin = [0.1, 0.1, 0.1, 0.1, un];
    let melange: float[][] = [debut, fin];
    println("${melange[0][1] == melange[1][0]} ${(if (x > 0) 0.1 else un) == fin[0]}");
}
