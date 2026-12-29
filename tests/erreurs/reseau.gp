// Les mauvais usages du réseau, et ce que le langage garde pour lui.
class Autre implements Server { } //! « Server » n'est pas une interface, mais une classe. Solution : pour en hériter, écris « extends ».
method pages() {
    httpGet(); //! « httpGet(string) » attend 1 argument, et tu n'en donnes pas.
    httpGet(3); //! Pour l'argument « url » de « httpGet », j'attendais un « string », et tu donnes un « int ». Solution : utilise « string(...) » ou « "${...}" ».
    let r = httpGet("x", 3); //! « httpGet(string) » attend 1 argument, et tu en donnes 2.
    println(r.corps); //! « Response » n'a pas de champ « corps ».
    httpGet("x").status + 1; //! Cette ligne ne fait rien.
    download("x"); //! « download(string, string) » attend 2 arguments, et tu en donnes 1.
    httpRequest("GET", "x", "", ["a": 1]); //! Aucune méthode « httpRequest » n'accepte (string, string, string, int[string]).
    let q = Request { verb: 3 }; //! Pour le champ « verb », j'attendais un « string », et tu donnes un « int ». Solution : utilise « string(...) » ou « "${...}" ».
    let u = UdpMessage { text: "a", host: "b" }; //! Il manque une valeur pour : port.
    let s: UdpSocket = null; //! Pour la variable « s », j'attendais un « UdpSocket », et tu donnes null. Solution : pour accepter null, déclare le type « UdpSocket? ».
}
method connexions(c: Connection) {
    let d: Connection = Connection("a", 1, null); //! « Connection(Link) » attend 1 argument, et tu en donnes 3.
    c.link; //! « link » est « private » : seules les méthodes de « Connection » peuvent s'en servir.
    c.readLines(); //! « Connection » n'a pas de méthode « readLines ».
    c.port = 4; //! Tu ne peux plus changer « port » : il est déclaré avec « let ». Solution : déclare-le avec « var ».
    listen("a"); //! Aucune méthode « listen » n'accepte (string).
    for (let x in listen(3)) { } //! « for ... in » parcourt un tableau, un dictionnaire, un texte ou une suite, pas un « Server ».
    connect("a", 3).nom; //! « Connection » n'a pas de champ « nom ».
}
