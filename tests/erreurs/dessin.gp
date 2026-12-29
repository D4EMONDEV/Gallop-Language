// Les mauvais usages du dessin et des fenêtres.
method dessine(c: Canvas, w: Window) {
    c.circle(1, 2, Color.Red); //! Aucune méthode « circle » n'accepte (int, int, Color).
    c.circle(1, 2, 3, "red"); //! Aucune méthode « circle » n'accepte (int, int, int, string).
    c.clear(Red); //! Je ne connais pas le nom « Red ». Solution : écris « Color.Red ».
    c.clear(Color.Rouge); //! L'enum « Color » n'a pas de cas « Rouge ».
    c.rect(1, 2, 3, 4, 5, 6, Color.Red); //! Aucune méthode « rect » n'accepte (int, int, int, int, int, int, Color).
    c.isOpen(); //! « Canvas » n'a pas de méthode « isOpen ». Solution : pour appeler celle de « Window », retrouve d'abord cette classe, « if (x is Window(w)) { ... } ».
    c.raw; //! « raw » est « protected » : seules « Image » et les classes qui en héritent peuvent s'en servir.
    c.width = 3; //! Tu ne peux plus changer « width » : il est déclaré avec « let ». Solution : déclare-le avec « var ».
    c.image("chat.png", 1, 2); //! Aucune méthode « image » n'accepte (string, int, int).
    w.isDown("a"); //! Pour l'argument « key » de « isDown », j'attendais un « Key », et tu donnes un « string ».
    w.isDown(Key.Entree); //! L'enum « Key » n'a pas de cas « Entree ».
    let i: Image = loadImage("a.png", 3); //! Aucune méthode « loadImage » n'accepte (string, int).
    i.circle(1, 2, 3, Color.Red); //! « Image » n'a pas de méthode « circle ». Solution : pour appeler celle de « Canvas », retrouve d'abord cette classe, « if (x is Canvas(c)) { ... } ».
    w.nom = "a"; //! « Window » n'a pas de champ « nom ».
    let s = loadSound(3); //! Pour l'argument « path » de « loadSound », j'attendais un « string », et tu donnes un « int ». Solution : utilise « string(...) » ou « "${...}" ».
    s.volume = "fort"; //! Pour cette affectation, j'attendais un « double », et tu donnes un « string ».
    let k = Window("a", 3); //! « Window(string, int, int) » attend 3 arguments, et tu en donnes 2.
}
method cache() {
    readyImage(null); //! Je ne connais pas la méthode « readyImage ».
}
class Jeu extends Window {
    constructor() { } //! Ce constructeur doit d'abord appeler celui de « Window ». Solution : ajoute « super(...); ».
    override method circle(x: int) { } //! « circle(int) » ne remplace rien : dans « Canvas », c'est « circle(double, double, double, Color) ».
}
