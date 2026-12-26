// Avec « | », on ne sait pas lequel des deux n'est pas null ; avec « & », on ne sait rien quand il est faux.
method(int) f(a: int?, b: int?) {
    if ((a != null) | (b != null)) { return a; } //! peut être null
    if ((a == null) & (b == null)) { return 0; }
    if ((a != null) ^ (b != null)) { return b; } //! peut être null
    return 1;
}
method(int) g(a: int?, b: int?) {
    if ((a == null) & (b == null)) { return 0; }
    return a; //! peut être null
}
method main() { }
