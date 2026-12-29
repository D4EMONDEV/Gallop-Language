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
    let a = [[Chien { }, Chat { }]]; //! Je n'arrive pas à deviner le type commun à « Chien » et « Chat ». Solution : écris-le, « a: Animal[][] = ... ».
    let b = [[c], [d]]; //! Je n'arrive pas à deviner le type commun à « Chien » et « Chat ». Solution : écris-le, « b: Animal?[][] = ... ».
    let e = [["a": Chien { }], ["b": Chat { }]]; //! Je n'arrive pas à deviner le type commun à « Chien » et « Chat ». Solution : écris-le, « e: Animal[string][] = ... ».
    let chiens = ["a": Chien { }];
    let f: Animal[string] = chiens; //! Pour la variable « f », j'attendais un « Animal[string] », et tu donnes un « Chien[string] ». Pourquoi : l'un des deux pourrait y ranger ce que l'autre n'accepte pas. Solution : copie les éléments un à un.
    let g = [c, d]; //! Je n'arrive pas à deviner le type commun à « Chien » et « Chat ». Solution : écris-le, « g: Animal?[] = ... ».
}
method main() { }
