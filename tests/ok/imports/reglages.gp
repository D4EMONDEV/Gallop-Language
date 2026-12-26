import constantes;  // chacun utilise les constantes de l'autre

public let LARGEUR = HAUTEUR * 2;
let TOUCHES: char[MARGE] = ['h', 'b'];
private let MARGE = 2;
private let CACHE = "caché";
let SAISONS: Saison[4] = [Saison.Hiver, Saison.Printemps, Saison.Ete, Saison.Automne];

enum Saison { Hiver, Printemps, Ete, Automne }

private method(int) SURFACE() { return 0; }     // constantes.gp ne la voit pas
method(int) marge() { return MARGE; }
method(string) titreCache() { return CACHE; }
