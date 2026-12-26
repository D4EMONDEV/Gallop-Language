method main() {
    let n = "-1".toInt()!;
    println(1 << n + 1);
    println(8 >> 64 + n);
    println(1 << n); //! décalage d'un nombre négatif de bits (-1)
}
