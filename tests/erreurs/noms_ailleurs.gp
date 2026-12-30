// Une méthode d'une classe cache celle d'ailleurs qui a le même nom et le même nombre d'arguments.
import noms_ailleurs.mesures;

method(int) double2(n: int) { return n * 2; }
class Regle {
    method(string) range(nom: string, long: int) { return nom; }
    method(int) double2(nom: string) { return 0; }
    static method pose(a: int) { }
    method essai() {
        range(1, 2.5); //! La méthode « range(string, int) » de ta classe n'attend pas ces arguments. Pourquoi : ta méthode « range » cache celle de noms_ailleurs/mesures.gp, qui a le même nom. Solution : écris « mesures.range ».
        range(1); //! « range(string, int) » attend 2 arguments, et tu en donnes 1.
        range("a", "b"); //! Pour l'argument « long » de « range », j'attendais un « int », et tu donnes un « string ».
        double2(4); //! La méthode « double2(string) » de ta classe n'attend pas ce que tu lui donnes. Pourquoi : ta méthode « double2 » cache celle de ce fichier, qui a le même nom. Solution : pour te servir des deux, renomme l'une d'elles.
        pose("a"); //! La méthode « pose(int) » de ta classe n'attend pas ce que tu lui donnes. Pourquoi : ta méthode « pose » cache celle de ce fichier, qui a le même nom. Solution : pour te servir des deux, renomme l'une d'elles.
    }
}
method pose(a: string) { }
struct Boite { cote: int; method(int) double2(nom: string) { return double2(cote); } } //! La méthode « double2(string) » n'attend pas ce que tu lui donnes. Pourquoi : ta méthode « double2 » cache celle de ce fichier, qui a le même nom. Solution : pour te servir des deux, renomme l'une d'elles.
method(int) int[].double2(nom: string) { return double2(this[0]); } //! La méthode « int[].double2(string) » n'attend pas ce que tu lui donnes. Pourquoi : ta méthode « double2 » cache celle de ce fichier, qui a le même nom. Solution : pour te servir des deux, renomme l'une d'elles.

method main() { }
