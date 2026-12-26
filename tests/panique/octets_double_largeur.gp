method main() {
    let o = [0; 9];
    for (let n in [4, 8, 6]) { println(o.littleDoubleAt(0, n)); } //! un « double » occupe 4 ou 8 octets, pas 6
}
