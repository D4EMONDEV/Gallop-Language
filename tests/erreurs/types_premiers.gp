method(T[]) query<T, V>(sql: string, v: V) { return []; }
method(T?) two<T, V>(sql: string) { return null; }
method(string) pair<A, B, C>(a: A, b: B, c: C) { return "${a} ${b} ${c}"; }
method main() {
    query<int>("a"); //! « query(string, V) » attend 2 arguments, 1 reçu
    query<int, int, int>("a", 1); //! « query<T, V> » attend 2 types, 3 donnés
    query<Nope>("a", 1); //! type inconnu « Nope »
    two<int>("a"); //! impossible de deviner V ; écrivez-le, comme dans two<int, string>(...)
    pair<string>(1, 2, 3); //! argument « a » de « pair » : « string » attendu, « int » reçu
    let texte: string[] = query<int>("a", 1); //! « string[] » attendu, « int[] » reçu
    println("a".last(2)); //! « last » attend 0 argument, 1 reçu
}
