// Les meubles : chacun est décrit une seule fois, par quelques blocs. Vus d'en haut, ils font son dessin sur le plan ; en 3D, le meuble lui-même.
import modele;

enum Forme { Boite, Cylindre, Boule }
enum Matiere { Mate, Polie, Metal, Miroir, Verre, Lumiere }

// Un morceau de meuble, en centimètres. (x, z) est son milieu, par rapport à celui du meuble : x vers sa droite, z vers son devant. `bas` est sa hauteur.
struct Bloc {
    forme: Forme;
    x: double;
    bas: double;
    z: double;
    largeur: double;
    hauteur: double;
    profondeur: double;
    couleur: Color;
    matiere: Matiere = Matiere.Mate;
}

struct Coloris { nom: string; couleur: Color; }

// Un meuble du catalogue, à sa taille habituelle.
struct Modele {
    nom: string;
    rayon: string;
    largeur: int;
    profondeur: int;
    hauteur: int;
    coloris: Coloris[];
    estContreUnMur: bool = false;       // il se tourne tout seul vers la pièce
    estFranchissable: bool = false;     // on marche dessus, ou dessous
    fabrique: (Etabli) => void;
}

let RAYONS = ["Salon", "Cuisine", "Chambre", "Bains"];

private method(Coloris[]) tissus() {
    return [Coloris { nom: "Gris", couleur: rgb(150, 154, 162) }, Coloris { nom: "Bleu", couleur: rgb(74, 104, 146) },
        Coloris { nom: "Vert", couleur: rgb(94, 128, 104) }, Coloris { nom: "Moutarde", couleur: rgb(212, 164, 64) },
        Coloris { nom: "Brique", couleur: rgb(178, 86, 66) }, Coloris { nom: "Écru", couleur: rgb(226, 216, 198) }];
}
private method(Coloris[]) bois() {
    return [Coloris { nom: "Chêne", couleur: rgb(196, 152, 104) }, Coloris { nom: "Noyer", couleur: rgb(112, 76, 52) },
        Coloris { nom: "Blanc", couleur: rgb(240, 240, 238) }, Coloris { nom: "Noir", couleur: rgb(50, 50, 54) }, Coloris { nom: "Vert", couleur: rgb(104, 132, 116) }];
}
private method(Coloris[]) blancs() {
    return [Coloris { nom: "Blanc", couleur: rgb(246, 247, 248) }, Coloris { nom: "Noir", couleur: rgb(52, 54, 58) }];
}

private method(Color) blanc() { return rgb(246, 247, 248); }
private method(Color) acier() { return rgb(196, 200, 206); }
private method(Color) noir() { return rgb(34, 35, 39); }
private method(Color) chene() { return rgb(196, 152, 104); }
private method(Color) pierre() { return rgb(92, 94, 100); }
private method(Color) feuille() { return rgb(72, 124, 74); }
private method(Color) eau() { return rgb(206, 228, 238); }

// Là où l'on assemble un meuble de cette taille.
class Etabli {
    let l: double;
    let p: double;
    let h: double;
    let couleur: Color;
    let blocs: Bloc[] = [];
    private var forme: Forme = Forme.Boite;

    // Un bloc, dont on donne le milieu, le bas, puis la largeur, la hauteur et la profondeur.
    method bloc(x: double, bas: double, z: double, l: double, h: double, p: double, c: Color, m: Matiere) {
        blocs.push(Bloc { forme: forme, x: x, bas: bas, z: z, largeur: l, hauteur: h, profondeur: p, couleur: c, matiere: m });
    }
    method bloc(x: double, bas: double, z: double, l: double, h: double, p: double, c: Color) { bloc(x, bas, z, l, h, p, c, Matiere.Mate); }
    method rond(x: double, bas: double, z: double, rayon: double, h: double, c: Color, m: Matiere) {
        forme = Forme.Cylindre;
        bloc(x, bas, z, 2 * rayon, h, 2 * rayon, c, m);
        forme = Forme.Boite;
    }
    method boule(x: double, bas: double, z: double, rayon: double, c: Color, m: Matiere) {
        forme = Forme.Boule;
        bloc(x, bas, z, 2 * rayon, 2 * rayon, 2 * rayon, c, m);
        forme = Forme.Boite;
    }

