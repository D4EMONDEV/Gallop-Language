struct S implements B { x: int; } //! Seule une classe peut implémenter une interface.
enum E implements B { X method h() {} } //! Seule une classe peut implémenter une interface.
interface F implements B { method h(); } //! Seule une classe peut implémenter une interface.
interface Corps {
    method h() //! Il manque « ; » après une méthode d'interface, ou « { » pour lui donner un corps.
}
interface Champs {
    let x: int; //! Une interface ne contient que des méthodes. Solution : commence par « method ».
    weak var y: Champs? = null; //! Une interface ne contient que des méthodes. Solution : commence par « method ».
    nom: string; //! Une interface ne contient que des méthodes. Solution : commence par « method ».
    constructor(x: int) { } //! Une interface n'a pas de constructeur : ce sont les classes qui créent des objets.
    method bonne();
}
interface Herite extends Champs { } //! Une interface n'en prolonge pas une autre. Solution : une classe peut en implémenter plusieurs.
interface { } //! Il manque le nom de l'interface.
class Vide implements { } //! Il manque le nom d'une interface.
class Virgule implements Champs, { } //! Il manque le nom d'une interface.
class Mot implements int { } //! « int » est un mot de Gallop : il ne peut pas servir de nom. Solution : choisis un autre nom.
class SansCorps { method f(); } //! Il manque « { » pour ouvrir le bloc.
implements Champs //! Je ne comprends pas ce que tu déclares ici. Solution : commence par « let », « method », « class », « struct », « enum », « interface », « exception » ou « test ».
private interface Cachee { method f(); }
interface Ouverte { method f();
class Suite { } //! Il manque « } » pour fermer « Ouverte ».
method main() { }
