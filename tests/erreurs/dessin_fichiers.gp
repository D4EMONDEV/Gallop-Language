// Une image et un son se lisent avec loadImage et loadSound.
method main() {
    let i = Image("chat.png"); //! argument « raw » de « Image » : « GpImage » attendu, « string » reçu ; pour lire un fichier, écrivez loadImage(...)
    let s = Sound("a.wav"); //! argument « raw » de « Sound » : « GpSound » attendu, « string » reçu ; pour lire un fichier, écrivez loadSound(...)
    let c = Canvas("a"); //! « Canvas(int, int) » attend 2 arguments, 1 reçu
    let k = Color.Rgb(1, 2, 3); //! « Rgb » attend 4 valeurs, 3 reçues : Color.Rgb(red: int, green: int, blue: int, alpha: int)
    loadImage("a.png").save(); //! « save(string) » attend 1 argument, 0 reçu
}
