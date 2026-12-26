// Les méthodes des octets, et toInt dans une autre base.
let NEUF = 9;
method nombres(o: int[], f: int[2], s: string[], d: double[], c: char) {
    let a = o.intAt(0); //! « intAt » attend 2 arguments, 1 reçu : intAt(place, octets)
    let b = o.intAt("a", 1); //! place de « intAt » : « int » attendu, « string » reçu
    let g = o.littleIntAt(0, 'x'); //! nombre d'octets de « littleIntAt » : « int » attendu, « char » reçu
    let h = o.intAt(0, 0); //! un nombre occupe de 1 à 8 octets, pas 0
    let i = o.littleIntAt(0, NEUF); //! un nombre occupe de 1 à 8 octets, pas 9
    o.pushInt(1); //! « pushInt » attend 2 arguments, 1 reçu : pushInt(nombre, octets)
    o.pushInt(1.5, 2); //! nombre de « pushInt » : « int » attendu, « double » reçu
    o.pushLittleInt(1, -1); //! un nombre occupe de 1 à 8 octets, pas -1
    let j = o.pushInt(1, 2); //! cet appel ne renvoie aucune valeur
    f.pushInt(1, 1); //! « pushInt » change la longueur, mais un « int[2] » a toujours 2 éléments
    o.intAt(0, 1); //! « intAt » donne une valeur, et ne change rien ; servez-vous du résultat : let x = ...
    o.toText(); //! « toText » donne une valeur, et ne change rien
    let k: string = o.toText(); //! « string » attendu, mais cette valeur
    let l = s.toText(); //! « toText » s'applique à des octets, donc à un « int[] », pas à un « string[] »
    d.pushInt(1, 1); //! « pushInt » s'applique à des octets, donc à un « int[] », pas à un « double[] »
    let m = o.decode(); //! utilisez toText()
}
method main() { }
