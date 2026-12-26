// Une valeur dont le type reste à deviner, là où rien ne le donne.
class Pile<T> { var t: T[] = []; method ajoute(x: T) { t.push(x); } }
enum Option<T> { Rien, Un(valeur: T) }
method(T?) premier<T>(t: T[]) { return if (t.length > 0) t[0] else null; }
method montre(x: string) { }
method main() {
    println("${Option.Rien}"); //! impossible de deviner T ; écrivez-le, comme dans Option<int>.Rien
    match (Option.Rien) { Rien => println(1); else => {} } //! impossible de deviner T ; écrivez-le, comme dans Option<int>.Rien
    for (let x in premier([])) { } //! impossible de deviner T ; écrivez-le, comme dans premier<int>(...)
    if (premier([])) { } //! condition : « bool » attendu, « T? » reçu
    while (Option.Rien) { } //! condition : « bool » attendu, « Option<T> » reçu
    let a = [1][premier([])]; //! indice : « int » attendu, « T? » reçu
    let b = -premier([]); //! impossible de deviner T ; écrivez-le, comme dans premier<int>(...)
    let c = !premier([]); //! impossible de deviner T ; écrivez-le, comme dans premier<int>(...)
    let d = 1 + premier([]); //! impossible de deviner T ; écrivez-le, comme dans premier<int>(...)
}
