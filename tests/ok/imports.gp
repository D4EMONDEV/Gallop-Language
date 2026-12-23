import imports.formes.cercle;
import imports.formes.carré;
import imports.match;       // un mot-clé convient comme nom de fichier
import imports.liste;

// Le même nom que dans d'autres fichiers, où il est « private ».
private method(string) aide() { return "aide principale"; }

private class Compteur {
    var total: int = 0;
    method ajoute(n: int) { total += n; }
}

// Complète les surcharges venues de cercle.gp et carré.gp.
method(string) nomme(n: int) { return "entier ${n}"; }

// Porter le nom d'un type importé n'est une erreur que si l'on utilise ce nom.
method Maillon() {}

struct Cadre { forme: Cercle; bord: Carré; }

class Page {
    let titre: string;
    var cadres: Cadre[] = [];
    let accueil: string = aide();
    method(string) Carré() { return "méthode ${titre}"; }
    method(string) essai() { return Carré(); } // celle de la classe
}

method main() {
    println(aide());
    println(nomme(1) + ", " + nomme(Cercle { rayon: 2.0 }) + ", " + nomme(Carré { côté: 3.0 }));

    // Une valeur dont le type n'est pas importé s'utilise, sans pouvoir nommer ce type.
    let j = jugement(12);
    println(match (j) { Bon(points) => points; Mauvais => 0; });
    println(match (jugement(2)) { Bon => "bon"; Mauvais => "mauvais"; });

    let page = Page { titre: "Accueil" };
    page.cadres.push(Cadre { forme: Cercle { rayon: 1.0 }, bord: Carré { côté: 2.0 } });
    println(page.essai());
    println("${page.titre} ${page.accueil} ${page.cadres[0].bord.côté} ${aire(page.cadres[0].forme)}");

    // Une méthode importée comme valeur, et une fonction donnée à une méthode importée.
    let tailles = [1.0, 2.0].map(cercle);
    println(tailles.map(aire).map(a => int(a)).map(n => "${n}").join(" "));
    let c = Compteur { };
    parcours(liste([3, 4, 5]), n => { c.ajoute(n); });
    println(c.total);

    // Deux classes nommées Compteur vivent dans deux fichiers.
    println("${mesure()} ${c.total}");
    let premier = liste([1, 2])!;
    println("${premier.valeur} ${premier.suivant!.valeur} ${longueur(premier)}");
}
