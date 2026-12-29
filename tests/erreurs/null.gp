class N { var v: int = 0; var s: N?; weak var w: N?; }

method prend(n: N) {}

method f(n: N?) {
    n.v = 1; //! Cette valeur, de type « N? », est peut-être null. Solution : teste-la d'abord avec « != null », ou utilise « ?. », « ?? » ou « ! ».
    prend(n); //! Pour l'argument « n » de « prend », j'attendais un « N », mais cette valeur, de type « N? », est peut-être null. Solution : teste-la d'abord avec « != null », ou utilise « ?? » ou « ! ».
    if (n != null) {
        n.v = 1;
        prend(n);
        prend(n.s); //! Pour l'argument « n » de « prend », j'attendais un « N », mais cette valeur, de type « N? », est peut-être null. Solution : teste-la en la nommant, « if (let x = ...) », ou utilise « ?? » ou « ! ».
        if (n.s != null) {
            n.s.v = 1; //! Cette valeur, de type « N? », est peut-être null. Solution : teste-la en la nommant, « if (let x = ...) », ou utilise « ?. », « ?? » ou « ! ».
        }
    }
    prend(n); //! Pour l'argument « n » de « prend », j'attendais un « N », mais cette valeur, de type « N? », est peut-être null. Solution : teste-la d'abord avec « != null », ou utilise « ?? » ou « ! ».
    if (n != null || n.v == 1) {} //! Cette valeur, de type « N? », est peut-être null. Solution : teste-la d'abord avec « != null », ou utilise « ?. », « ?? » ou « ! ».
    if (n == null) { n.v = 2; } //! Cette valeur, de type « N? », est peut-être null. Solution : teste-la d'abord avec « != null », ou utilise « ?. », « ?? » ou « ! ».
}

method boucle(debut: N) {
    var n: N? = debut;
    n.v = 1;
    while (true) {
        n.v = 2; //! « n », de type « N? », est peut-être null. Solution : teste-le d'abord avec « != null », ou utilise « ?. », « ?? » ou « ! ».
        n = n!.s;
        n.v = 3; //! « n », de type « N? », est peut-être null. Solution : teste-le d'abord avec « != null », ou utilise « ?. », « ?? » ou « ! ».
    }
}

method imbriquees(debut: N?) {
    var n = debut;
    if (n == null) { return; }
    while (n.v < 5) { //! « n », de type « N? », est peut-être null. Solution : teste-le d'abord avec « != null », ou utilise « ?. », « ?? » ou « ! ».
        n.v = 1; //! « n », de type « N? », est peut-être null. Solution : teste-le d'abord avec « != null », ou utilise « ?. », « ?? » ou « ! ».
        for (;;) {
            if (true) { { n = null; } } else { n = debut; }
            break;
        }
    }
    n.v = 1; //! « n », de type « N? », est peut-être null. Solution : teste-le d'abord avec « != null », ou utilise « ?. », « ?? » ou « ! ».
    n = N {};
    for (let i in [1, 2]) {
        n.v = i; //! « n », de type « N? », est peut-être null. Solution : teste-le d'abord avec « != null », ou utilise « ?. », « ?? » ou « ! ».
        n = n!.s;
    }
}

method main() {
    let a: N = null; //! Pour la variable « a », j'attendais un « N », et tu donnes null. Solution : pour accepter null, déclare le type « N? ».
    let b = N {};
    if (b == null) {} //! Cette valeur de type « N » n'est jamais null.
    if (1 == null) {} //! Cette valeur de type « int » n'est jamais null.
    println("${b!.v}"); //! « ! » ne sert à rien ici : « N » n'est jamais null. Solution : retire-le.
    weak var c = b;
    if (c != null) { c.v = 1; } //! « c », de type « N? », est peut-être null. Solution : teste-le en le nommant, « if (let x = ...) », ou utilise « ?. », « ?? » ou « ! ».
    weak let d = b; //! Une référence faible doit être « var ». Pourquoi : elle devient null toute seule.
    weak var e: int = 1; //! Une référence faible désigne un objet qui peut être null. Solution : donne-lui un type de classe suivi de « ? ».
}
