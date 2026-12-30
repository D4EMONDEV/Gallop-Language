method main() {
    let nombres = [5, -9223372036854775808];
    let par = "-1".toInt()!;
    for (let n in nombres) {
        println(n % par);
        println(n / par); //! trop_grand_division.gp:6:17 -9223372036854775808 / -1 est trop grand pour un « int ».
    }
}
