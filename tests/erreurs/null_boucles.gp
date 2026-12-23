// Le pas d'un « for » s'exécute après le corps, un « break » quitte la boucle sans que le test soit devenu faux.
method utilise(x: int) {}
method boucles(p: int?) {
    var a = p;
    for (var i = 0; a != null; utilise(a)) { a = null; } //! cette valeur peut être null
    for (var i = 0; a != null; utilise(a)) { i++; }
    while (a == null) { if (true) { break; } }
    utilise(a); //! cette valeur peut être null
    while (a == null) { a = p; }
    utilise(a);
}

method main() {}
