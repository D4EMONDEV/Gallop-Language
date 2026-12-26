method main() {
    let t = [1];
    println(t.last());
    t.pop();
    println(t.last()); //! « last » sur un tableau vide
}
