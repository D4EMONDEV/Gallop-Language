// Le pas d'un « for » s'exécute après le corps, un « break » quitte la boucle sans que le test soit devenu faux.
method utilise(x: int) {}
method boucles(p: int?) {
    var a = p;
    for (var i = 0; a != null; utilise(a)) { a = null; } //! Pour l'argument « x » de « utilise », j'attendais un « int », mais « a », de type « int? », est peut-être null. Solution : teste-le d'abord avec « != null », ou utilise « ?? » ou « ! ».
    for (var i = 0; a != null; utilise(a)) { i++; }
    while (a == null) { if (true) { break; } }
    utilise(a); //! Pour l'argument « x » de « utilise », j'attendais un « int », mais « a », de type « int? », est peut-être null. Solution : teste-le d'abord avec « != null », ou utilise « ?? » ou « ! ».
    while (a == null) { a = p; }
    utilise(a);
}

method main() {}
