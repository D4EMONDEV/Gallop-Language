// Une valeur dont le type reste à deviner, à côté d'une autre ou dans une autre.
class Pile<T> { var t: T[] = []; method ajoute(x: T) { t.push(x); } }
enum Option<T> { Rien, Un(valeur: T) }
method(T?) premier<T>(t: T[]) { return if (t.length > 0) t[0] else null; }
method montre(x: string) { }
method main() {
    montre(Option.Rien); //! argument « x » de « montre » : « string » attendu, « Option<T> » reçu
    montre(premier([])); //! argument « x » de « montre » : « string » attendu, « T? » reçu
    let e = premier([]) ?? 3; //! impossible de deviner T ; écrivez-le, comme dans premier<int>(...)
    let f = premier([])!; //! impossible de deviner T ; écrivez-le, comme dans premier<int>(...)
    let g = premier([])?.length; //! impossible de deviner T ; écrivez-le, comme dans premier<int>(...)
    let h = [Option.Rien, Option.Rien]; //! impossible de deviner T ; écrivez-le, comme dans Option<int>.Rien
    let i = ["a": Option.Rien]; //! impossible de deviner T ; écrivez-le, comme dans Option<int>.Rien
    let j = [Option.Rien; 3]; //! impossible de deviner T ; écrivez-le, comme dans Option<int>.Rien
    let k = x => Option.Rien; //! impossible de deviner le type des paramètres ; précisez-le : (x: type) => ...
    let l = [1].map(x => Option.Rien); //! impossible de deviner le type des éléments produits par « map »
    let m = Option.Un(Option.Rien); //! impossible de deviner T ; écrivez-le, comme dans Option<int>.Un
    var n = 3; n = Option.Rien; n += premier([]); //! affectation : « int » attendu, « Option<T> » reçu | affectation : « int » attendu, « T? » reçu
    let o = string(Option.Rien); //! impossible de deviner T ; écrivez-le, comme dans Option<int>.Rien
    printf("a", Option.Rien); //! « printf » attend une seule valeur ; pour en afficher plusieurs, utilisez l'interpolation "${...}"
    let p = if (n > 0) Option.Rien else Option.Rien; //! impossible de deviner T ; écrivez-le, comme dans Option<int>.Rien
    let q = match (n) { 1 => Option.Rien; else => Pile { }; }; //! impossible de deviner T ; écrivez-le, comme dans Option<int>.Rien
    let r = 3 == Option.Rien; //! impossible de deviner T ; écrivez-le, comme dans Option<int>.Rien
    let s = Option.Rien == Pile { }; //! impossible de deviner T ; écrivez-le, comme dans Option<int>.Rien
}
