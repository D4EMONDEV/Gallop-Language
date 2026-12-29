// Suite de reseau.gp : les serveurs, les pannes, et ce que le langage garde pour lui.
method serveurs() {
    serve(80, r => "bonjour"); //! Pour la valeur renvoyée, j'attendais un « Response », et tu donnes un « string ».
    serve(80, r => r.path); //! Pour la valeur renvoyée, j'attendais un « Response », et tu donnes un « string ».
    serve("a", r => Response { }); //! Aucune méthode « serve » n'accepte (string, fonction).
    NetworkError { }; //! Il manque une valeur pour : message. | Cette ligne ne fait rien.
    throw NetworkError { message: 3 }; //! Pour le champ « message », j'attendais un « string », et tu donnes un « int ». Solution : utilise « string(...) » ou « "${...}" ».
}
method cache() {
    fail("x"); //! Je ne connais pas la méthode « fail ».
    gp_net_connect("a", 3, 0.0); //! Je ne connais pas la méthode « gp_net_connect ».
    let l: Link? = null; //! Je ne connais pas le type « Link ».
    parseUrl("x"); //! Je ne connais pas la méthode « parseUrl ».
}
