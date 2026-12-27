// Les suites aux bords : les plus grands nombres, les vides, les caractères qui n'en sont pas, les tâches, les priorités.
let MAX = 9223372036854775807;
let MIN = -MAX - 1;
class Pile<T> { let items: T[] = []; method push(x: T) { items.push(x); } }
method montre(r: int..) { println("${r} ${r.length} ${if (r.length > 0) r.last() else -1}"); }
method lettres(r: char..) { println("${r} ${r.length} ${r.toArray().length}"); }
method(int) somme(r: int..) { var s = 0; for (let i in r) { s += i; } return s; }
class Hasard { method pushAll(r: int..) { println(r); } method essai() { pushAll(3..4); } }
method main() {
    montre(0..MAX); montre(MIN..MAX); montre(MIN..MAX by 2); montre(MAX..MIN by -1); montre(MAX..MIN by MIN); montre(0..MIN by MIN);
    montre(MIN..MAX by MAX); montre(5..5 by 3); let n = 3; montre(n..<n); montre(n..1); montre(n..<1 by -1); montre(0..7 by MAX);
    println((MIN..MAX by 2).contains(MAX - 1)); println((MIN..MAX by 2).contains(MAX)); println((0..MAX).contains(MAX)); println((0..MAX).contains(-1));
    println((10..0 by -3).contains(4)); println((10..0 by -3).contains(5)); println((n..1).contains(3));
    lettres('a'..'z'); lettres('a'..'z' by 5); lettres('z'..'a' by -1); lettres('\u{D7FE}'..'\u{E001}'); lettres('\u{E001}'..'\u{D7FE}' by -1);
    lettres('\u{D7FF}'..<'\u{E000}'); let b = 'b'; lettres(b..'a'); lettres('\''..'\''); lettres('\n'..'\r');
    println(('\u{D7FF}'..<'\u{E000}') == ('\u{D7FF}'..'\u{D7FF}'));
    println(int(('\u{D7FE}'..'\u{E001}')[2])); println(int(('\u{E001}'..'\u{D7FE}' by -1)[2])); println(('\u{D7FE}'..'\u{E001}').last() == '\u{E001}');
    var compte = 0; for (let c in ('\u{D7FE}'..'\u{E001}')) { compte++; } println(compte);
    let rr = '\u{D7FE}'..'\u{E001}'; for (let c in rr) { compte++; } println(compte);
    println(somme(1..100)); println(somme(100..1 by -1)); println(somme(n..1));
    let fin = MAX - 2..MAX; var tours = 0; for (let i in fin) { tours++; } println(tours);
    var t = [9]; t.pushAll(1..3); let r = 4..6; t.pushAll(r); t.insertAll(0, r); println(t);
    let noms = ["a": 0..1, "b": 2..3]; println(noms); println((noms["b"] ?? 0..0).contains(3));
    var par: string[int..] = []; par[0..9] = "chiffre"; par[10..99] = "deux"; println(par[0..<10] ?? "?"); println(par);
    let zones = [0..3, 4..7]; println(zones); println(zones.find(z => z.contains(5)) ?? 0..0);
    let p = Pile<int..> { }; p.push(1..2); println(p.items);
    var peut: int..? = null; println(peut?.length ?? -1); peut = 1..4; if (peut != null) { println(peut.length); } println(peut?.contains(2) ?? false);
    seedRandom(3); let de = 1..6; var ok = true; for (let i in 1..200) { let x = random(de); if (!de.contains(x)) { ok = false; } } println(ok);
    Hasard { }.essai(); println(random('a'..'a')); println(random(0..100 by 50) % 50);
    let f = (x: int) => 0..x; println(f(4)); let g = (z: int..) => z.length; println(g(1..8));
    let w = if (n > 2) 0..1 else 0..2; println(w); var v = w; v = 5..6; println("${w} ${v}");
    println((1..4).map(i => i * i)); println((1..4).any(i => i > 3)); println((1..4).max() ?? 0); println(('a'..'c').map(c => c.toUpper()));
    println((0..100_000).sum()); println([1..2, 3..4].map(z => z.length).sum());
    let somme2 = start(() => { var s = 0; for (let i in de) { s += i; } return s; }); println(somme2.wait());
    let canal = Channel<int..>(); start(() => { canal.send(3..5); canal.close(); }); for (let m in canal) { println(m); }
    println(n == 3 && (1..3) == 1..n && 1..3 == (1..3)); let vide: int? = null; println(0..vide ?? 5); println(0..10 by vide ?? 5);
    for (let i in n - 1..n + 1) { printf("${i} "); } println(n + 1..n * 2);
    println(n is 0..5); println(match (n) { 0..2 => 0..2; else => 3..9; });
}
