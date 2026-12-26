// Les fonctions de calcul, comparées à des sommes faites ici : sur tout le tour, autour de chaque changement de table, et pour des
// nombres immenses ou minuscules.

method(double) sinus(x: double) {           // x entre -7 et 7
    var part = x; var sum = x;
    for (let k in 1..40) { part = -part * x * x / double(2 * k) / double(2 * k + 1); sum += part; }
    return sum;
}
method(double) exponentielle(x: double) {   // x entre -1 et 1
    var part = 1.0; var sum = 1.0;
    for (let k in 1..25) { part = part * x / double(k); sum += part; }
    return sum;
}

class Ecart {
    let nom: string;
    var pire: double = 0.0;
    method note(obtenu: double, attendu: double) {
        let e = abs(obtenu - attendu) / max(abs(attendu), 1.0);
        if (!(e <= pire)) { pire = e; }
    }
    method dis() { println(if (pire < 1e-12) "${nom} : juste" else "${nom} : écart de ${pire}"); }
}

method main() {
    let s = Ecart { nom: "sin et cos" }; let t = Ecart { nom: "tan" }; let a = Ecart { nom: "angles" };
    for (let i in -256..256) {
        for (let k in -2..2) {
            let x = double(i) * PI / 128 + double(k) * 1e-3;
            s.note(sin(x), sinus(x));
            s.note(cos(x), sinus(x + PI / 2) * (if (x + PI / 2 < 7) 1 else 0) + (if (x + PI / 2 < 7) 0.0 else -sinus(x - PI / 2)));
            if (abs(cos(x)) > 1e-2) { t.note(tan(x), sin(x) / cos(x)); }
            a.note(sin(asin(sin(x))), sin(x));
            a.note(cos(acos(cos(x))), cos(x));
            if (abs(x) < 3.14) { a.note(atan2(sin(x), cos(x)), x); }
            if (abs(x) < 1.5) { a.note(atan(tan(x)), x); }
        }
    }
    s.dis(); t.dis(); a.dis();

    let e = Ecart { nom: "exp" }; let l = Ecart { nom: "log" }; let p = Ecart { nom: "pow" };
    for (let i in -300..300) {
        let x = double(i) / 300;
        e.note(exp(x), exponentielle(x));
        l.note(log(exponentielle(x)), x);
        l.note(log10(pow(10.0, double(i))), double(i));
        l.note(log(pow(2.0, double(i))), double(i) * log(2.0));
        p.note(pow(1.5 + x / 3, 3.0), (1.5 + x / 3) * (1.5 + x / 3) * (1.5 + x / 3));
        p.note(pow(2.0 + x, 0.5), sqrt(2.0 + x));
        p.note(pow(3.0 + x, -1.0), 1 / (3.0 + x));
    }
    e.dis(); l.dis(); p.dis();

    // Un très grand angle garde tous ses chiffres.
    println("${sin(1e22)} ${cos(1e300)} ${sin(123456789.0)} ${tan(-1e15)}");
    println("${sin(1e-300)} ${tan(-1e-20)} ${asin(1e-200)} ${atan(1e300)} ${exp(1e-20)} ${pow(1e-200, 0.5)}");
    println("${exp(709.0)} ${exp(-745.0)} ${exp(710.0)} ${exp(-800.0)} ${pow(2.0, -1074.0)} ${pow(2.0, 1023.0)} ${pow(10.0, 400.0)}");
    println("${log(0.0)} ${log(-1.0)} ${pow(-2.0, 3.0)} ${pow(-2.0, 0.5)} ${pow(0.0, -1.0)} ${pow(-8.0, -1.0)} ${sin(1.0 / zero())} ${acos(2.0)}");
    println("${atan2(1.0, 0.0)} ${atan2(-1.0, 0.0)} ${atan2(0.0, -1.0)} ${atan2(1e-320, 1e-320)} ${atan2(-1e308, -1e308)} ${atan2(0.0, 1.0)}");
}
method(double) zero() { return 0.0; }
