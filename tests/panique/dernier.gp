method main() {
    let t = [1];
    println(t.last());
    t.pop();
    println(t.last()); //! dernier.gp:5:13 « last » n'a rien à prendre dans un tableau vide.
}
