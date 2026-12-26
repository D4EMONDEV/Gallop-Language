// Une boucle peut ne faire aucun tour, ou recommencer après avoir changé une variable.
method essai(s: int?, t: int[]) {
    var a = s;
    if (a != null) { for (let i in 0..3) { println(a + 1); a = null; } } //! peut être null
    var b = s;
    if (b != null) { while (true) { println(b + 1); for (let i in 0..3) { b = null; } } } //! peut être null
    var c = s;
    if (c != null) { for (let i in 0..3) { c = null; } println(c + 1); } //! peut être null
}
method tours(s: int?, t: int[]) {
    var d = s;
    for (let i in 0..3) { d = 1; }
    println(d + 1); //! peut être null
    for (let i in 0..3) { if (d == null) { return; } println(d + i); }
    println(d + 1); //! peut être null
    for (let i, x in t) { if (d == null) { return; } println(d + x); }
    println(d + 1); //! peut être null
}
method elements(s: int?, t: int[]) {
    var e = s;
    if (e != null) { for (let i, x in t) { println(e + 1); e = null; } } //! peut être null
    var f = s;
    if (f != null) { for (let x in t) { let g = () => { return f; }; println(f + 1); for (let i in 0..x) { if (i > 2) { f = s; } } } } //! peut être null
    var h = s;
    if (h != null) { for (let i in 0..3) { let k = h + 1; if (k > 3) { h = s; continue; } } } //! peut être null
}
method fonctions(s: int?, t: int[]) {
    var a = s;
    var b = s;
    for (let i in 0..3) { if (a != null) { println(a + 1); } let g = () => { a = null; }; } //! peut redevenir null : une fonction « => » écrite plus loin la modifie
    for (let x in t) { if (b != null) { println(b + 1); } let g = () => { b = null; }; } //! peut redevenir null
}
method permis(s: int?) {
    var a = s;
    if (a != null) { for (let i in 0..3) { println(a + 1); } println(a + 1); }
    if (s != null) { for (let i in s..s + 3 by s) { println(s + i); } }
    let x: int = "a"; //! « int » attendu
}
