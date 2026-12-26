// Les mauvais usages du dessin et des fenêtres.
method dessine(c: Canvas, w: Window) {
    c.circle(1, 2, Color.Red); //! aucune surcharge de « circle » n'accepte (int, int, Color)
    c.circle(1, 2, 3, "red"); //! aucune surcharge de « circle » n'accepte (int, int, int, string)
    c.clear(Red); //! nom inconnu « Red » ; écrivez Color.Red
    c.clear(Color.Rouge); //! l'enum « Color » n'a pas de cas « Rouge »
    c.rect(1, 2, 3, 4, 5, 6, Color.Red); //! aucune surcharge de « rect » n'accepte (int, int, int, int, int, int, Color)
    c.isOpen(); //! « Canvas » n'a pas de méthode « isOpen » ; pour appeler celle de « Window », retrouvez d'abord cette classe : if (x is Window(w)) { ... }
    c.raw; //! « raw » est « protected » : seules « Image » et les classes qui en héritent peuvent s'en servir
    c.width = 3; //! le champ « width » est déclaré avec « let » et n'est pas modifiable
    c.image("chat.png", 1, 2); //! aucune surcharge de « image » n'accepte (string, int, int)
    w.isDown("a"); //! argument « key » de « isDown » : « Key » attendu, « string » reçu
    w.isDown(Key.Entree); //! l'enum « Key » n'a pas de cas « Entree »
    let i: Image = loadImage("a.png", 3); //! aucune surcharge de « loadImage » n'accepte (string, int)
    i.circle(1, 2, 3, Color.Red); //! « Image » n'a pas de méthode « circle » ; pour appeler celle de « Canvas », retrouvez d'abord cette classe : if (x is Canvas(c)) { ... }
    w.nom = "a"; //! « Window » n'a pas de champ « nom »
    let s = loadSound(3); //! argument « path » de « loadSound » : « string » attendu, « int » reçu ; utilisez string(...) ou "${...}"
    s.volume = "fort"; //! affectation : « double » attendu, « string » reçu
    let k = Window("a", 3); //! « Window(string, int, int) » attend 3 arguments, 2 reçus
}
method cache() {
    readyImage(null); //! méthode inconnue « readyImage »
}
class Jeu extends Window {
    constructor() { } //! le constructeur doit appeler celui de « Window » : super(...)
    override method circle(x: int) { } //! « circle(int) » ne remplace rien : dans « Canvas », c'est « circle(double, double, double, Color) »
}
