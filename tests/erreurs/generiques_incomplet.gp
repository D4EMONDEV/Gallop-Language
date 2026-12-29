// Des programmes que l'on est en train d'écrire : le compilateur y cherche des types qui n'existent pas encore.
class Pile<T> { var t: T[] = []; }
struct Paire<A, B> { a: A; b: B; }
method(T?) premier<T>(t: T[]) { return if (t.length > 0) t[0] else null; }
method(int) f(a: int) { return a; }
method(double) f(a: double) { return a; }
method main() {
    let a: Pile<int> = match (1) { }; //! Un « match » sur un « int » doit se terminer par « else ».
    let b: int = [match (2) { }]; //! Un « match » sur un « int » doit se terminer par « else ». | Pour la variable « b », j'attendais un « int », et tu donnes un « [] ».
    let c = premier([match (3) { }, "x"]); //! Un « match » sur un « int » doit se terminer par « else ».
    let d = Paire { a: match (4) { }, b: 1 }; //! Un « match » sur un « int » doit se terminer par « else ». | Je n'arrive pas à deviner A. Solution : écris-le, comme dans « Paire<int, int> { ... } ».
    let e: Pile<int> = Paire { a: [match (5) { }], b: [] }; //! Un « match » sur un « int » doit se terminer par « else ». | Pour la variable « e », j'attendais un « Pile<int> », et tu donnes un « Paire<A, B> ».
    f(match (6) { }); //! Un « match » sur un « int » doit se terminer par « else ». | Plusieurs méthodes « f » acceptent ([]), et je ne sais pas laquelle choisir.
}
