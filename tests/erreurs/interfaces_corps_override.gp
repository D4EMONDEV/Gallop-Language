interface A {
    method nom();
    method(string) salut() { return ""; }
    method(int) age(x: int) { return x; }
    private method(string) cadre(t: string) { return t; }
}
interface B { method(string) salut() { return "b"; } method(string) f() { return ""; } method k(); }
class Oublie implements A { method nom() {} method(string) salut() { return "x"; } } //! « A » donne déjà un corps à « salut() » ; pour le remplacer, écrivez « override method »
class Inutile implements A { override method nom() {} } //! « override » est inutile : « A » ne donne pas de corps à « nom() »
class Params implements A { method nom() {} override method(string) salut(x: int) { return ""; } } //! « salut(int) » ne remplace rien : dans « A », c'est « salut() »
class Rien implements A { method nom() {} override method(string) salu() { return ""; } } //! « salu » ne remplace rien : aucune interface de « Rien » n'a cette méthode
class Prive implements A { method nom() {} override method(string) cadre(t: string) { return t; } } //! « cadre(string) » est « private » dans « A » et ne se remplace pas
class Prive2 implements A { method nom() {} private override method(string) salut() { return ""; } } //! « A » demande cette méthode : elle ne peut pas être « private »
class Prive3 implements A { method nom() {} private method(string) salut() { return ""; } } //! « A » demande cette méthode : elle ne peut pas être « private »
class Seule { override method f() {} } //! « f » ne remplace rien : « Seule » n'hérite d'aucune classe et n'implémente aucune interface
class Resultat implements A { method nom() {} override method(int) salut() { return 1; } } //! « salut() » renvoie « string » dans l'interface « A », pas « int »
class Inconnue implements A, Zut { method nom() {} override method zut() {} } //! type inconnu « Zut »
class Faux implements A { method nom() {} override method(Absent) salut() { return ""; } } //! type inconnu « Absent »
interface Fausse { method f(x: Absent) {} method(Absent) g() {} } //! type inconnu « Absent » | type inconnu « Absent »
class Suite implements Fausse { override method f(x: int) {} method(int) g() { return 1; } }
class Faux2 implements A { method nom() {} override method(string) salut(x: Absent) { return ""; } } //! type inconnu « Absent »
interface Deux { private method t(x: int) {} method t(); }
class Voisines implements Deux { override method t() {} } //! « override » est inutile : « Deux » ne donne pas de corps à « t() »
class Sienne implements A { method nom() {} method(string) cadre(t: string) { return t; } method(string) salut(x: int) { return ""; } }
method main() {}
