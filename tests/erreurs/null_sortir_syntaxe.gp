// Ce qui suit « ?? » pour s'en aller ne se calcule pas, et ne s'écrit nulle part ailleurs.
method(int) f(a: int?) {
    let n = a ?? break + 1;                     //! « break » ne se calcule pas. Solution : ajoute des parenthèses, « (a ?? break) + b ».
    return n;
}
method main() {
    let x = if (true) 3 else return;            //! « return » ne donne pas de valeur. Solution : écris-le seul, ou après « ?? » pour t'en aller si une valeur est null.
    println(x);
}
