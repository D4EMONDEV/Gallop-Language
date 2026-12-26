import "lexer.gp"; //! un fichier s'importe sans guillemets ni extension : import lexer;
import mon-fichier; //! le nom d'un fichier importé ne contient que des lettres, des chiffres et « _ »
import outils/texte; //! les dossiers se séparent par un point : import outils.texte;
import ; //! nom de fichier attendu : import lexer;
import a.; //! nom de fichier attendu : import lexer;
import b //! « ; » attendu après le nom du fichier importé
private import imports.sous.voisin; //! « let », « method », « class », « struct », « enum », « interface » ou « exception » attendu après « private »
private var x: int = 1; //! une « var » se déclare dans une méthode ; ici, « let » déclare une constante
private class A {
    private n: int; //! « let », « var », « method », « constructor » ou « destructor » attendu dans une classe
    private private method f() {} //! un seul de ces mots suffit : « private » pour la classe seule, « protected » pour elle et celles qui en héritent
}
import tard; //! les « import » se placent au début du fichier
method main() {
    private let y = 1; //! expression attendue
}
private enum E { Un }
class Ouverte {
    let n: int;
private struct S { n: int; } //! « } » attendu pour fermer « Ouverte »
