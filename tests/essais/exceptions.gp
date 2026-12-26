// Une erreur que rien n'attrape n'arrête que son test.
exception Panne { code: int; }
exception Muette { method(string) toString() { return "en panne"; } }
struct Fragile { n: int; method(string) toString() { if (n < 0) { throw Panne { code: n }; } return "F${n}"; } }

method casser(n: int) { if (n > 0) { throw Panne { code: n }; } }

test "tout va bien" { casser(0); }
test "non attrapée" { let t = ["a"]; casser(3); check(t.length == 0); }
test "attrapée" {
    var code = 0;
    try { casser(4); } catch (e: Panne) { code = e.code; }
    check(code == 4);
}
test "avec son propre texte" { throw Muette { }; }
test "pendant une vérification" { check(Fragile { n: 1 } == Fragile { n: -1 }); }
test "dans la condition" { check(compter() == 2); }
test "dans une fonction" {
    var n = 0;
    let f = () => { throw Muette { }; };
    try { f(); n = 1; } catch (e) { }
    check(n == 0);
}
test "la suite continue" { check(true); }

method(int) compter() { casser(1); return 2; }
