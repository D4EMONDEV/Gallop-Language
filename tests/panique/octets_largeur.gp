method main() {
    let o = [0; 20];
    for (let n in 1..9) { println(o.intAt(0, n)); } //! un nombre occupe de 1 à 8 octets, pas 9
}
