// Une erreur ne peut pas traverser le C.
//! dans une fonction appelée par le C
extern "pont.c" { method appelle(f: (Truc?) => void); class Truc; }

exception Oups { n: int; }

method main() {
    try { appelle(t => { throw Oups { n: 3 }; }); } catch (e) { println("jamais"); }
}
