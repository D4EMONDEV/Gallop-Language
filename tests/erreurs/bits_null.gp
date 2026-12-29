// Avec « | », on ne sait pas lequel des deux n'est pas null ; avec « & », on ne sait rien quand il est faux.
method(int) f(a: int?, b: int?) {
    if ((a != null) | (b != null)) { return a; } //! Pour la valeur renvoyée, j'attendais un « int », mais cette valeur, de type « int? », est peut-être null. Solution : teste-la d'abord avec « != null », ou utilise « ?? » ou « ! ».
    if ((a == null) & (b == null)) { return 0; }
    if ((a != null) ^ (b != null)) { return b; } //! Pour la valeur renvoyée, j'attendais un « int », mais cette valeur, de type « int? », est peut-être null. Solution : teste-la d'abord avec « != null », ou utilise « ?? » ou « ! ».
    return 1;
}
method(int) g(a: int?, b: int?) {
    if ((a == null) & (b == null)) { return 0; }
    return a; //! Pour la valeur renvoyée, j'attendais un « int », mais cette valeur, de type « int? », est peut-être null. Solution : teste-la d'abord avec « != null », ou utilise « ?? » ou « ! ».
}
method main() { }
