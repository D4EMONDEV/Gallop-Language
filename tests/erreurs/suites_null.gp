// Une boucle peut ne faire aucun tour, ou recommencer après avoir changé une variable.
method essai(s: int?, t: int[]) {
    var a = s;
    if (a != null) { for (let i in 0..3) { println(a + 1); a = null; } } //! « + » ne marche pas avec null, et cette valeur de type « int? » peut l'être. Solution : teste-la d'abord avec « != null », ou donne une autre valeur avec « ?? ».
    var b = s;
    if (b != null) { while (true) { println(b + 1); for (let i in 0..3) { b = null; } } } //! « + » ne marche pas avec null, et cette valeur de type « int? » peut l'être. Solution : teste-la d'abord avec « != null », ou donne une autre valeur avec « ?? ».
    var c = s;
    if (c != null) { for (let i in 0..3) { c = null; } println(c + 1); } //! « + » ne marche pas avec null, et cette valeur de type « int? » peut l'être. Solution : teste-la d'abord avec « != null », ou donne une autre valeur avec « ?? ».
}
method tours(s: int?, t: int[]) {
    var d = s;
    for (let i in 0..3) { d = 1; }
    println(d + 1); //! « + » ne marche pas avec null, et cette valeur de type « int? » peut l'être. Solution : teste-la d'abord avec « != null », ou donne une autre valeur avec « ?? ».
    for (let i in 0..3) { if (d == null) { return; } println(d + i); }
    println(d + 1); //! « + » ne marche pas avec null, et cette valeur de type « int? » peut l'être. Solution : teste-la d'abord avec « != null », ou donne une autre valeur avec « ?? ».
    for (let i, x in t) { if (d == null) { return; } println(d + x); }
    println(d + 1); //! « + » ne marche pas avec null, et cette valeur de type « int? » peut l'être. Solution : teste-la d'abord avec « != null », ou donne une autre valeur avec « ?? ».
}
method elements(s: int?, t: int[]) {
    var e = s;
    if (e != null) { for (let i, x in t) { println(e + 1); e = null; } } //! « + » ne marche pas avec null, et cette valeur de type « int? » peut l'être. Solution : teste-la d'abord avec « != null », ou donne une autre valeur avec « ?? ».
    var f = s;
    if (f != null) { for (let x in t) { let g = () => { return f; }; println(f + 1); for (let i in 0..x) { if (i > 2) { f = s; } } } } //! « + » ne marche pas avec null, et cette valeur de type « int? » peut l'être. Solution : teste-la d'abord avec « != null », ou donne une autre valeur avec « ?? ».
    var h = s;
    if (h != null) { for (let i in 0..3) { let k = h + 1; if (k > 3) { h = s; continue; } } } //! « + » ne marche pas avec null, et cette valeur de type « int? » peut l'être. Solution : teste-la d'abord avec « != null », ou donne une autre valeur avec « ?? ».
}
method fonctions(s: int?, t: int[]) {
    var a = s;
    var b = s;
    for (let i in 0..3) { if (a != null) { println(a + 1); } let g = () => { a = null; }; } //! Cette valeur de type « int? » peut redevenir null. Pourquoi : une fonction « => » écrite plus loin la change. Solution : teste-la en la nommant, « if (let x = ...) », ou utilise « ! ».
    for (let x in t) { if (b != null) { println(b + 1); } let g = () => { b = null; }; } //! Cette valeur de type « int? » peut redevenir null. Pourquoi : une fonction « => » écrite plus loin la change. Solution : teste-la en la nommant, « if (let x = ...) », ou utilise « ! ».
}
method permis(s: int?) {
    var a = s;
    if (a != null) { for (let i in 0..3) { println(a + 1); } println(a + 1); }
    if (s != null) { for (let i in s..s + 3 by s) { println(s + i); } }
    let x: int = "a"; //! Pour la variable « x », j'attendais un « int », et tu donnes un « string ».
}
