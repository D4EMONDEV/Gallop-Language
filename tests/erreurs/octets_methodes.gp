// Les méthodes des octets, et toInt dans une autre base.
let NEUF = 9;
method nombres(o: int[], f: int[2], s: string[], d: double[], c: char) {
    let a = o.intAt(0); //! « intAt » attend 2 arguments, et tu en donnes 1. Solution : écris « intAt(place, octets) ».
    let b = o.intAt("a", 1); //! Pour la place de « intAt », j'attendais un « int », et tu donnes un « string ».
    let g = o.littleIntAt(0, 'x'); //! Pour le nombre d'octets de « littleIntAt », j'attendais un « int », et tu donnes un « char ».
    let h = o.intAt(0, 0); //! Un nombre occupe de 1 à 8 octets, pas 0.
    let i = o.littleIntAt(0, NEUF); //! Un nombre occupe de 1 à 8 octets, pas 9.
    o.pushInt(1); //! « pushInt » attend 2 arguments, et tu en donnes 1. Solution : écris « pushInt(nombre, octets) ».
    o.pushInt(1.5, 2); //! Pour le nombre de « pushInt », j'attendais un « int », et tu donnes un « double ». Solution : convertis-le avec « int(...) ».
    o.pushLittleInt(1, -1); //! Un nombre occupe de 1 à 8 octets, pas -1.
    let j = o.pushInt(1, 2); //! Cet appel ne renvoie aucune valeur.
    f.pushInt(1, 1); //! « pushInt » change la longueur, mais un « int[2] » a toujours 2 éléments. Solution : utilise un tableau extensible, écrit avec « [] ».
    o.intAt(0, 1); //! « intAt » donne une valeur, et ne change rien. Solution : garde le résultat, « let x = ... ».
    o.toText(); //! « toText » donne une valeur, et ne change rien. Solution : garde le résultat, « let x = ... ».
    let k: string = o.toText(); //! Pour la variable « k », j'attendais un « string », mais cette valeur, de type « string? », est peut-être null. Solution : teste-la en la nommant, « if (let x = ...) », ou utilise « ?? » ou « ! ».
    let l = s.toText(); //! « toText » s'applique à des octets, donc à un « int[] », pas à un « string[] ».
    d.pushInt(1, 1); //! « pushInt » s'applique à des octets, donc à un « int[] », pas à un « double[] ».
    let m = o.decode(); //! « int[] » n'a pas de méthode « decode ». Solution : utilise « toText() ».
}
method main() { }
