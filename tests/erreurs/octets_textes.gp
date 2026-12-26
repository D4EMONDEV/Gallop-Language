method textes(s: string, o: int[], c: char, l: string[]) {
    let a = o.readInt(0); //! utilisez intAt(place, octets)
    let b = l.readInt(0); //! « string[] » n'a pas de méthode « readInt »
    s.toBytes(); //! « toBytes » donne une valeur, et ne change rien
    let d = s.toBytes(1); //! « toBytes » attend 0 argument, 1 reçu
    let e = s.getBytes(); //! utilisez toBytes()
    let f = c.toBytes(); //! écrivez "${...}".toBytes()
    let g = s.fromHex(); //! utilisez toInt(16)
    let h = s.toInt(1); //! « toInt » attend une base de 2 à 36, pas 1
    let i = s.toInt(37); //! « toInt » attend une base de 2 à 36, pas 37
    let j = s.toInt("16"); //! base de « toInt » : « int » attendu, « string » reçu
    let k = s.toInt(2, 3); //! « toInt » attend au plus une base, comme dans toInt(16), 2 reçus
    let m = s.toDouble(16); //! « toDouble » attend 0 argument, 1 reçu
}
method(string) int[].toText() { return ""; } //! « int[] » a déjà une méthode « toText »
method(int) T[].intAt<T>(a: int, b: int) { return 0; } //! « T[] » a déjà une méthode « intAt »
method(string) string[].toText() { return "permis"; }
method readBytes() { } //! readBytes
method main() { }
