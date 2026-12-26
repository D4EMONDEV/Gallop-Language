method g(t: int[]) {}
method g(t: string[]) {}

method main() {
    let p = [1];
    for (let x in 5) {} //! parcourt un tableau, un dictionnaire, une chaîne ou une suite, pas une valeur de type « int »
    for (let x in p) {
        x = 2; //! est déclarée avec « let »
    }
    println(x); //! nom inconnu « x »
    p = [2]; //! est déclarée avec « let »
    g([]); //! appel ambigu
    println(p < p); //! « < » ne s'applique pas à « int[] » et « int[] »
    println([x => 1]); //! ne peut pas être affichée
    let v: void[] = []; //! « void » n'est valide que comme type de retour
    let w = [[1], ["a"]]; //! « int[] » et « string[] »
}
