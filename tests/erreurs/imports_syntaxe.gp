import "lexer.gp"; //! Un fichier s'importe sans guillemets ni « .gp ». Solution : écris « import lexer; ».
import mon-fichier; //! Le nom d'un fichier importé ne contient que des lettres, des chiffres et « _ ».
import outils/texte; //! Les dossiers se séparent par un point. Solution : écris « import outils.texte; ».
import ; //! Il manque le nom du fichier. Solution : écris « import lexer; ».
import a.; //! Il manque le nom du fichier. Solution : écris « import lexer; ».
import b //! Il manque « ; » après le nom du fichier importé.
private import imports.sous.voisin; //! Je ne comprends pas ce que tu déclares après « private ». Solution : continue par « let », « method », « class », « struct », « enum », « interface » ou « exception ».
private var x: int = 1; //! Une « var » se déclare dans une méthode. Solution : en dehors, « let » déclare une constante.
private class A {
    private n: int; //! Je ne comprends pas ce que tu déclares dans cette classe. Solution : commence par « let », « var », « method », « constructor » ou « destructor ».
    private private method f() {} //! Un seul de ces mots suffit. Solution : garde « private » pour la classe seule, « protected » pour elle et celles qui en héritent, ou « public » pour tout le monde.
}
import tard; //! Les « import » se placent tout en haut du fichier.
method main() {
    private let y = 1; //! Il manque une valeur ici.
}
private enum E { Un }
class Ouverte {
    let n: int;
private struct S { n: int; } //! Il manque « } » pour fermer « Ouverte ».
