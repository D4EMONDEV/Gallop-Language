interface Animal { method(string) cri(); }
class Chien implements Animal {
    let nom: string = "a";
    method(string) cri() { return ""; }
    method joue() {}
}
class Chat implements Animal { method(string) cri() { return ""; } }
class Pierre { }
class Rocher { }

method melanges() {
    let chiens = [Chien { }];
    let g: Animal[] = chiens; //! Pour la variable « g », j'attendais un « Animal[] », et tu donnes un « Chien[] ». Pourquoi : l'un des deux pourrait y ranger ce que l'autre n'accepte pas. Solution : copie les éléments un à un.
    let h = [Chien { }, Chat { }]; //! Je n'arrive pas à deviner le type commun à « Chien » et « Chat ». Solution : écris-le, « h: Animal[] = ... ».
    let i = if (true) Chien { } else Chat { }; //! Je n'arrive pas à deviner le type commun à « Chien » et « Chat ». Solution : écris-le, « i: Animal = ... ».
    let j = [[Chien { }], [Chat { }]]; //! Je n'arrive pas à deviner le type commun à « Chien » et « Chat ». Solution : écris-le, « j: Animal[][] = ... ».
    let k = ["a": Chien { }, "b": Chat { }]; //! Je n'arrive pas à deviner le type commun à « Chien » et « Chat ». Solution : écris-le, « k: Animal[string] = ... ».
    let l = [Chien { }, null, Chat { }]; //! Je n'arrive pas à deviner le type commun à « Chien » et « Chat ». Solution : écris-le, « l: Animal?[] = ... ».
    let t = [[Chien { }, Chat { }]; 2]; //! Je n'arrive pas à deviner le type commun à « Chien » et « Chat ». Solution : écris-le, « t: Animal[][] = ... ».
    for (let x in [Chien { }, Chat { }]) { x.cri(); } //! Je n'arrive pas à deviner le type commun à « Chien » et « Chat ». Solution : range d'abord cette valeur, « let x: Animal[] = ...; ».
}

method melanges2() {
    println((if (true) Chien { } else Chat { }).cri()); //! Je n'arrive pas à deviner le type commun à « Chien » et « Chat ». Solution : range d'abord cette valeur, « let x: Animal = ...; ».
    let m = [Chien { }, Chat { }, Pierre { }]; //! Les éléments d'un tableau doivent avoir le même type, et tu mélanges « Chien » et « Pierre ». Pourquoi : ils n'ont aucune interface en commun.
    let p = [Pierre { }, Rocher { }]; //! Les éléments d'un tableau doivent avoir le même type, et tu mélanges « Pierre » et « Rocher ».
    let a: Animal = Chat { };
    let n = [a, Pierre { }]; //! Les éléments d'un tableau doivent avoir le même type, et tu mélanges « Animal » et « Pierre ». Pourquoi : « Pierre » n'implémente pas « Animal ».
    let o = [Chien { }: 1, Chat { }: 2]; //! Je n'arrive pas à deviner le type commun à « Chien » et « Chat ». Solution : écris-le, « o: int[Animal] = ... ».
    let q: int[Animal] = [Pierre { }: 1]; //! Pour une clé de dictionnaire, j'attendais un « Animal », et tu donnes un « Pierre ». Pourquoi : « Pierre » n'implémente pas « Animal ».
    let r: Animal[] = [Chien { }, Chat { }];
    r.push(Pierre { }); //! Pour l'argument de « push », j'attendais un « Animal », et tu donnes un « Pierre ». Pourquoi : « Pierre » n'implémente pas « Animal ».
    r.sort(); //! « sort » ne sait pas classer des « Animal ». Solution : donne un critère, « sortBy(x => ...) ».
    println([Chien { }, Chat { }][0].cri()); //! Je n'arrive pas à deviner le type commun à « Chien » et « Chat ». Solution : range d'abord cette valeur, « let x: Animal[] = ...; ».
    println((if (true) Chien { } else Chat { }).nom); //! Je n'arrive pas à deviner le type commun à « Chien » et « Chat ». Solution : range d'abord cette valeur, « let x: Animal = ...; ».
    match (if (true) Chien { } else Chat { }) { Chien => {} else => {} } //! Je n'arrive pas à deviner le type commun à « Chien » et « Chat ». Solution : range d'abord cette valeur, « let x: Animal = ...; ».
}
method main() { }
