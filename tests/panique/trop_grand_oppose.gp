method main() {
    let nombres = [5, -9223372036854775808];
    for (let n in nombres) { println(-n); } //! trop_grand_oppose.gp:3:38 -(-9223372036854775808) est trop grand pour un « int ».
}
