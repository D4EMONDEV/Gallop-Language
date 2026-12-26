struct A { age: int as age; }           //! le nom de ce champ en JSON s'écrit entre guillemets : age: type as "nom"
struct B { c: int = 3 as "y"; }         //! « as » se place juste après le type : c: type as "nom" = valeur;
struct C { nom: string as "a${1}"; }    //! un simple texte est attendu ici
class D { let e: int as; }              //! le nom de ce champ en JSON s'écrit entre guillemets
method main() { }
