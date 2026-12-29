struct A { age: int as age; }           //! Il manque des guillemets au nom de ce champ en JSON. Solution : écris « age: type as "nom" ».
struct B { c: int = 3 as "y"; }         //! « as » se place juste après le type. Solution : écris « c: type as "nom" = valeur; ».
struct C { nom: string as "a${1}"; }    //! Il faut un simple texte ici. Solution : retire « ${...} ».
class D { let e: int as; }              //! Il manque des guillemets au nom de ce champ en JSON. Solution : écris « e: type as "nom" ».
method main() { }
