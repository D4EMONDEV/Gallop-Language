method textes(s: string, o: int[], c: char, l: string[]) {
    let a = o.readInt(0); //! « int[] » n'a pas de méthode « readInt ». Solution : utilise « intAt(place, octets) ».
    let b = l.readInt(0); //! « string[] » n'a pas de méthode « readInt ».
    s.toBytes(); //! « toBytes » donne une valeur, et ne change rien. Solution : garde le résultat, « let x = ... ».
    let d = s.toBytes(1); //! « toBytes » attend 0 argument, et tu en donnes 1.
    let e = s.getBytes(); //! « string » n'a pas de méthode « getBytes ». Solution : utilise « toBytes() ».
    let f = c.toBytes(); //! « char » n'a pas de méthode « toBytes ». Solution : écris « "${...}".toBytes() ».
    let g = s.fromHex(); //! « string » n'a pas de méthode « fromHex ». Solution : utilise « toInt(16) ».
    let h = s.toInt(1); //! « toInt » attend une base de 2 à 36, pas 1.
    let i = s.toInt(37); //! « toInt » attend une base de 2 à 36, pas 37.
    let j = s.toInt("16"); //! Pour la base de « toInt », j'attendais un « int », et tu donnes un « string ».
    let k = s.toInt(2, 3); //! « toInt » attend au plus une base, comme dans toInt(16), et tu en donnes 2.
    let m = s.toDouble(16); //! « toDouble » attend 0 argument, et tu en donnes 1.
}
method(string) int[].toText() { return ""; } //! « int[] » a déjà une méthode « toText ». Solution : donne un autre nom à ta méthode.
method(int) T[].intAt<T>(a: int, b: int) { return 0; } //! « T[] » a déjà une méthode « intAt ». Solution : donne un autre nom à ta méthode.
method(string) string[].toText() { return "permis"; }
method readBytes() { } //! « readBytes » est déjà une méthode de Gallop. Solution : choisis un autre nom.
method main() { }
