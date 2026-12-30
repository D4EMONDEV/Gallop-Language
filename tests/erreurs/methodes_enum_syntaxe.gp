enum Java { Un, Deux; method f() {} } //! Il n'y a pas de « ; » après les cas d'un enum. Solution : retire-le.
enum Seul { Un; } //! Il n'y a pas de « ; » après les cas d'un enum. Solution : retire-le.
enum Apres { Un method f() {} Deux, Trois } //! Il manque « method ». Solution : si c'est un cas de l'enum, place-le avant les méthodes.
enum Virgule { Un method f() { let x = 1; }, method g() {} } //! Il manque « method ». Solution : si c'est un cas de l'enum, place-le avant les méthodes.
enum Cache { Un, private Deux private method f() {} } //! Un cas d'enum ne peut pas être « private ». Pourquoi : « match » doit pouvoir les traiter tous.
enum Double { private Un, private Deux(x: int) } //! Un cas d'enum ne peut pas être « private ». Pourquoi : « match » doit pouvoir les traiter tous. | Un cas d'enum ne peut pas être « private ». Pourquoi : « match » doit pouvoir les traiter tous.
enum Construit { Un constructor(x: int) {} } //! Un enum n'a pas de constructeur. Solution : une de ses valeurs s'écrit « Construit.Cas ».
enum Oubli { Un Deux method f() { let y = 2; } method g() {} } //! Il manque « } » ou « , » après un cas d'enum.
enum Donnee { Un(x int), Deux method f() {} } //! Il manque « : » après le nom de la donnée. Solution : écris « nom: type ».
enum Champ { Un, let x: int; method f() {} } //! « let » est un mot de Gallop : il ne peut pas servir de nom. Solution : choisis un autre nom.
enum Corps { Un, method f() { let = 1; } method g() {} } //! Il manque le nom de la variable.
enum Deux { Un Deux method f() { let = 1; } } //! Il manque « } » ou « , » après un cas d'enum. | Il manque le nom de la variable.
enum Ouvert { Un Deux Trois //! Il manque « } » ou « , » après un cas d'enum.
class Suite { var n: int; }
enum Separes { Un; Deux; Trois } //! Les cas d'un enum ne se séparent pas par « ; ». Solution : écris « , » entre deux cas.
enum Suivis { Un; Deux; method f() { let = 1; } } //! Les cas d'un enum ne se séparent pas par « ; ». Solution : écris « , » entre deux cas. | Il manque le nom de la variable.
enum Dernier { Un; } //! Il n'y a pas de « ; » après les cas d'un enum. Solution : retire-le.
method main() {}
