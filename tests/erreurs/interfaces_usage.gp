interface Animal { method(string) cri(); }
interface Autre { method autre(); }
class Chien implements Animal {
    let nom: string = "a";
    method(string) cri() { return ""; }
    method joue() {}
}
class Chat implements Animal { method(string) cri() { return ""; } }
class Pierre { }
class Rocher { }
method f(a: Animal) {}
method ambigu(a: Animal) {}
method ambigu(a: Autre) {}
class Tout implements Animal, Autre { method(string) cri() { return ""; } method autre() {} }

method creations(d: Animal, m: Animal?) {
    let a = Animal { }; //! « Animal » est une interface ; créez un objet d'une classe qui l'implémente
    let b = Animal(); //! « Animal » est une interface ; créez un objet d'une classe qui l'implémente
    let c: Animal = Pierre { }; //! « Animal » attendu, « Pierre » reçu ; « Pierre » n'implémente pas « Animal »
    f(Pierre { }); //! « Pierre » n'implémente pas « Animal »
    f(m); //! mais cette valeur peut être null
    ambigu(Tout { }); //! appel ambigu
    let e: Chien = d; //! « Chien » attendu, « Animal » reçu ; « is » permet de retrouver la classe d'un objet : if (x is Chien(c)) { ... }
    let g: Autre = d; //! « Autre » attendu, « Animal » reçu ; « is » permet
    d.joue(); //! « Animal » n'a pas de méthode « joue » ; pour appeler celle de « Chien », retrouvez d'abord cette classe
    d.vole(); //! « Animal » n'a pas de méthode « vole »
    println(d.nom); //! « Animal » n'a pas de champ « nom » : une interface ne donne accès qu'à ses méthodes
    println(d); //! une valeur de type « Animal » ne peut pas être affichée
    println(m.cri()); //! peut être null
    println(d == Pierre { }); //! « == » ne s'applique pas à « Animal » et « Pierre »
    println(d == null); //! n'est jamais null
}

method main() { }
