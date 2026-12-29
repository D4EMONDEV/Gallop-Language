method main() {
    let n = "-1".toInt()!;
    println(1 << n + 1);
    println(8 >> 64 + n);
    println(1 << n); //! decalage.gp:5:13 Un décalage attend un nombre de bits positif, et tu donnes -1.
}
