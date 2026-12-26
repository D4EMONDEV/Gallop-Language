interface Animal { method(string) cri(); }
class Chien implements Animal {
    let nom: string = "a";
    method(string) cri() { return ""; }
    method joue() {}
}
class Chat implements Animal { method(string) cri() { return ""; } }
class Pierre { }
class Rocher { }

method melanges(c: Chien?, d: Chat?) {
    let a = [[Chien { }, Chat { }]]; //! précisez-le : a: Animal[][] = ...
    let b = [[c], [d]]; //! précisez-le : b: Animal?[][] = ...
    let e = [["a": Chien { }], ["b": Chat { }]]; //! précisez-le : e: Animal[string][] = ...
    let chiens = ["a": Chien { }];
    let f: Animal[string] = chiens; //! l'un des deux pourrait y ranger ce que l'autre n'accepte pas
    let g = [c, d]; //! précisez-le : g: Animal?[] = ...
}
method main() { }
