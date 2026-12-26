// Un texte se parcourt comme un tableau de caractères : all, any, find et filter.
method(bool) estChiffre(c: char) { return c >= '0' && c <= '9'; }
class Filtre { let garde: string; method(bool) accepte(c: char) { return garde.contains("${c}"); } }
method(bool) string.estCode() { return length == 5 && all(estChiffre); }
exception Refus { c: char; }
method(bool) refuse(c: char) { if (c == 'x') { throw Refus { c: c }; } return true; }
method main() {
    let code = "75011";
    println(code.all(c => c >= '0' && c <= '9'));
    println("".all(c => false));
    println("".any(c => true));
    println("06-12".any(c => c == '-'));
    println("  été".find(c => c != ' ') ?? '?');
    println("abc".find(c => c > 'z') == null);
    println("06 12-34".filter(c => c >= '0' && c <= '9'));
    println("[${"été à Noël €uro 😀!".filter(c => c > 'z')}]");
    println("[${"abc".filter(c => false)}] ${"abc".filter(c => true).length}");
    println("${code.estCode()} ${"7501a".estCode()}");
    let f = Filtre { garde: "éa" };
    println("déjà vu à été".filter(f.accepte));
    let g = (c: char) => c != 'a';
    println("banane".filter(g));
    println("banane".filter(c => { if (c == 'n') { return false; } return true; }));
    var n = 0;
    println("banane".filter(c => { n++; return n % 2 == 0; }));
    println("${"un deux".filter(c => c != ' ').toUpper().filter(c => c != 'U')}");
    let vide: string? = null;
    println(vide?.all(estChiffre) ?? true);
    try { println("abxc".filter(refuse)); } catch (e: Refus) { println("refus de ${e.c}"); }
    try { println("${"abc" + "x"}".all(refuse)); } catch (e: Refus) { println("refus de ${e.c}"); }
    var texte = "abc";
    println(texte.filter(c => { texte = "zzz"; return c != 'b'; }));
}
