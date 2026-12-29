// Une valeur dont le type reste à deviner, là où rien ne le donne.
class Pile<T> { var t: T[] = []; method ajoute(x: T) { t.push(x); } }
enum Option<T> { Rien, Un(valeur: T) }
method(T?) premier<T>(t: T[]) { return if (t.length > 0) t[0] else null; }
method montre(x: string) { }
method main() {
    println("${Option.Rien}"); //! Je n'arrive pas à deviner T. Solution : écris-le, comme dans « Option<int>.Rien ».
    match (Option.Rien) { Rien => println(1); else => {} } //! Je n'arrive pas à deviner T. Solution : écris-le, comme dans « Option<int>.Rien ».
    for (let x in premier([])) { } //! Je n'arrive pas à deviner T. Solution : écris-le, comme dans « premier<int>(...) ».
    if (premier([])) { } //! Pour la condition, j'attendais un « bool », et tu donnes un « T? ».
    while (Option.Rien) { } //! Pour la condition, j'attendais un « bool », et tu donnes un « Option<T> ».
    let a = [1][premier([])]; //! Pour l'indice, j'attendais un « int », et tu donnes un « T? ».
    let b = -premier([]); //! Je n'arrive pas à deviner T. Solution : écris-le, comme dans « premier<int>(...) ».
    let c = !premier([]); //! Je n'arrive pas à deviner T. Solution : écris-le, comme dans « premier<int>(...) ».
    let d = 1 + premier([]); //! Je n'arrive pas à deviner T. Solution : écris-le, comme dans « premier<int>(...) ».
}
