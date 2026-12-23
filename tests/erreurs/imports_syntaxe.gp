import "lexer.gp"; //! un fichier s'importe sans guillemets ni extension : import lexer;
import mon-fichier; //! le nom d'un fichier importé ne contient que des lettres, des chiffres et « _ »
import outils/texte; //! les dossiers se séparent par un point : import outils.texte;
import ; //! nom de fichier attendu
import a.; //! nom de fichier attendu
import b //! « ; » attendu après le nom du fichier importé
private import imports.sous.voisin; //! « class », « struct » ou « enum » attendu après « private »
private let x: int = 1; //! « class », « struct » ou « enum » attendu après « private »
private class A {
    private let n: int; //! il n'existe pas encore pour les membres d'une classe
    private method f() {} //! il n'existe pas encore pour les membres d'une classe
}
import tard; //! les « import » se placent au début du fichier
public class B {} //! « public » est réservé
method main() {
    private let y = 1; //! expression attendue
}
private enum E { Un }
class Ouverte {
    let n: int;
private struct S { n: int; } //! « } » attendu pour fermer « Ouverte »
