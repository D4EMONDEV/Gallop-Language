public import imports.sous.voisin; //! « let », « method », « class », « struct », « enum », « interface » ou « exception » attendu après « public »
public private class A { //! un seul de ces mots suffit : « private » pour ce fichier seul, « public » ou rien pour les autres aussi
    public private let x: int = 1; //! un seul de ces mots suffit : « private » pour la classe seule, « protected » pour elle et celles qui en héritent, « public » ou rien pour tout le monde
    static public var t: int = 1; //! « public » se place avant « static »
    private public method f() { } //! un seul de ces mots suffit
    override public method g() { } //! « public » se place avant « override »
    public n: int; //! « let », « var », « method », « constructor » ou « destructor » attendu dans une classe
}
abstract public class B { protected public let x: int = 1; } //! « public » se place avant « abstract » | un seul de ces mots suffit
public test "x" { } //! « public » est inutile devant un test : rien ne peut l'appeler
public extern "a.h" { } //! « public » est de trop devant un bloc « extern » : ses noms se voient déjà des autres fichiers
public x; //! ou « exception » attendu après « public »
public let RIEN = ; //! expression attendue
public enum E { public Un, private Deux } //! « public » est de trop : tous les cas d'un enum le sont | un cas d'enum ne peut pas être « private »
public protected class C { } //! « protected » ne sert que dans une classe
struct public { } //! « public » est un mot-clé et ne peut pas servir de nom
method f() { let public = 1; } //! « public » est un mot-clé et ne peut pas servir de nom
method main() {
    public let x = 1; //! expression attendue
}
