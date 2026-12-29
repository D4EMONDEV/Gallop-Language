// Un type du programme prend la place de celui du langage, qui reste celui que « serve » et « httpGet » attendent.
class Response { let a: int; }
exception NetworkError { code: int; }
method connect(a: int) { }
method essaie() {
    serve(80, r => Response { a: 1 }); //! Pour la valeur renvoyée, j'attendais un « Response (Gallop) », et tu donnes un « Response (reseau_noms.gp) ».
    let r: Response = httpGet("x"); //! Pour la variable « r », j'attendais un « Response (reseau_noms.gp) », et tu donnes un « Response (Gallop) ».
    connect("localhost", 80); //! « connect(int) » attend 1 argument, et tu en donnes 2.
    try { httpGet("x"); } catch (e: NetworkError) { println(e.message); } //! « NetworkError » n'a pas de champ « message ».
}
