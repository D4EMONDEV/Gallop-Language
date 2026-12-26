// Suite de reseau.gp : les serveurs, les pannes, et ce que le langage garde pour lui.
method serveurs() {
    serve(80, r => "bonjour"); //! valeur renvoyée : « Response » attendu, « string » reçu
    serve(80, r => r.path); //! valeur renvoyée : « Response » attendu, « string » reçu
    serve("a", r => Response { }); //! aucune surcharge de « serve » n'accepte (string, fonction)
    NetworkError { }; //! valeur manquante pour : message | cette expression n'a aucun effet
    throw NetworkError { message: 3 }; //! champ « message » : « string » attendu, « int » reçu ; utilisez string(...) ou "${...}"
}
method cache() {
    fail("x"); //! méthode inconnue « fail »
    gp_net_connect("a", 3, 0.0); //! méthode inconnue « gp_net_connect »
    let l: Link? = null; //! type inconnu « Link »
    parseUrl("x"); //! méthode inconnue « parseUrl »
}
