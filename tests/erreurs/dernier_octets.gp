// last(), les nombres à virgule en octets et makeExecutable.
method f(t: int[], s: string[], fixe: int[4], n: int) {
    t.last(); //! « last » donne une valeur, et ne change rien. Solution : garde le résultat, « let x = ... ».
    println(t.last(2)); //! « last » attend 0 argument, et tu en donnes 1.
    println(t.last(x => x > 1)); //! « last » attend 0 argument, et tu en donnes 1.
    println(t.last); //! « last » est une méthode. Solution : pour l'appeler, écris « last() ».
    println(t.peek()); //! « int[] » n'a pas de méthode « peek ». Solution : utilise « last() ».
    println(t.first()); //! « int[] » n'a pas de méthode « first ». Solution : écris « [0] ».
    t.last() = 3; //! Tu changes ici une copie, qui disparaît aussitôt. Solution : range d'abord le résultat dans une « var ».
    let a: string = t.last(); //! Pour la variable « a », j'attendais un « string », et tu donnes un « int ». Solution : utilise « string(...) » ou « "${...}" ».
    println("abc".last(2)); //! « last » attend 0 argument, et tu en donnes 1.
    println(t.doubleAt(0)); //! « doubleAt » attend 2 arguments, et tu en donnes 1. Solution : écris « doubleAt(place, octets) ».
    println(t.doubleAt(0, 5)); //! Un « double » occupe 4 ou 8 octets, pas 5.
    println(t.doubleAt("a", 4)); //! Pour la place de « doubleAt », j'attendais un « int », et tu donnes un « string ».
    println(s.doubleAt(0, 4)); //! « doubleAt » s'applique à des octets, donc à un « int[] », pas à un « string[] ».
    println(t.readDouble()); //! « int[] » n'a pas de méthode « readDouble ». Solution : utilise « doubleAt(place, octets) ».
    t.pushDouble("a", 4); //! Pour le nombre de « pushDouble », j'attendais un « double », et tu donnes un « string ».
    t.pushLittleDouble(n, 4);
    t.pushDouble(1.5, 2); //! Un « double » occupe 4 ou 8 octets, pas 2.
    fixe.pushDouble(1.5, 4); //! « pushDouble » change la longueur, mais un « int[4] » a toujours 4 éléments. Solution : utilise un tableau extensible, écrit avec « [] ».
    t.littleDoubleAt(0, 4); //! « littleDoubleAt » donne une valeur, et ne change rien. Solution : garde le résultat, « let x = ... ».
    println(fixe.littleDoubleAt(0, 4) + 1);
    makeExecutable(); //! « makeExecutable » attend 1 argument, et tu n'en donnes pas. Solution : écris « makeExecutable(chemin) ».
    makeExecutable(3); //! Pour le chemin de « makeExecutable », j'attendais un « string », et tu donnes un « int ». Solution : utilise « string(...) » ou « "${...}" ».
    let b: string = makeExecutable("a"); //! Pour la variable « b », j'attendais un « string », et tu donnes un « bool ». Solution : utilise « string(...) » ou « "${...}" ».
}
method main() { }
