enum Java { Un, Deux; method f() {} } //! pas de « ; » après les cas d'un enum
enum Seul { Un; } //! pas de « ; » après les cas d'un enum
enum Apres { Un method f() {} Deux, Trois } //! « method » attendu : les cas d'un enum se placent avant ses méthodes
enum Virgule { Un method f() { let x = 1; }, method g() {} } //! les cas d'un enum se placent avant ses méthodes
enum Cache { Un, private Deux private method f() {} } //! un cas d'enum ne peut pas être « private »
enum Double { private Un, private Deux(x: int) } //! un cas d'enum ne peut pas être « private » | un cas d'enum ne peut pas être « private »
enum Construit { Un constructor(x: int) {} } //! un enum n'a pas de constructeur ; une valeur s'écrit Construit.Cas
enum Oubli { Un Deux method f() { let y = 2; } method g() {} } //! « } » attendu ou « , » après un cas d'enum
enum Donnee { Un(x int), Deux method f() {} } //! « : » attendu après le nom de la donnée
enum Champ { Un, let x: int; method f() {} } //! « let » est un mot-clé
enum Corps { Un, method f() { let = 1; } method g() {} } //!
enum Deux { Un Deux method f() { let = 1; } } //! « } » attendu ou « , » | nom de variable attendu
enum Ouvert { Un Deux Trois //! « } » attendu ou « , »
class Suite { var n: int; }
enum Dernier { Un; } //! pas de « ; » après les cas d'un enum
method main() {}
