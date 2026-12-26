struct Boucle { suite: Boucle[2]; } //! la struct « Boucle » se contient elle-même
struct Gros { a: int[10000]; b: int[10000]; } //! la struct « Gros » est trop grande
struct Large { a: int[10000]; }
struct Peut { a: Large?; b: Large?; } //! la struct « Peut » est trop grande
struct Bloc { a: int[1000]; }
class Mur { var blocs: Bloc[17] = [Bloc { a: [0; 1000] }; 17]; } //! « Bloc[17] » est trop grand : un tableau de taille fixe contient au plus 16384 valeurs
class Damier { var cases: int[200][200]; } //! « int[200][200] » est trop grand
method(int[20000]?) enorme() { return null; } //! « int[20000] » est trop grand
method absent(t: Absent[3]) {} //! type inconnu « Absent »
method rien(t: void[3]) {} //! « void » n'est valide que comme type de retour

method main() {
    let n = 3;
    let a: int[n] = [0; 3]; //! « n » n'est ni un type, ni une constante ; la taille d'un tableau est un nombre, ou un « let » écrit en dehors des méthodes
    let b = [0; -1]; //! la taille d'un tableau ne peut pas être négative
    let c = [0; "a"]; //! taille du tableau : « int » attendu
    let d = [null; 3]; //! impossible de deviner le type des éléments de « d »
    let e = [println(); 3]; //! cet appel ne renvoie aucune valeur
    let f: int[20000] = [0; 20000]; //! « int[20000] » est trop grand
    let g: int[16384] = [0; 16384];
    let h = g.map(x => Bloc { a: [0; 1000] }); //! « Bloc[16384] » est trop grand
    let i: int = [0; 3]; //! variable « i » : « int » attendu, « int[] » reçu
    let j: int[string] = [0; 3]; //! « int[string] » attendu, « int[] » reçu
}
