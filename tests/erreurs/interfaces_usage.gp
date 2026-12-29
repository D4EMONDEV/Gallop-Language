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
    let a = Animal { }; //! « Animal » est une interface : elle ne crée pas d'objet. Solution : crée un objet d'une classe qui l'implémente.
    let b = Animal(); //! « Animal » est une interface : elle ne crée pas d'objet. Solution : crée un objet d'une classe qui l'implémente.
    let c: Animal = Pierre { }; //! Pour la variable « c », j'attendais un « Animal », et tu donnes un « Pierre ». Pourquoi : « Pierre » n'implémente pas « Animal ».
    f(Pierre { }); //! Pour l'argument « a » de « f », j'attendais un « Animal », et tu donnes un « Pierre ». Pourquoi : « Pierre » n'implémente pas « Animal ».
    f(m); //! Pour l'argument « a » de « f », j'attendais un « Animal », mais cette valeur, de type « Animal? », est peut-être null. Solution : teste-la d'abord avec « != null », ou utilise « ?? » ou « ! ».
    ambigu(Tout { }); //! Plusieurs méthodes « ambigu » acceptent (Tout), et je ne sais pas laquelle choisir.
    let e: Chien = d; //! Pour la variable « e », j'attendais un « Chien », et tu donnes un « Animal ». Solution : retrouve la classe de l'objet avec « is », « if (x is Chien(c)) { ... } ».
    let g: Autre = d; //! Pour la variable « g », j'attendais un « Autre », et tu donnes un « Animal ». Solution : retrouve la classe de l'objet avec « is », « if (x is Autre(a)) { ... } ».
    d.joue(); //! « Animal » n'a pas de méthode « joue ». Solution : pour appeler celle de « Chien », retrouve d'abord cette classe, « if (x is Chien(c)) { ... } ».
    d.vole(); //! « Animal » n'a pas de méthode « vole ».
    println(d.nom); //! « Animal » n'a pas de champ « nom ». Pourquoi : une interface ne donne accès qu'à ses méthodes.
    println(d); //! Je ne sais pas afficher un « Animal ». Solution : ajoute « method(string) toString() » à « Animal ».
    println(m.cri()); //! Cette valeur, de type « Animal? », est peut-être null. Solution : teste-la d'abord avec « != null », ou utilise « ?. », « ?? » ou « ! ».
    println(d == Pierre { }); //! « == » ne s'applique pas à un « Animal » et un « Pierre ».
    println(d == null); //! Cette valeur de type « Animal » n'est jamais null.
}

method main() { }
