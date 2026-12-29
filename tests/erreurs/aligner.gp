// alignLeft et les autres attendent une largeur, puis un char facultatif.
struct P { x: int; }
class C { }
enum Dir { Nord, Sud }
method f(s: string, n: int, m: int?, t: string?, p: P, c: C, d: DateTime, l: int[]) {
    println(s.alignLeft()); //! « alignLeft » attend une largeur, puis au besoin le caractère qui complète. Solution : écris « alignLeft(10) » ou « alignLeft(10, '.') ».
    println(n.alignRight(1, ' ', 2)); //! « alignRight » attend une largeur, puis au besoin le caractère qui complète. Solution : écris « alignRight(10) » ou « alignRight(10, '.') ».
    println(s.alignLeft("a")); //! Pour la largeur de « alignLeft », j'attendais un « int », et tu donnes un « string ».
    println(s.alignLeft(2.5)); //! Pour la largeur de « alignLeft », j'attendais un « int », et tu donnes un « double ». Solution : convertis-le avec « int(...) ».
    println(s.alignLeft(m)); //! Pour la largeur de « alignLeft », j'attendais un « int », mais cette valeur, de type « int? », est peut-être null. Solution : teste-la d'abord avec « != null », ou utilise « ?? » ou « ! ».
    println(s.alignCenter(9, "-")); //! « alignCenter » complète avec un seul caractère, entre apostrophes. Solution : écris « alignCenter(10, '.') ».
    println(s.alignLeft(9, 0)); //! Pour le caractère qui complète, dans « alignLeft », j'attendais un « char », et tu donnes un « int ».
    println(m.alignRight(4)); //! Cette valeur, de type « int? », est peut-être null. Solution : teste-la d'abord avec « != null », ou utilise « ?. », « ?? » ou « ! ».
    println(t.alignRight(4)); //! Cette valeur, de type « string? », est peut-être null. Solution : teste-la d'abord avec « != null », ou utilise « ?. », « ?? » ou « ! ».
    println(p.alignRight(4)); //! « P » n'a pas de méthode « alignRight ». Solution : écris « "${...}".alignRight(...) ».
    println(Dir.Sud.alignLeft(4)); //! « Dir » n'a pas de méthode « alignLeft ». Solution : écris « "${...}".alignLeft(...) ».
    println(d.alignLeft(4)); //! « DateTime » n'a pas de méthode « alignLeft ». Solution : écris « "${...}".alignLeft(...) ».
    println(l.alignLeft(4)); //! « int[] » n'a pas de méthode « alignLeft ». Solution : écris « "${...}".alignLeft(...) ».
    println(c.alignLeft(4)); //! « C » n'a pas de méthode « alignLeft ».
    println(n.trim()); //! « int » n'a pas de méthode « trim ».
    println("${p} ${Dir.Sud}".alignLeft(4));
}
