// Une valeur dont le type reste à deviner, à côté d'une autre ou dans une autre.
class Pile<T> { var t: T[] = []; method ajoute(x: T) { t.push(x); } }
enum Option<T> { Rien, Un(valeur: T) }
method(T?) premier<T>(t: T[]) { return if (t.length > 0) t[0] else null; }
method montre(x: string) { }
method main() {
    montre(Option.Rien); //! Pour l'argument « x » de « montre », j'attendais un « string », et tu donnes un « Option<T> ».
    montre(premier([])); //! Pour l'argument « x » de « montre », j'attendais un « string », et tu donnes un « T? ».
    let e = premier([]) ?? 3; //! Je n'arrive pas à deviner T. Solution : écris-le, comme dans « premier<int>(...) ».
    let f = premier([])!; //! Je n'arrive pas à deviner T. Solution : écris-le, comme dans « premier<int>(...) ».
    let g = premier([])?.length; //! Je n'arrive pas à deviner T. Solution : écris-le, comme dans « premier<int>(...) ».
    let h = [Option.Rien, Option.Rien]; //! Je n'arrive pas à deviner T. Solution : écris-le, comme dans « Option<int>.Rien ».
    let i = ["a": Option.Rien]; //! Je n'arrive pas à deviner T. Solution : écris-le, comme dans « Option<int>.Rien ».
    let j = [Option.Rien; 3]; //! Je n'arrive pas à deviner T. Solution : écris-le, comme dans « Option<int>.Rien ».
    let k = x => Option.Rien; //! Je n'arrive pas à deviner le type des paramètres. Solution : écris « (x: type) => ... ».
    let l = [1].map(x => Option.Rien); //! Je n'arrive pas à deviner le type des éléments que donne « map ».
    let m = Option.Un(Option.Rien); //! Je n'arrive pas à deviner T. Solution : écris-le, comme dans « Option<int>.Un ».
    var n = 3; n = Option.Rien; n += premier([]); //! Pour cette affectation, j'attendais un « int », et tu donnes un « Option<T> ». | Pour cette affectation, j'attendais un « int », et tu donnes un « T? ».
    let o = string(Option.Rien); //! Je n'arrive pas à deviner T. Solution : écris-le, comme dans « Option<int>.Rien ».
    printf("a", Option.Rien); //! « printf » attend une seule valeur, et tu en donnes 2. Solution : pour en afficher plusieurs, écris « "${a} ${b}" ».
    let p = if (n > 0) Option.Rien else Option.Rien; //! Je n'arrive pas à deviner T. Solution : écris-le, comme dans « Option<int>.Rien ».
    let q = match (n) { 1 => Option.Rien; else => Pile { }; }; //! Je n'arrive pas à deviner T. Solution : écris-le, comme dans « Option<int>.Rien ».
    let r = 3 == Option.Rien; //! Je n'arrive pas à deviner T. Solution : écris-le, comme dans « Option<int>.Rien ».
    let s = Option.Rien == Pile { }; //! Je n'arrive pas à deviner T. Solution : écris-le, comme dans « Option<int>.Rien ».
}
