import generiques_fichiers.outils;

class Pile<T> {
    private var elements: T[] = [];
    method empile(x: T) { elements.push(x); note("empile"); }
    method(T?) depile() { return if (elements.length > 0) elements.pop() else null; }
    method(T[]) contenu() { return inverse(elements); }
    method(int) taille() { return elements.length; }
}

private class Cachee<T> { let x: T; }
private method(T) secret<T>(x: T) { return x; }

method(T) pareil<T>(x: T) { let c = Cachee { x: secret(x) }; return c.x; }
private class Element { let nom: string; }
method(Pile<Element>) pileDe(noms: string[]) {
    let p = Pile<Element> { };
    for (let n in noms) { p.empile(Element { nom: n }); }
    return p;
}
