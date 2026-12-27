// lastIndexOf, isLink, isExecutable et setFileDate.
struct Boite { nom: string?; }
method f(t: int[], b: Boite[], r: int.., noms: int[string]) {
    println(t.lastIndexOf()); //! « lastIndexOf » attend 1 argument, 0 reçu : lastIndexOf(valeur)
    println(t.lastIndexOf("a") ?? 0); //! argument de « lastIndexOf » : « int » attendu, « string » reçu
    println("abc".lastIndexOf(3) ?? 0); //! argument de « lastIndexOf » : « string » attendu, « int » reçu
    let i: int = "abc".lastIndexOf("b"); //! variable « i » : « int » attendu, mais cette valeur peut être null
    println(r.lastIndexOf('a') ?? 0); //! « int » attendu, « char » reçu
    setFileDate("a"); //! « setFileDate » attend 2 arguments, 1 reçu : setFileDate(chemin, date)
    setFileDate("a", "2026-12-25"); //! date de « setFileDate » : « DateTime » attendu, « string » reçu
    setFileDate("a", fileDate("b")); //! date de « setFileDate » : « DateTime » attendu, mais cette valeur peut être null
    println(isLink(3)); //! chemin de « isLink » : « string » attendu, « int » reçu ; utilisez string(...) ou "${...}"
    let g = isExecutable; //! « isExecutable » n'est pas une valeur ; écrivez x => isExecutable(x)
    let h = setFileDate; //! « setFileDate » n'est pas une valeur ; écrivez (x, y) => setFileDate(x, y)
}
method main() { }
