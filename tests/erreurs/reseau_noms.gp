// Un type du programme prend la place de celui du langage, qui reste celui que « serve » et « httpGet » attendent.
class Response { let a: int; }
exception NetworkError { code: int; }
method connect(a: int) { }
method essaie() {
    serve(80, r => Response { a: 1 }); //! valeur renvoyée : « Response (Gallop) » attendu, « Response (reseau_noms.gp) » reçu
    let r: Response = httpGet("x"); //! variable « r » : « Response (reseau_noms.gp) » attendu, « Response (Gallop) » reçu
    connect("localhost", 80); //! « connect(int) » attend 1 argument, 2 reçus
    try { httpGet("x"); } catch (e: NetworkError) { println(e.message); } //! « NetworkError » n'a pas de champ « message »
}
