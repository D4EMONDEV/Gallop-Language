// Se connecte à chacun de ces noms, sur le port 7000, et dit où cela mène. Pour tests/noms.py.
method(string) essaie(nom: string) {
    try { return connect(nom, 7000).host; } catch (e: NetworkError) { return e.message; }
}

method main(args: string[]) {
    for (let nom in args) {
        let debut = clock();
        println("${nom} : ${essaie(nom)}");
        eprintln("${nom} ${clock() - debut}");
    }
}
