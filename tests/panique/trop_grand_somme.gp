method main() {
    let t = [4000000000000000000, 5000000000000000000, 300000000000000000];
    println(t.slice(0, 2).sum());
    println(t.sum()); //! trop_grand_somme.gp:4:13 9000000000000000000 + 300000000000000000 est trop grand pour un « int ».
}
