method(T[]) query<T, V>(sql: string, v: V) { return []; }
method(T?) two<T, V>(sql: string) { return null; }
method(string) pair<A, B, C>(a: A, b: B, c: C) { return "${a} ${b} ${c}"; }
method main() {
    query<int>("a"); //! « query(string, V) » attend 2 arguments, et tu en donnes 1.
    query<int, int, int>("a", 1); //! « query<T, V> » attend 2 types, et tu en donnes 3.
    query<Nope>("a", 1); //! Je ne connais pas le type « Nope ».
    two<int>("a"); //! Je n'arrive pas à deviner V. Solution : écris-le, comme dans « two<int, string>(...) ».
    pair<string>(1, 2, 3); //! Pour l'argument « a » de « pair », j'attendais un « string », et tu donnes un « int ». Solution : utilise « string(...) » ou « "${...}" ».
    let texte: string[] = query<int>("a", 1); //! Pour la variable « texte », j'attendais un « string[] », et tu donnes un « int[] ».
    println("a".last(2)); //! « last » attend 0 argument, et tu en donnes 1.
}
