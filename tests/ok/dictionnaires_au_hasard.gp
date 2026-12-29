// Des dictionnaires que l'on remplit, vide, copie et parcourt au hasard, comparés à deux tableaux où l'on cherche une clé après l'autre.
struct Point { x: int; y: int; }
class Box { let n: int; }

class Model<K> {
    var keys: K[] = [];
    var values: int[] = [];

    method(int) place(key: K) {
        for (let i, k in keys) { if (k == key) { return i; } }
        return -1;
    }
    method set(key: K, value: int) {
        let i = place(key);
        if (i >= 0) { values[i] = value; } else { keys.push(key); values.push(value); }
    }
    method remove(key: K) {
        let i = place(key);
        if (i >= 0) { keys.removeAt(i); values.removeAt(i); }
    }
}

method(int) tried<K>(all: K[], turns: int) {
    var map: int[K] = [];
    var model = Model<K> { };
    var wrong = 0;
    for (let turn in 1..turns) {
        let key = all.pick();
        match (random(1..12)) {
            1, 2, 3, 4 => { map[key] = turn; model.set(key, turn); }
            5, 6 => {
                (map[key] ?? 100) += 1;
                let i = model.place(key);
                model.set(key, (if (i >= 0) model.values[i] else 100) + 1);
            }
            7, 8, 9 => { map.remove(key); model.remove(key); }
            10 => {
                let copy = map.copy();
                copy[key] = -1;
                copy.remove(all.pick());
                if (random(1..20) == 1) { map.clear(); model = Model<K> { }; }
            }
            11 => { if (random(1..10) == 1) { let copy = map.copy(); map.clear(); map = copy; } }
            else => {}
        }
        for (let k in [key, all.pick()]) {
            let i = model.place(k);
            let expected = if (i >= 0) model.values[i] else null;
            if (map[k] != expected || map.contains(k) != (i >= 0) || (map[k] ?? -7) != (expected ?? -7)) { wrong++; }
        }
        if (map.length != model.keys.length) { wrong++; }
        if (turn % 50 == 0 && (map.keys() != model.keys || map.values() != model.values)) { wrong++; }
        if (turn % 50 == 0) {
            var i = 0;
            for (let k, v in map) { if (k != model.keys[i] || v != model.values[i]) { wrong++; } i++; }
        }
    }
    return wrong;
}

method main() {
    seedRandom(2026);
    let none: string[int] = [];
    println("${none[0] == null} ${none.contains(1)} ${none[5] ?? "rien"} ${none.length}");
    println(tried<int>((0..9).toArray(), 3000));
    println(tried<int>((-300..300).toArray(), 20000));
    println(tried<int>((0..400).toArray().map(i => i << 32), 20000));
    println(tried<string>((0..300).toArray().map(i => "clé ${i * 7919}"), 20000));
    println(tried<string>((0..40).toArray().map(i => "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa".substring(0, i)), 5000));
    println(tried<Point>((0..200).toArray().map(i => Point { x: i % 14, y: i / 14 }), 10000));
    println(tried<Box>((0..200).toArray().map(i => Box { n: i }), 10000));
}
