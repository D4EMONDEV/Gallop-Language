method main() {
    var reste = -9223372036854775800;
    for (let i in 1..5) {
        reste = reste - i; //! trop_petit.gp:4:17 -9223372036854775806 - 4 est trop petit pour un « int ».
        println(reste);
    }
}
