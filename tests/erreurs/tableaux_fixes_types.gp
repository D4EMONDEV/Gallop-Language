struct Boucle { suite: Boucle[2]; } //! La struct « Boucle » se contient elle-même. Pourquoi : sa taille serait infinie. Solution : utilise une classe.
struct Gros { a: int[10000]; b: int[10000]; } //! La struct « Gros » est trop grande : ses champs contiennent au plus 16384 valeurs en tout. Solution : utilise un tableau extensible.
struct Large { a: int[10000]; }
struct Peut { a: Large?; b: Large?; } //! La struct « Peut » est trop grande : ses champs contiennent au plus 16384 valeurs en tout. Solution : utilise un tableau extensible.
struct Bloc { a: int[1000]; }
class Mur { var blocs: Bloc[17] = [Bloc { a: [0; 1000] }; 17]; } //! « Bloc[17] » est trop grand : un tableau de taille fixe contient au plus 16384 valeurs. Solution : utilise un tableau extensible, écrit avec « [] ».
class Damier { var cases: int[200][200]; } //! « int[200][200] » est trop grand : un tableau de taille fixe contient au plus 16384 valeurs. Solution : utilise un tableau extensible, écrit avec « [] ».
method(int[20000]?) enorme() { return null; } //! « int[20000] » est trop grand : un tableau de taille fixe contient au plus 16384 valeurs. Solution : utilise un tableau extensible, écrit avec « [] ».
method absent(t: Absent[3]) {} //! Je ne connais pas le type « Absent ».
method rien(t: void[3]) {} //! « void » ne sert que comme type de retour d'une méthode.

method main() {
    let n = 3;
    let a: int[n] = [0; 3]; //! « n » n'est ni un type, ni une constante. Solution : la taille d'un tableau est un nombre, ou un « let » écrit en dehors des méthodes.
    let b = [0; -1]; //! La taille d'un tableau ne peut pas être négative.
    let c = [0; "a"]; //! Pour la taille du tableau, j'attendais un « int », et tu donnes un « string ».
    let d = [null; 3]; //! Je n'arrive pas à deviner le type des éléments de « d ». Solution : écris-le, « d: type[] = ... », ou « type[clé] » pour un dictionnaire.
    let e = [println(); 3]; //! Cet appel ne renvoie aucune valeur.
    let f: int[20000] = [0; 20000]; //! « int[20000] » est trop grand : un tableau de taille fixe contient au plus 16384 valeurs. Solution : utilise un tableau extensible, écrit avec « [] ».
    let g: int[16384] = [0; 16384];
    let h = g.map(x => Bloc { a: [0; 1000] }); //! « Bloc[16384] » est trop grand : un tableau de taille fixe contient au plus 16384 valeurs. Solution : utilise un tableau extensible, écrit avec « [] ».
    let i: int = [0; 3]; //! Pour la variable « i », j'attendais un « int », et tu donnes un « int[] ».
    let j: int[string] = [0; 3]; //! Pour la variable « j », j'attendais un « int[string] », et tu donnes un « int[] ».
}
