enum F { P, C(r: int) }
class K { let d: int[K[]] = []; } //! Un « K[] » ne peut pas servir de clé de dictionnaire. Solution : utilise un string, un int, un char, un bool, un enum sans données, une classe, ou une struct faite de ces types.

method types(a: int[double], //! Un « double » ne peut pas servir de clé de dictionnaire. Solution : utilise un string, un int, un char, un bool, un enum sans données, une classe, ou une struct faite de ces types.
             b: int[F], //! Un « F » ne peut pas servir de clé de dictionnaire. Solution : utilise un string, un int, un char, un bool, un enum sans données, une classe, ou une struct faite de ces types.
             c: int[string?], //! Un « string? » ne peut pas servir de clé de dictionnaire. Solution : utilise un string, un int, un char, un bool, un enum sans données, une classe, ou une struct faite de ces types.
             d: int[int[]], //! Un « int[] » ne peut pas servir de clé de dictionnaire. Solution : utilise un string, un int, un char, un bool, un enum sans données, une classe, ou une struct faite de ces types.
             e: Truc[string], //! Je ne connais pas le type « Truc ».
             f: void[string]) {} //! « void » ne sert que comme type de retour d'une méthode.

method main() {}
