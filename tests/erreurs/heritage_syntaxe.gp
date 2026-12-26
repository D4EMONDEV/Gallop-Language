class A { method f() { } }
struct Q extends A { } //! une struct n'hérite d'aucune autre : elle est copiée d'une variable à l'autre ; utilisez une classe
enum R extends A { X } //! un enum n'hérite d'aucun autre : « match » doit connaître tous ses cas
exception S extends A { } //! une exception n'hérite d'aucune autre ; « catch (e) » les attrape toutes
interface I extends A { } //! une interface n'en prolonge pas une autre ; une classe peut en implémenter plusieurs
class C extends { } //! nom de classe attendu
class D extends A, I { } //! une classe n'hérite que d'une seule autre ; elle peut en revanche implémenter plusieurs interfaces
class E implements I extends A { } //! « extends » se place avant « implements »
abstract method f() { } //! « class » attendu après « abstract »
abstract struct F { } //! « class » attendu après « abstract »
abstract class G { abstract method f() { } } //! « f » est « abstract » : les classes qui héritent de « G » écrivent son corps ; terminez par « ; », ou retirez « abstract »
class H { abstract method f(); } //! seule une classe « abstract » demande une méthode à celles qui en héritent ; écrivez « abstract class H »
abstract class J { private abstract method f(); static abstract method g(); abstract static method h(); } //! cette méthode est « private » : aucune classe ne pourrait l'écrire ; utilisez « protected » | une méthode « static » n'appartient à aucun objet : elle ne peut pas être « abstract » | une méthode « static » n'appartient à aucun objet : elle ne peut pas être « abstract »
interface K { abstract method f(); protected method g(); } //! « abstract » est de trop : une classe écrit toujours les méthodes sans corps d'une interface | « protected » ne sert que dans une classe, pour celles qui en héritent
abstract //! « class » attendu après « abstract »