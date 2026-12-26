struct S implements B { x: int; } //! seule une classe peut implémenter une interface
enum E implements B { X method h() {} } //! seule une classe peut implémenter une interface
interface F implements B { method h(); } //! seule une classe peut implémenter une interface
interface Corps {
    method h() //! « ; » attendu après une méthode d'interface, ou « { » pour lui donner un corps
}
interface Champs {
    let x: int; //! « method » attendu : une interface ne contient que des méthodes
    weak var y: Champs? = null; //! « method » attendu : une interface ne contient que des méthodes
    nom: string; //! « method » attendu : une interface ne contient que des méthodes
    constructor(x: int) { } //! une interface n'a pas de constructeur : ce sont les classes qui créent des objets
    method bonne();
}
interface Herite extends Champs { } //! une interface n'en prolonge pas une autre ; une classe peut en implémenter plusieurs
interface { } //! nom d'interface attendu
class Vide implements { } //! nom d'interface attendu
class Virgule implements Champs, { } //! nom d'interface attendu
class Mot implements int { } //! « int » est un mot-clé et ne peut pas servir de nom
class SansCorps { method f(); } //! « { » attendu pour ouvrir le bloc
implements Champs //! « let », « method », « class », « struct », « enum », « interface », « exception » ou « test » attendu ici
private interface Cachee { method f(); }
interface Ouverte { method f();
class Suite { } //! « } » attendu pour fermer « Ouverte »
method main() { }
