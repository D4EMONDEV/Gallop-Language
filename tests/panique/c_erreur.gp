// Une erreur ne peut pas traverser le C.
//! c_erreur.gp:8:26 Personne n'attrape cette erreur, lancée dans une fonction appelée par le C : Oups { n: 3 }
extern "pont.c" { method appelle(f: (Truc?) => void); class Truc; }

exception Oups { n: int; }

method main() {
    try { appelle(t => { throw Oups { n: 3 }; }); } catch (e) { println("jamais"); }
}
