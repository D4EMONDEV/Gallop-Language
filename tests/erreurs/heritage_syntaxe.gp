class A { method f() { } }
struct Q extends A { } //! Une struct n'hérite d'aucune autre. Pourquoi : elle est copiée d'une variable à l'autre. Solution : utilise une classe.
enum R extends A { X } //! Un enum n'hérite d'aucun autre. Pourquoi : « match » doit connaître tous ses cas.
exception S extends A { } //! Une exception n'hérite d'aucune autre. Solution : pour les attraper toutes, écris « catch (e) ».
interface I extends A { } //! Une interface n'en prolonge pas une autre. Solution : une classe peut en implémenter plusieurs.
class C extends { } //! Il manque le nom de la classe parente.
class D extends A, I { } //! Une classe n'hérite que d'une seule autre. Solution : pour en faire plus, elle peut implémenter plusieurs interfaces.
class E implements I extends A { } //! Ces mots ne sont pas dans le bon ordre. Solution : écris « extends » avant « implements ».
abstract method f() { } //! Il manque « class » après « abstract ».
abstract struct F { } //! Il manque « class » après « abstract ».
abstract class G { abstract method f() { } } //! « f » est « abstract » : elle n'a pas de corps. Pourquoi : ce sont les classes qui héritent de « G » qui l'écrivent. Solution : termine par « ; », ou retire « abstract ».
class H { abstract method f(); } //! « H » n'est pas « abstract » : elle ne peut rien demander aux classes qui en héritent. Solution : écris « abstract class H ».
abstract class J { private abstract method f(); static abstract method g(); abstract static method h(); } //! Cette méthode est « private » : aucune classe ne pourrait l'écrire. Solution : utilise « protected ». | Une méthode « static » ne peut pas être « abstract ». Pourquoi : elle n'appartient à aucun objet. | Une méthode « static » ne peut pas être « abstract ». Pourquoi : elle n'appartient à aucun objet.
interface K { abstract method f(); protected method g(); } //! « abstract » est de trop. Pourquoi : une classe écrit toujours les méthodes sans corps d'une interface. | « protected » ne sert que dans une classe, pour celles qui en héritent. Solution : retire-le.
abstract //! Il manque « class » après « abstract ».