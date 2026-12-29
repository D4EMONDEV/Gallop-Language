public import imports.sous.voisin; //! Je ne comprends pas ce que tu déclares après « public ». Solution : continue par « let », « method », « class », « struct », « enum », « interface » ou « exception ».
public private class A { //! Un seul de ces mots suffit. Solution : garde « private » pour ce fichier seul, ou « public » pour les autres aussi.
    public private let x: int = 1; //! Un seul de ces mots suffit. Solution : garde « private » pour la classe seule, « protected » pour elle et celles qui en héritent, ou « public » pour tout le monde.
    static public var t: int = 1; //! Ces mots ne sont pas dans le bon ordre. Solution : écris « public » avant « static ».
    private public method f() { } //! Un seul de ces mots suffit. Solution : garde « private » pour la classe seule, « protected » pour elle et celles qui en héritent, ou « public » pour tout le monde.
    override public method g() { } //! Ces mots ne sont pas dans le bon ordre. Solution : écris « public » avant « override ».
    public n: int; //! Je ne comprends pas ce que tu déclares dans cette classe. Solution : commence par « let », « var », « method », « constructor » ou « destructor ».
}
abstract public class B { protected public let x: int = 1; } //! Ces mots ne sont pas dans le bon ordre. Solution : écris « public » avant « abstract ». | Un seul de ces mots suffit. Solution : garde « private » pour la classe seule, « protected » pour elle et celles qui en héritent, ou « public » pour tout le monde.
public test "x" { } //! « public » est de trop devant un test : rien ne peut l'appeler.
public extern "a.h" { } //! « public » est de trop devant un bloc « extern » : les autres fichiers voient déjà ses noms.
public x; //! Je ne comprends pas ce que tu déclares après « public ». Solution : continue par « let », « method », « class », « struct », « enum », « interface » ou « exception ».
public let RIEN = ; //! Il manque une valeur ici.
public enum E { public Un, private Deux } //! « public » est de trop : tous les cas d'un enum le sont déjà. | Un cas d'enum ne peut pas être « private ». Pourquoi : « match » doit pouvoir les traiter tous.
public protected class C { } //! « protected » ne sert que dans une classe, pour celles qui en héritent. Solution : pour cacher un nom aux autres fichiers, écris « private ».
struct public { } //! « public » est un mot de Gallop : il ne peut pas servir de nom. Solution : choisis un autre nom.
method f() { let public = 1; } //! « public » est un mot de Gallop : il ne peut pas servir de nom. Solution : choisis un autre nom.
method main() {
    public let x = 1; //! Il manque une valeur ici.
}
