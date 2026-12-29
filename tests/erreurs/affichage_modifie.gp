// L'affichage donne à « toString » une copie de la struct : elle ne peut pas la modifier.
struct A { n: int; method(string) toString() { n++; return "a"; } } //! « toString » ne peut pas modifier la struct. Pourquoi : println ne lui en donne qu'une copie.
struct B { n: int; method pousse() { n = 1; } method(string) toString() { pousse(); return "b"; } } //! « toString » ne peut pas modifier la struct. Pourquoi : println ne lui en donne qu'une copie.
struct C { n: int; method(string) toString() { var c = this; c.n++; return "c${c.n}"; } }
class D { var n: int = 0; method(string) toString() { n++; return "d${n}"; } }

method main() { println("${C { n: 1 }} ${D { }}"); }