    // Quatre pieds, à cette distance des bords.
    method pieds(jusque: double, taille: double, bord: double, c: Color) {
        for (let x in [-1, 1]) { for (let z in [-1, 1]) { bloc(x * (l / 2 - bord), 0, z * (p / 2 - bord), taille, jusque, taille, c); } }
    }
    // Des portes ou des tiroirs sur le devant : autant de colonnes et de lignes.
    method facade(bas: double, haut: double, colonnes: int, lignes: int, c: Color) {
        let large = l / colonnes; let grand = (haut - bas) / lignes;
        for (let i in 0..<colonnes) {
            for (let j in 0..<lignes) {
                let x = -l / 2 + large * (i + 0.5); let y = bas + grand * j;
                bloc(x, y + 1, p / 2 - 1, large - 2, grand - 2, 2.4, c, Matiere.Polie);
                if (lignes > 1) { bloc(x, y + grand - 7, p / 2 + 1, min(large * 0.35, 16), 1.4, 1.6, acier(), Matiere.Metal); }
                else { bloc(x + (if (i % 2 == 0) 1 else -1) * (large / 2 - 5), y + grand / 2 - 8, p / 2 + 1, 1.4, min(16, grand / 2), 1.6, acier(), Matiere.Metal); }
            }
        }
    }
}

// Un ton plus sombre, ou plus clair au-delà de 1.
method(Color) Color.ton(part: double) {
    let n = (c: int) => max(0, min(round(c * part), 255));
    return rgb(n(red()), n(green()), n(blue()), alpha());
}

private method siege(e: Etabli, places: int) {
    let c = e.couleur;
    let bras = min(16, e.l * 0.17);
    e.bloc(0, 6, 0, e.l, 24, e.p, c.ton(0.88));
    e.bloc(0, 30, -e.p / 2 + 10, e.l, e.h - 30, 20, c);
    for (let x in [-1, 1]) { e.bloc(x * (e.l - bras) / 2, 30, 4, bras, 24, e.p - 8, c); }
    let large = (e.l - 2 * bras) / places;
    for (let i in 0..<places) {
        let x = -e.l / 2 + bras + large * (i + 0.5);
        e.bloc(x, 30, 9, large - 1.5, 13, e.p - 22, c.ton(1.07));
        e.bloc(x, 43, -e.p / 2 + 25, large - 3, e.h - 40, 12, c.ton(1.07));
    }
    e.pieds(6, 5, 8, noir());
}

private method lit(e: Etabli, oreillers: int) {
    let c = e.couleur;
    e.bloc(0, 0, -e.p / 2 + 3, e.l + 4, e.h, 6, chene());
    e.bloc(0, 8, 3, e.l, 20, e.p - 6, chene().ton(0.92));
    e.pieds(8, 7, 10, chene().ton(0.8));
    e.bloc(0, 28, 2, e.l - 4, 18, e.p - 10, blanc());
    e.bloc(0, 32, 26, e.l + 1, 17, e.p - 56, c);
    e.bloc(0, 49, 26 - (e.p - 56) / 2 + 12, e.l + 1, 1.5, 24, c.ton(1.12));
    let large = (e.l - 14) / oreillers;
    for (let i in 0..<oreillers) { e.bloc(-e.l / 2 + 7 + large * (i + 0.5), 46, -e.p / 2 + 26, large - 8, 10, 36, blanc().ton(0.97)); }
}

private method caisson(e: Etabli, colonnes: int, lignes: int) {
    e.bloc(0, 0, -2, e.l - 4, 8, e.p - 8, noir());
    e.bloc(0, 8, -1, e.l, e.h - 12, e.p - 2, e.couleur.ton(0.94));
    e.facade(9, e.h - 5, colonnes, lignes, e.couleur);
    e.bloc(0, e.h - 4, 0, e.l, 4, e.p + 2, pierre(), Matiere.Polie);
}

private method robinet(e: Etabli, bas: double, z: double) {
    e.rond(0, bas, z, 1.4, 20, acier(), Matiere.Metal);
    e.bloc(0, bas + 19, z + 7, 2.4, 2.4, 16, acier(), Matiere.Metal);
}

