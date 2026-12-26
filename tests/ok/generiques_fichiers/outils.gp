class Carnet { static var notes: int = 0; }
method note(quoi: string) { Carnet.notes++; }
method(T[]) inverse<T>(t: T[]) {
    let r: T[] = [];
    for (let i in t.length - 1..0 by -1) { r.push(t[i]); }
    return r;
}
