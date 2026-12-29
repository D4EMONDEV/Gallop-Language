// Une image et un son se lisent avec loadImage et loadSound.
method main() {
    let i = Image("chat.png"); //! Pour l'argument « raw » de « Image », j'attendais un « GpImage », et tu donnes un « string ». Solution : pour lire un fichier, écris « loadImage(...) ».
    let s = Sound("a.wav"); //! Pour l'argument « raw » de « Sound », j'attendais un « GpSound », et tu donnes un « string ». Solution : pour lire un fichier, écris « loadSound(...) ».
    let c = Canvas("a"); //! « Canvas(int, int) » attend 2 arguments, et tu en donnes 1.
    let k = Color.Rgb(1, 2, 3); //! « Rgb » attend 4 valeurs, et tu en donnes 3. Solution : écris « Color.Rgb(red: int, green: int, blue: int, alpha: int) ».
    loadImage("a.png").save(); //! « save(string) » attend 1 argument, et tu n'en donnes pas.
}