method(Modele[]) catalogue() {
    return [
        Modele { nom: "Canapé", rayon: "Salon", largeur: 200, profondeur: 90, hauteur: 80, coloris: tissus(), estContreUnMur: true, fabrique: e => siege(e, max(1, round(e.l / 75))) },
        Modele { nom: "Fauteuil", rayon: "Salon", largeur: 80, profondeur: 82, hauteur: 82, coloris: tissus(), fabrique: e => siege(e, 1) },
        Modele { nom: "Table basse", rayon: "Salon", largeur: 110, profondeur: 60, hauteur: 38, coloris: bois(), fabrique: e => {
            e.bloc(0, e.h - 4, 0, e.l, 4, e.p, e.couleur, Matiere.Polie);
            e.bloc(0, 12, 0, e.l - 10, 2.5, e.p - 10, e.couleur.ton(0.9));
            e.pieds(e.h - 4, 5, 5, e.couleur.ton(0.8));
        } },
        Modele { nom: "Télévision", rayon: "Salon", largeur: 150, profondeur: 40, hauteur: 118, coloris: bois(), estContreUnMur: true, fabrique: e => {
            e.bloc(0, 6, 0, e.l, 38, e.p - 3, e.couleur.ton(0.95));
            e.facade(7, 43, 3, 1, e.couleur);
            e.bloc(0, 0, 0, e.l - 20, 6, e.p - 12, noir());
            e.bloc(0, 44, -4, 40, 2, 20, noir());
            e.bloc(0, 46, -6, 8, 8, 4, noir());
            e.bloc(0, 52, -5, e.l * 0.82, e.h - 52, 5, noir(), Matiere.Polie);
        } },
        Modele { nom: "Bibliothèque", rayon: "Salon", largeur: 100, profondeur: 30, hauteur: 200, coloris: bois(), estContreUnMur: true, fabrique: e => {
            for (let x in [-1, 1]) { e.bloc(x * (e.l / 2 - 1.5), 0, 0, 3, e.h, e.p, e.couleur); }
            e.bloc(0, 0, -e.p / 2 + 1, e.l - 6, e.h, 2, e.couleur.ton(0.9));
            let etages = max(2, round(e.h / 36));
            for (let i in 0..etages) { e.bloc(0, (e.h - 3) * i / etages, 0, e.l - 6, 3, e.p, e.couleur); }
            // Des livres, toujours les mêmes.
            let dos = [rgb(170, 62, 54), rgb(54, 88, 128), rgb(222, 206, 170), rgb(84, 122, 92), rgb(206, 156, 66), rgb(96, 70, 104)];
            for (let i in 0..<etages) {
                var x = -e.l / 2 + 6;
                var k = i * 5;
                let bas = (e.h - 3) * i / etages + 3;
                while (x < e.l / 2 - 10 && (k + i) % 11 != 9) {
                    let large = 3 + k * 7 % 4;
                    e.bloc(x + large / 2, bas, -2, large - 0.4, 20 + k * 5 % 8, 20, dos[k * 7 % dos.length]);
                    x += large;
                    k++;
                }
            }
        } },
        Modele { nom: "Tapis", rayon: "Salon", largeur: 230, profondeur: 160, hauteur: 1, coloris: tissus(), estFranchissable: true, fabrique: e => {
            e.bloc(0, 0, 0, e.l, 0.3, e.p, e.couleur);
            e.bloc(0, 0.3, 0, e.l - 24, 0.1, e.p - 24, e.couleur.ton(1.15));
        } },
        Modele { nom: "Lampadaire", rayon: "Salon", largeur: 40, profondeur: 40, hauteur: 165, coloris: tissus(), fabrique: e => {
            e.rond(0, 0, 0, 14, 2.5, noir(), Matiere.Metal);
            e.rond(0, 2, 0, 1.3, e.h - 26, noir(), Matiere.Metal);
            e.rond(0, e.h - 28, 0, e.l / 2, 28, rgb(255, 226, 176), Matiere.Lumiere);
        } },
        Modele { nom: "Plante", rayon: "Salon", largeur: 60, profondeur: 60, hauteur: 130, coloris: tissus(), fabrique: e => {
            e.rond(0, 0, 0, e.l * 0.28, e.h * 0.27, e.couleur, Matiere.Polie);
            e.rond(0, e.h * 0.26, 0, 1.6, e.h * 0.4, chene().ton(0.6), Matiere.Mate);
            for (let i in 0..<9) {
                let a = i * 2.4;
                let r = e.l * 0.3 * (0.35 + i % 3 * 0.3);
                e.boule(cos(a) * r, e.h * (0.48 + i % 4 * 0.09), sin(a) * r, e.l * (0.17 + i % 2 * 0.04), feuille().ton(0.85 + i % 5 * 0.09), Matiere.Mate);
            }
        } },
        Modele { nom: "Table", rayon: "Cuisine", largeur: 160, profondeur: 90, hauteur: 75, coloris: bois(), fabrique: e => {
            e.bloc(0, e.h - 4, 0, e.l, 4, e.p, e.couleur, Matiere.Polie);
            e.bloc(0, e.h - 12, 0, e.l - 16, 8, e.p - 16, e.couleur.ton(0.88));
            e.pieds(e.h - 4, 7, 7, e.couleur.ton(0.85));
        } },
        Modele { nom: "Chaise", rayon: "Cuisine", largeur: 45, profondeur: 48, hauteur: 88, coloris: bois(), fabrique: e => {
            e.bloc(0, 43, 0, e.l, 3.5, e.p, e.couleur);
            e.pieds(43, 3.5, 3, e.couleur.ton(0.85));
            for (let x in [-1, 1]) { e.bloc(x * (e.l / 2 - 2), 46, -e.p / 2 + 2, 3.5, e.h - 46, 3.5, e.couleur.ton(0.85)); }
            e.bloc(0, e.h - 26, -e.p / 2 + 2, e.l - 6, 24, 2, e.couleur);
        } },
        Modele { nom: "Plan de travail", rayon: "Cuisine", largeur: 120, profondeur: 60, hauteur: 90, coloris: bois(), estContreUnMur: true, fabrique: e => caisson(e, max(1, round(e.l / 60)), 1) },
        Modele { nom: "Tiroirs", rayon: "Cuisine", largeur: 60, profondeur: 60, hauteur: 90, coloris: bois(), estContreUnMur: true, fabrique: e => caisson(e, 1, 3) },
        Modele { nom: "Évier", rayon: "Cuisine", largeur: 80, profondeur: 60, hauteur: 90, coloris: bois(), estContreUnMur: true, fabrique: e => {
            caisson(e, 2, 1);
            e.bloc(0, e.h, 2, e.l - 22, 0.6, 42, acier(), Matiere.Metal);
            e.bloc(0, e.h + 0.6, 2, e.l - 30, 0.4, 34, acier().ton(0.5), Matiere.Metal);
            robinet(e, e.h, -e.p / 2 + 9);
        } },
        Modele { nom: "Cuisinière", rayon: "Cuisine", largeur: 60, profondeur: 60, hauteur: 90, coloris: blancs(), estContreUnMur: true, fabrique: e => {
            e.bloc(0, 0, -1, e.l, e.h - 2, e.p - 2, e.couleur);
            e.bloc(0, 18, e.p / 2 - 1, e.l - 10, 48, 2.4, noir(), Matiere.Polie);
            e.bloc(0, 69, e.p / 2 + 1.6, e.l - 14, 2, 2, acier(), Matiere.Metal);
            e.bloc(0, e.h - 2, 0, e.l, 2, e.p, noir(), Matiere.Polie);
            for (let x in [-1, 1]) { for (let z in [-1, 1]) { e.rond(x * e.l * 0.23, e.h, z * e.p * 0.23, 8 + (x + z) * 1.5, 0.4, pierre(), Matiere.Mate); } }
        } },
        Modele { nom: "Réfrigérateur", rayon: "Cuisine", largeur: 60, profondeur: 65, hauteur: 185, coloris: blancs(), estContreUnMur: true, fabrique: e => {
            e.bloc(0, 2, -2, e.l, e.h - 2, e.p - 4, e.couleur.ton(0.95), Matiere.Polie);
            for (let porte in [[3, e.h * 0.33], [e.h * 0.34, e.h * 0.655]]) {
                e.bloc(0, porte[0], e.p / 2 - 2, e.l - 1, porte[1], 4, e.couleur, Matiere.Polie);
                e.bloc(-e.l / 2 + 5, porte[0] + porte[1] * 0.4, e.p / 2 + 1.5, 2, 28, 3, acier(), Matiere.Metal);
            }
        } },
        Modele { nom: "Placard haut", rayon: "Cuisine", largeur: 120, profondeur: 35, hauteur: 215, coloris: bois(), estContreUnMur: true, estFranchissable: true, fabrique: e => {
            e.bloc(0, 145, -1, e.l, e.h - 145, e.p - 2, e.couleur.ton(0.94));
            e.facade(146, e.h - 1, max(1, round(e.l / 60)), 1, e.couleur);
        } },
        Modele { nom: "Lit double", rayon: "Chambre", largeur: 160, profondeur: 206, hauteur: 95, coloris: tissus(), estContreUnMur: true, fabrique: e => lit(e, 2) },
        Modele { nom: "Lit simple", rayon: "Chambre", largeur: 90, profondeur: 206, hauteur: 85, coloris: tissus(), estContreUnMur: true, fabrique: e => lit(e, 1) },
        Modele { nom: "Armoire", rayon: "Chambre", largeur: 150, profondeur: 60, hauteur: 210, coloris: bois(), estContreUnMur: true, fabrique: e => {
            e.bloc(0, 0, -1, e.l, e.h, e.p - 2, e.couleur.ton(0.92));
            e.facade(5, e.h - 3, max(2, round(e.l / 50)), 1, e.couleur);
        } },
        Modele { nom: "Commode", rayon: "Chambre", largeur: 100, profondeur: 48, hauteur: 82, coloris: bois(), estContreUnMur: true, fabrique: e => {
            e.pieds(12, 4, 5, e.couleur.ton(0.75));
            e.bloc(0, 12, -1, e.l, e.h - 12, e.p - 2, e.couleur.ton(0.94));
            e.facade(13, e.h - 3, 1, 3, e.couleur);
        } },
        Modele { nom: "Table de nuit", rayon: "Chambre", largeur: 45, profondeur: 40, hauteur: 50, coloris: bois(), estContreUnMur: true, fabrique: e => {
            e.pieds(14, 3.5, 4, e.couleur.ton(0.75));
            e.bloc(0, 14, -1, e.l, e.h - 14, e.p - 2, e.couleur.ton(0.94));
            e.facade(15, e.h - 2, 1, 1, e.couleur);
            e.rond(0, e.h, -4, 5, 2, noir(), Matiere.Metal);
            e.rond(0, e.h + 2, -4, 1, 14, noir(), Matiere.Metal);
            e.rond(0, e.h + 14, -4, 10, 15, rgb(255, 226, 176), Matiere.Lumiere);
        } },
        Modele { nom: "Bureau", rayon: "Chambre", largeur: 130, profondeur: 65, hauteur: 75, coloris: bois(), estContreUnMur: true, fabrique: e => {
            e.bloc(0, e.h - 3, 0, e.l, 3, e.p, e.couleur, Matiere.Polie);
            e.pieds(e.h - 3, 4, 4, noir());
            e.bloc(-6, e.h, -e.p / 2 + 16, 22, 1.5, 16, acier(), Matiere.Metal);
            e.bloc(-6, e.h + 1, -e.p / 2 + 13, 4, 14, 2, acier(), Matiere.Metal);
            e.bloc(-6, e.h + 12, -e.p / 2 + 15, 58, 34, 2.5, noir(), Matiere.Polie);
            e.bloc(-6, e.h, 6, 42, 1.5, 13, blanc());
        } },
        Modele { nom: "Douche", rayon: "Bains", largeur: 90, profondeur: 90, hauteur: 205, coloris: blancs(), estContreUnMur: true, fabrique: e => {
            e.bloc(0, 0, 0, e.l, 5, e.p, e.couleur, Matiere.Polie);
            e.bloc(e.l / 2 - 1, 5, 0, 1, e.h - 10, e.p, eau(), Matiere.Verre);
            e.bloc(-e.l * 0.2, 5, e.p / 2 - 1, e.l * 0.6, e.h - 10, 1, eau(), Matiere.Verre);
            e.rond(0, 95, -e.p / 2 + 5, 1.2, e.h - 100, acier(), Matiere.Metal);
            e.bloc(0, e.h - 6, -e.p / 2 + 18, 2, 2, 28, acier(), Matiere.Metal);
            e.rond(0, e.h - 9, -e.p / 2 + 32, 11, 1.5, acier(), Matiere.Metal);
        } },
        Modele { nom: "Baignoire", rayon: "Bains", largeur: 170, profondeur: 75, hauteur: 58, coloris: blancs(), estContreUnMur: true, fabrique: e => {
            e.bloc(0, 0, 0, e.l - 8, 12, e.p - 8, e.couleur, Matiere.Polie);
            for (let x in [-1, 1]) { e.bloc(x * (e.l / 2 - 4), 0, 0, 8, e.h, e.p, e.couleur, Matiere.Polie); }
            for (let z in [-1, 1]) { e.bloc(0, 0, z * (e.p / 2 - 4), e.l - 16, e.h, 8, e.couleur, Matiere.Polie); }
            e.bloc(0, 12, 0, e.l - 16, e.h * 0.5, e.p - 16, eau(), Matiere.Polie);
            robinet(e, e.h, -e.p / 2 + 4);
        } },
        Modele { nom: "Lavabo", rayon: "Bains", largeur: 70, profondeur: 48, hauteur: 195, coloris: bois(), estContreUnMur: true, fabrique: e => {
            e.bloc(0, 40, -1, e.l, 40, e.p - 4, e.couleur.ton(0.94));
            e.facade(41, 79, 2, 1, e.couleur);
            e.bloc(0, 80, 0, e.l + 1, 7, e.p, blanc(), Matiere.Polie);
            e.bloc(0, 87, 3, e.l - 18, 0.3, e.p - 20, eau(), Matiere.Polie);
            robinet(e, 87, -e.p / 2 + 6);
            e.bloc(0, 115, -e.p / 2 + 1.5, e.l - 6, e.h - 115, 2, rgb(236, 240, 242), Matiere.Miroir);
        } },
        Modele { nom: "WC", rayon: "Bains", largeur: 38, profondeur: 66, hauteur: 80, coloris: blancs(), estContreUnMur: true, fabrique: e => {
            e.bloc(0, 38, -e.p / 2 + 9, e.l, e.h - 38, 18, e.couleur, Matiere.Polie);
            e.bloc(0, 0, -4, e.l * 0.6, 38, e.p - 26, e.couleur, Matiere.Polie);
            e.rond(0, 26, 9, e.l * 0.48, 13, e.couleur, Matiere.Polie);
            e.rond(0, 39, 9, e.l * 0.5, 2.5, e.couleur.ton(0.95), Matiere.Polie);
        } },
        Modele { nom: "Lave-linge", rayon: "Bains", largeur: 60, profondeur: 60, hauteur: 85, coloris: blancs(), estContreUnMur: true, fabrique: e => {
            e.bloc(0, 0, 0, e.l, e.h, e.p, e.couleur, Matiere.Polie);
            e.bloc(0, e.h * 0.24, e.p / 2, e.l * 0.62, e.l * 0.62, 1.6, acier(), Matiere.Metal);
            e.bloc(0, e.h * 0.24 + 4, e.p / 2 + 1, e.l * 0.62 - 8, e.l * 0.62 - 8, 1.6, noir(), Matiere.Polie);
            e.bloc(0, e.h - 13, e.p / 2, e.l - 4, 10, 1, pierre());
        } }
    ];
}

// Les mêmes, retrouvés par leur nom, et les blocs de ceux que l'on a déjà fabriqués.
class Magasin {
    let modeles: Modele[] = catalogue();
    private let faits: Bloc[][string] = [];

    method(Modele?) modele(nom: string) { return modeles.find(m => m.nom == nom); }

    // De quoi est fait ce meuble, à sa taille et de sa couleur. Aucun bloc si son nom n'est pas au catalogue.
    method(Bloc[]) blocs(m: Meuble) {
        let cle = "${m.sorte} ${m.largeur} ${m.profondeur} ${m.hauteur} ${m.couleur}";
        if (let deja = faits[cle]) { return deja; }
        let modele = modele(m.sorte) ?? return [];
        let c = modele.coloris[max(0, min(m.couleur, modele.coloris.length - 1))].couleur;
        let e = Etabli { l: m.largeur, p: m.profondeur, h: m.hauteur, couleur: c };
        modele.fabrique(e);
        faits[cle] = e.blocs;
        return e.blocs;
    }
}
