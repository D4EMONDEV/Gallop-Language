// De même pour les noms.
class A { var n: int = 0; method f() { self.n = 2; } } //! Je ne connais pas le nom « self ». Solution : l'objet de la méthode s'appelle « this ».
method types(a: List<int>, b: String, c: boolean, d: Map<string, int>) { } //! Je ne connais pas le type « List ». Solution : un tableau d'int s'écrit « int[] ». | Je ne connais pas le type « String ». Solution : écris « string ». | Je ne connais pas le type « boolean ». Solution : écris « bool ». | Je ne connais pas le type « Map ». Solution : un dictionnaire qui range des int par texte s'écrit « int[string] ».
method main() {
    let t = [1, 2]; let s = "ab"; let n = 3;
    let a: int? = None; //! Je ne connais pas le nom « None ». Solution : écris « null ».
    println(True); //! Je ne connais pas le nom « True ». Solution : écris « true ».
    print("a"); //! Je ne connais pas la méthode « print ». Solution : écris « println(valeur) », ou « printf(valeur) » pour rester sur la même ligne.
    console.log("b"); //! Je ne connais pas le nom « console ». Solution : pour afficher une valeur, écris « println(valeur) ».
    println(len(t)); //! Je ne connais pas la méthode « len ». Solution : écris « t.length ».
    println(str(12)); //! Je ne connais pas la méthode « str ». Solution : écris « string(valeur) », ou mets-la dans un texte, « "${valeur}" ».
    println(t.size()); //! « int[] » n'a pas de méthode « size ». Solution : écris « length », sans parenthèses.
    println(t.length()); //! « int[] » n'a pas de méthode « length ». Solution : écris « length », sans parenthèses.
    println(s.length()); //! « string » n'a pas de méthode « length ». Solution : écris « length », sans parenthèses.
    t.forEach(x => println(x)); //! « int[] » n'a pas de méthode « forEach ». Solution : écris « for (let x in t) { ... } ».
    println(s.charAt(0)); //! « string » n'a pas de méthode « charAt ». Solution : écris « [place] », comme « t[0] ».
    println(t.isEmpty()); //! « int[] » n'a pas de méthode « isEmpty ». Solution : écris « t.length == 0 ».
}
