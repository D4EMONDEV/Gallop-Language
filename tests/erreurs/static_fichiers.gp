import static_fichiers.a;
import static_fichiers.b;
method main() {
    println(Commun.X); //! « Commun » est déclaré dans static_fichiers/a.gp et dans static_fichiers/b.gp : je ne sais pas lequel choisir. Solution : écris « a.Commun » ou « b.Commun ».
    Commun.f(); //! « Commun » est déclaré dans static_fichiers/a.gp et dans static_fichiers/b.gp : je ne sais pas lequel choisir. Solution : écris « a.Commun » ou « b.Commun ».
    println(Compte.CACHE); //! « CACHE » est « private » : seules les méthodes de « Compte » peuvent s'en servir.
    let t: int[Commun.X] = [0; 3]; //! « Commun » est déclaré dans static_fichiers/a.gp et dans static_fichiers/b.gp : je ne sais pas lequel choisir. Solution : écris « a.Commun » ou « b.Commun ».
    println(Loin.Y); //! Je ne connais pas le nom « Loin ». Pourquoi : ce nom vient de static_fichiers/c.gp. Solution : ajoute « import static_fichiers.c; ».
    println(Y); //! Je ne connais pas le nom « Y ».
    let u: int[Loin.Y] = [0; 3]; //! Je ne connais pas le type « Loin ». Pourquoi : ce nom vient de static_fichiers/c.gp. Solution : ajoute « import static_fichiers.c; ».
    match (3) { Commun.X => {} else => {} } //! « Commun » est déclaré dans static_fichiers/a.gp et dans static_fichiers/b.gp : je ne sais pas lequel choisir. Solution : écris « a.Commun » ou « b.Commun ».
}
