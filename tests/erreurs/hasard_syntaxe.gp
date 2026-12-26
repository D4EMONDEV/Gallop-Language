method f(t: int[], d: Sac) {
    println(d.pioche(1..6)); //! une suite s'écrit directement
    println(t.random(1..6)); //! une suite s'écrit directement
    seedRandom(1..6); //! une suite s'écrit directement
    println(random((1..6))); //! une suite s'écrit directement
    println(random(1..6..9)); //! une suite s'écrit directement
}
