// Les mauvais usages du réseau, et ce que le langage garde pour lui.
class Autre implements Server { } //! « Server » n'est pas une interface ; pour hériter d'une classe, écrivez « extends »
method pages() {
    httpGet(); //! « httpGet(string) » attend 1 argument, 0 reçu
    httpGet(3); //! argument « url » de « httpGet » : « string » attendu, « int » reçu ; utilisez string(...) ou "${...}"
    let r = httpGet("x", 3); //! « httpGet(string) » attend 1 argument, 2 reçus
    println(r.corps); //! « Response » n'a pas de champ « corps »
    httpGet("x").status + 1; //! cette expression n'a aucun effet
    download("x"); //! « download(string, string) » attend 2 arguments, 1 reçu
    httpRequest("GET", "x", "", ["a": 1]); //! valeur de dictionnaire : « string » attendu, « int » reçu ; utilisez string(...) ou "${...}"
    let q = Request { verb: 3 }; //! champ « verb » : « string » attendu, « int » reçu ; utilisez string(...) ou "${...}"
    let u = UdpMessage { text: "a", host: "b" }; //! valeur manquante pour : port
    let s: UdpSocket = null; //! variable « s » : « UdpSocket » ne peut pas être null ; déclarez le type « UdpSocket? »
}
method connexions(c: Connection) {
    let d: Connection = Connection("a", 1, null); //! « Connection(Link) » attend 1 argument, 3 reçus
    c.link; //! « link » est « private » : seules les méthodes de « Connection » peuvent s'en servir
    c.readLines(); //! « Connection » n'a pas de méthode « readLines »
    c.port = 4; //! le champ « port » est déclaré avec « let » et n'est pas modifiable
    listen("a"); //! aucune surcharge de « listen » n'accepte (string)
    for (let x in listen(3)) { } //! « for ... in » parcourt un tableau, un dictionnaire, une chaîne ou une suite, pas une valeur de type « Server »
    connect("a", 3).nom; //! « Connection » n'a pas de champ « nom »
}
