// Retrouve par leur nom les éléments d'une liste qui ne fait que s'allonger, sans la parcourir à chaque fois : un gros
// programme demande des dizaines de milliers de noms, parmi des milliers.

class NameIndex<T> {
    let list: T[];
    let nameOf: (T) => string;
    let places: T[][string] = [];   // ceux de même nom gardent leur ordre
    var count: int = 0;             // ceux qui y sont déjà rangés

    // Tous ceux qui portent ce nom. Ce tableau n'est pas à modifier.
    method(T[]) called(name: string) {
        while (count < list.length) {
            let item = list[count];
            count++;
            let key = nameOf(item);
            if (let same = places[key]) { same.push(item); } else { places[key] = [item]; }
        }
        return places[name] ?? [];
    }
}

test "retrouve les éléments d'une liste par leur nom" {
    let words = ["un", "deux", "trois"];
    let index = NameIndex<string> { list: words, nameOf: w => w.substring(0, 1) };
    check(index.called("d") == ["deux"]);
    check(index.called("z") == []);
    words.push("dix");
    check(index.called("d") == ["deux", "dix"]);
    check(index.called("t") == ["trois"]);
}
