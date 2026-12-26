extern "trois.h" { private let TROIS: int; }
extern "../compteur.c" { private method(int) suivant(); }

method(int) tripler(n: int) { return n * TROIS; }
