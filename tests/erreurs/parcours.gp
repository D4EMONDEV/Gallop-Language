method g(t: int[]) {}
method g(t: string[]) {}

method main() {
    let p = [1];
    for (let x in 5) {} //! « for ... in » parcourt un tableau, un dictionnaire, un texte ou une suite, pas un « int ». Solution : pour compter, écris « 0..<n ».
    for (let x in p) {
        x = 2; //! Tu ne peux plus changer « x » : il est déclaré avec « let ». Solution : déclare-le avec « var ».
    }
    println(x); //! Je ne connais pas le nom « x ».
    p = [2]; //! Tu ne peux plus changer « p » : il est déclaré avec « let ». Solution : déclare-le avec « var ».
    g([]); //! Plusieurs méthodes « g » acceptent ([]), et je ne sais pas laquelle choisir.
    println(p < p); //! « < » ne s'applique pas à un « int[] » et un « int[] ».
    println([x => 1]); //! Je ne sais pas afficher un « [] ».
    let v: void[] = []; //! « void » ne sert que comme type de retour d'une méthode.
    let w = [[1], ["a"]]; //! Les éléments d'un tableau doivent avoir le même type, et tu mélanges « int[] » et « string[] ».
}
