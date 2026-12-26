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
    let g: Animal[] = chiens; //! « Animal[] » attendu, « Chien[] » reçu : l'un des deux pourrait y ranger ce que l'autre
    let h = [Chien { }, Chat { }]; //! le type commun à « Chien » et « Chat » ne se devine pas ; précisez-le : h: Animal[] = ...
    let i = if (true) Chien { } else Chat { }; //! précisez-le : i: Animal = ...
    let j = [[Chien { }], [Chat { }]]; //! précisez-le : j: Animal[][] = ...
    let k = ["a": Chien { }, "b": Chat { }]; //! précisez-le : k: Animal[string] = ...
    let l = [Chien { }, null, Chat { }]; //! précisez-le : l: Animal?[] = ...
    let t = [[Chien { }, Chat { }]; 2]; //! précisez-le : t: Animal[][] = ...
    for (let x in [Chien { }, Chat { }]) { x.cri(); } //! rangez d'abord cette valeur : let x: Animal[] = ...;
}

method melanges2() {
    println((if (true) Chien { } else Chat { }).cri()); //! rangez d'abord cette valeur : let x: Animal = ...;
    let m = [Chien { }, Chat { }, Pierre { }]; //! doivent avoir le même type : « Chien » et « Pierre », qui n'ont aucune interface en commun
    let p = [Pierre { }, Rocher { }]; //! doivent avoir le même type : « Pierre » et « Rocher »
    let a: Animal = Chat { };
    let n = [a, Pierre { }]; //! « Animal » et « Pierre » ; « Pierre » n'implémente pas « Animal »
    let o = [Chien { }: 1, Chat { }: 2]; //! ne se devine pas ; précisez-le : o: int[Animal] = ...
    let q: int[Animal] = [Pierre { }: 1]; //! « Animal » attendu, « Pierre » reçu ; « Pierre » n'implémente pas « Animal »
    let r: Animal[] = [Chien { }, Chat { }];
    r.push(Pierre { }); //! « Pierre » n'implémente pas « Animal »
    r.sort(); //! « sort » ne sait pas classer des « Animal »
    println([Chien { }, Chat { }][0].cri()); //! rangez d'abord cette valeur : let x: Animal[] = ...;
    println((if (true) Chien { } else Chat { }).nom); //! rangez d'abord cette valeur : let x: Animal = ...;
    match (if (true) Chien { } else Chat { }) { Chien => {} else => {} } //! rangez d'abord cette valeur : let x: Animal = ...;
}
method main() { }
