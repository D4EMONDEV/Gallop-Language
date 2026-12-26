// Les classes, l'héritage, les types génériques et les erreurs en cours de lecture.
exception Panne { quoi: string; }

method(int) panne() { println("(un calcul)"); throw Panne { quoi: "valeur de départ" }; }

interface Bruyant { method(string) cri(); }

abstract class Animal implements Bruyant {
    let nom: string;
    protected var secret: int = 5;
    private var cache: string[] = ["c"];
    weak var ami: Animal? = null;

    abstract method(string) cri();
    method(string) tout() { return "${nom} ${secret} ${cache} ${ami == null}"; }
}

class Chien extends Animal {
    var os: int as "nb-os" = 2;
    static var total: int = 0;

    override method(string) cri() { return "ouaf"; }
    destructor() { println("adieu ${nom}"); }
}

class Chat extends Animal {
    var vies: int = 9;
    override method(string) cri() { return "miaou"; }
}

class Boite<T> {
    var contenu: T;
    var suite: Boite<T>? = null;
}

class Compte {
    let nom: string;
    var solde: double = 0;
    constructor(nom: string) { this.nom = nom; }
}

struct Fragile { nom: string; n: int = panne(); }

enum Liste { Fin, Noeud(valeur: int, suite: Liste) }

method essai<T>(texte: string) {
    try { println(toJson(fromJson<T>(texte))); }
    catch (e: JsonError) { println("JsonError : ${e.message}"); }
    catch (e: Panne) { println("Panne : ${e.quoi}"); }
}

method main() {
    // Un objet s'écrit avec tous les champs de sa classe, sauf ceux qu'elle cache.
    let rex = Chien { nom: "Rex" };
    let animaux: Animal[] = [rex, Chat { nom: "Tom", vies: 3 }];
    rex.ami = animaux[1];
    println(toJson(animaux));
    let bruyant: Bruyant = rex;
    println(toJson(bruyant));
    println(toJson(Compte("Zoé")));

    // Une classe se lit comme une struct.
    let max = fromJson<Chien>("{\"nom\": \"Max\", \"nb-os\": 7, \"secret\": 9, \"cache\": 1, \"ami\": 3}");
    println("${max.tout()} ${max.os} ${max.cri()}");
    essai<Boite<string>>("{\"contenu\": \"a\", \"suite\": {\"contenu\": \"b\"}}");
    essai<Boite<int[]>[]>("[{\"contenu\": [1]}, {\"contenu\": [], \"suite\": null}]");

    // Un objet qui n'est pas terminé disparaît sans son destructeur ; les autres le lancent.
    essai<Chien[]>("[{\"nom\": \"A\"}, {\"nom\": \"B\"}, {\"nom\": \"C\", \"nb-os\": true}]");
    essai<Chien>("{\"nom\": \"D\", \"nom\": \"E\"}");
    essai<Boite<string>>("{\"contenu\": \"a\", \"suite\": {\"contenu\": \"b\", \"contenu\": \"c\", \"contenu\": 3}}");
    essai<Boite<Chien>>("{\"contenu\": {\"nom\": \"F\"}, \"contenu\": {\"nom\": \"G\"}}");
    essai<Chien[string]>("{\"a\": {\"nom\": \"H\"}, \"b\": {\"nom\": \"I\"}, \"a\": {\"nom\": \"J\"}}");
    essai<Chien[string]>("{\"a\": {\"nom\": \"K\"}, \"b\": {\"nom\": \"L\"}, \"a\": 3}");

    // Une valeur de départ ne se calcule que si le champ manque.
    essai<Fragile>("{\"nom\": \"x\", \"n\": 3}");
    essai<Fragile>("{\"nom\": \"x\"}");
    essai<Fragile>("{}");
    essai<Fragile[]>("[{\"nom\": \"x\", \"n\": 1}, {\"nom\": \"y\"}]");
    essai<Fragile[]>("[{\"nom\": \"x\"}, {\"nom\": \"y\"}, 3]");    // la première erreur arrête tout

    // Des valeurs qui se contiennent
    essai<Liste>("{\"Noeud\": {\"valeur\": 1, \"suite\": {\"Noeud\": {\"valeur\": 2, \"suite\": \"Fin\"}}}}");
    let boucle = Boite<int> { contenu: 1 };
    boucle.suite = boucle;
    try { println(toJson(boucle)); } catch (e: JsonError) { println(e.message); }
    boucle.suite = null;

    // Dans une tâche
    var profond = "0";
    for (let i in 1..990) { profond = "[${profond}]"; }
    let t = start(() => toJson(parseJson(profond)).length);
    println(t.wait());
    let u = start(() => fromJson<int>("trois"));
    try { println(u.wait()); } catch (e: JsonError) { println(e.message); }
}
