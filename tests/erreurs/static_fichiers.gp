import static_fichiers.a;
import static_fichiers.b;
method main() {
    println(Commun.X); //! « Commun » est déclaré dans static_fichiers/a.gp et dans static_fichiers/b.gp ; précisez : a.Commun ou b.Commun
    Commun.f(); //! « Commun » est déclaré dans static_fichiers/a.gp et dans static_fichiers/b.gp ; précisez : a.Commun ou b.Commun
    println(Compte.CACHE); //! « CACHE » est « private » : seules les méthodes de « Compte » peuvent s'en servir
    let t: int[Commun.X] = [0; 3]; //! « Commun » est déclaré dans static_fichiers/a.gp et dans static_fichiers/b.gp ; précisez : a.Commun ou b.Commun
    println(Loin.Y); //! nom inconnu « Loin » ; ce nom vient de static_fichiers/c.gp : ajoutez « import static_fichiers.c; »
    println(Y); //! nom inconnu « Y »
    let u: int[Loin.Y] = [0; 3]; //! type inconnu « Loin » ; ce nom vient de static_fichiers/c.gp : ajoutez « import static_fichiers.c; »
    match (3) { Commun.X => {} else => {} } //! « Commun » est déclaré dans static_fichiers/a.gp et dans static_fichiers/b.gp ; précisez : a.Commun ou b.Commun
}
