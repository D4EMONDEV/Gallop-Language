// Une maison inventée, pour essayer.
import catalogue;
import modele;
import murs;
import plan;

private method(Endroit) la(x: int, y: int) { return Endroit { x: x, y: y }; }

method(Maison) maisonDExemple() {
    let m = Maison { nom: "La maison d'exemple" };
    for (let c in [[0, 0, 1020, 0], [1020, 0, 1020, 780], [1020, 780, 0, 780], [0, 780, 0, 0], [0, 440, 1020, 440], [620, 0, 620, 440], [300, 440, 300, 780], [520, 440, 520, 780], [760, 440, 760, 780]]) {
        m.ajouteMur(la(c[0], c[1]), la(c[2], c[3]));
    }
    // Une ouverture se place par l'endroit où est son milieu.
    let ouvre = (x: int, y: int, genre: Genre, largeur: int, autreCote: bool, autreSens: bool) => {
        let i = Plan(m).murEn(Vecteur { x: x, y: y }, 5)!;
        let mur = m.murs[i];
        let estRetourne = mur.b.x < mur.a.x || mur.b.y < mur.a.y;       // comme si tous les murs allaient vers la droite ou vers le bas
        mur.ouvertures.push(Ouverture { genre: genre, place: round(mur.a.loinDe(la(x, y))), largeur: largeur, autreCote: autreCote != estRetourne, autreSens: autreSens != estRetourne });
    };
    ouvre(180, 0, Genre.Baie, 240, false, false);
    ouvre(470, 0, Genre.Fenetre, 120, false, false);
    ouvre(0, 220, Genre.Fenetre, 140, false, false);
    ouvre(820, 0, Genre.Fenetre, 140, false, false);
    ouvre(1020, 200, Genre.Baie, 160, false, false);
    ouvre(620, 330, Genre.Porte, 93, false, false);
    ouvre(400, 440, Genre.Porte, 93, true, false);
    ouvre(410, 780, Genre.Porte, 93, true, false);
    ouvre(300, 520, Genre.Porte, 83, false, false);
    ouvre(520, 700, Genre.Porte, 73, true, true);
    ouvre(700, 440, Genre.Porte, 83, false, false);
    ouvre(150, 780, Genre.Fenetre, 140, false, false);
    ouvre(640, 780, Genre.Fenetre, 60, false, false);
    ouvre(900, 780, Genre.Fenetre, 140, false, false);
    ouvre(760, 500, Genre.Porte, 83, true, false);
    let boutique = Magasin { };
    let pose = (sorte: string, x: int, y: int, angle: int, couleur: int) => {
        let c = boutique.modele(sorte)!;
        m.meubles.push(Meuble { sorte: sorte, x: x, y: y, angle: angle, largeur: c.largeur, profondeur: c.profondeur, hauteur: c.hauteur, couleur: couleur });
    };
    pose("Tapis", 240, 200, 0, 5);
    pose("Canapé", 240, 330, 180, 1);
    pose("Table basse", 240, 210, 0, 0);
    pose("Fauteuil", 78, 215, 280, 3);
    pose("Télévision", 470, 45, 0, 2);
    pose("Bibliothèque", 560, 419, 180, 0);
    pose("Plante", 60, 60, 0, 4);
    pose("Lampadaire", 45, 400, 0, 0);
    m.nomme(la(300, 250), "Salon", Sol.Parquet, 0);
    pose("Table", 800, 270, 0, 0);
    for (let c in [[760, 205, 0], [840, 205, 0], [760, 335, 180], [840, 335, 180]]) { pose("Chaise", c[0], c[1], c[2], 1); }
    pose("Réfrigérateur", 660, 50, 0, 0);
    pose("Plan de travail", 752, 46, 0, 4);
    pose("Évier", 852, 46, 0, 4);
    pose("Cuisinière", 922, 46, 0, 0);
    pose("Tiroirs", 975, 46, 0, 4);
    m.nomme(la(800, 250), "Cuisine", Sol.Carrelage, 1);
    pose("Lit double", 124, 610, 270, 1);
    pose("Table de nuit", 38, 500, 270, 0);
    pose("Table de nuit", 38, 720, 270, 0);
    pose("Commode", 268, 690, 90, 0);
    m.nomme(la(150, 600), "Chambre", Sol.Parquet, 3);
    m.nomme(la(410, 600), "Entrée", Sol.Carrelage, 0);
    pose("Douche", 575, 500, 0, 0);
    pose("Lavabo", 728, 640, 90, 0);
    pose("WC", 690, 732, 180, 0);
    m.nomme(la(640, 600), "Salle de bains", Sol.Carrelage, 4);
    pose("Lit simple", 957, 660, 180, 2);
    pose("Bureau", 935, 480, 0, 0);
    pose("Chaise", 935, 535, 180, 2);
    m.nomme(la(890, 600), "Bureau", Sol.Moquette, 2);
    return m;
}

private method Maison.nomme(e: Endroit, nom: string, sol: Sol, teinte: int) { pieces.push(Piece { la: e, nom: nom, sol: sol, teinte: teinte }); }
