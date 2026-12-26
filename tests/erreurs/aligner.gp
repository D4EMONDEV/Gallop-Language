// alignLeft et les autres attendent une largeur, puis un char facultatif.
struct P { x: int; }
class C { }
enum Dir { Nord, Sud }
method f(s: string, n: int, m: int?, t: string?, p: P, c: C, d: DateTime, l: int[]) {
    println(s.alignLeft()); //! « alignLeft » attend une largeur, puis au besoin le caractère qui complète : alignLeft(10) ou alignLeft(10, '.')
    println(n.alignRight(1, ' ', 2)); //! « alignRight » attend une largeur, puis au besoin le caractère qui complète : alignRight(10) ou alignRight(10, '.')
    println(s.alignLeft("a")); //! largeur de « alignLeft » : « int » attendu, « string » reçu
    println(s.alignLeft(2.5)); //! largeur de « alignLeft » : « int » attendu, « double » reçu
    println(s.alignLeft(m)); //! largeur de « alignLeft » : « int » attendu, mais cette valeur peut être null
    println(s.alignCenter(9, "-")); //! « alignCenter » complète avec un seul caractère, entre apostrophes : alignCenter(10, '.')
    println(s.alignLeft(9, 0)); //! caractère qui complète, dans « alignLeft » : « char » attendu, « int » reçu
    println(m.alignRight(4)); //! cette valeur de type « int? » peut être null
    println(t.alignRight(4)); //! cette valeur de type « string? » peut être null
    println(p.alignRight(4)); //! « P » n'a pas de méthode « alignRight » ; écrivez "${...}".alignRight(...)
    println(Dir.Sud.alignLeft(4)); //! « Dir » n'a pas de méthode « alignLeft » ; écrivez "${...}".alignLeft(...)
    println(d.alignLeft(4)); //! « DateTime » n'a pas de méthode « alignLeft » ; écrivez "${...}".alignLeft(...)
    println(l.alignLeft(4)); //! « int[] » n'a pas de méthode « alignLeft » ; écrivez "${...}".alignLeft(...)
    println(c.alignLeft(4)); //! « C » n'a pas de méthode « alignLeft »
    println(n.trim()); //! « int » n'a pas de méthode « trim »
    println("${p} ${Dir.Sud}".alignLeft(4));
}
