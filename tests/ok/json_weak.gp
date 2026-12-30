// Un champ « weak » ne fait que désigner un autre objet : il ne va pas en JSON, et n'empêche pas d'écrire ceux qui en ont un.
abstract class Part {
    weak var owner: Part? = null;
    let parts: Part[] = [];
    method add(p: Part) { p.owner = this; parts.push(p); }
}
class Health extends Part { var hp: int = 3; }
class Solid extends Part { }
class Link { weak var to: Link? = null; }
abstract class Hidden { private var secret: int = 1; method(int) shown() { return secret; } }
class Seen extends Hidden { var n: int = 2; }
abstract class Alone { weak var other: Alone? = null; }
class Empty extends Alone { }
class Full extends Alone { let name: string = "a"; }

method main() {
    let p: Part = Health { };
    p.add(Solid { });
    println(toJson(p));
    println(toJson(Link { }));
    println(fromJson<Link>("{}").to == null);
    let h: Hidden = Seen { };
    println("${toJson(h)} ${h.shown()}");
    let all: Alone[] = [Empty { }, Full { }];
    println(toJson(all));
}
