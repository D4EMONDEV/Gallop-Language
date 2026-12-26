// Des programmes que l'on est en train d'écrire : le compilateur y cherche des types qui n'existent pas encore.
class Pile<T> { var t: T[] = []; }
struct Paire<A, B> { a: A; b: B; }
method(T?) premier<T>(t: T[]) { return if (t.length > 0) t[0] else null; }
method(int) f(a: int) { return a; }
method(double) f(a: double) { return a; }
method main() {
    let a: Pile<int> = match (1) { }; //! un « match » sur « int » doit se terminer par « else »
    let b: int = [match (2) { }]; //! un « match » sur « int » doit se terminer par « else » | variable « b » : « int » attendu, « [] » reçu
    let c = premier([match (3) { }, "x"]); //! un « match » sur « int » doit se terminer par « else »
    let d = Paire { a: match (4) { }, b: 1 }; //! un « match » sur « int » doit se terminer par « else » | impossible de deviner A ; écrivez-le, comme dans Paire<int, int> { ... }
    let e: Pile<int> = Paire { a: [match (5) { }], b: [] }; //! un « match » sur « int » doit se terminer par « else » | variable « e » : « Pile<int> » attendu, « Paire<A, B> » reçu
    f(match (6) { }); //! un « match » sur « int » doit se terminer par « else » | appel ambigu : plusieurs surcharges de « f » acceptent ([])
}
