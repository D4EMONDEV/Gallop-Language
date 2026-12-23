enum F { P, C(r: int) }
class K { let d: int[K] = []; } //! une clé de dictionnaire est de type string, int, char, bool ou enum sans données, pas « K »

method types(a: int[double], //! pas « double »
             b: int[F], //! pas « F »
             c: int[string?], //! pas « string? »
             d: int[int[]], //! pas « int[] »
             e: Truc[string], //! type inconnu « Truc »
             f: void[string]) {} //! « void »

method main() {}
