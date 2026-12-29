method main() {
    var base = 36;
    println("z".toInt(base)!);
    base++;
    println("z".toInt(base)!); //! octets_base.gp:5:13 « toInt » attend une base de 2 à 36, pas 37.
}
