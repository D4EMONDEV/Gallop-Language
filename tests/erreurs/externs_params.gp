// Ce qu'une fonction du C ne peut ni recevoir, ni renvoyer.
extern "stdio.h" {
    class FILE;
    struct Point { x: double; nom: string; }
    let NOMBRE: int;
    method(FILE) ouvre(chemin: string, n: int);
    method ferme(f: FILE);
    method tous(t: FILE[]); //! « FILE[] » ne passe pas en C : le C peut y mettre une adresse nulle. Solution : écris « FILE?[] ».
    method liste(t: Joueur[], u: string[], v: int[][], w: int[3], x: int[string], y: Joueur, z: Forme); //! « Joueur[] » ne passe pas en C : seul un tableau de nombres, de « bool », de « char », d'objets du C ou de struct du C a la même forme en C. | « string[] » ne passe pas en C : seul un tableau de nombres, de « bool », de « char », d'objets du C ou de struct du C a la même forme en C. | « int[][] » ne passe pas en C : seul un tableau de nombres, de « bool », de « char », d'objets du C ou de struct du C a la même forme en C. | « int[3] » ne passe pas en C : le C reçoit l'adresse des éléments. Solution : écris « int[] ». | « int[string] » ne passe pas en C : ce type n'existe que dans Gallop. | « Joueur » ne passe pas en C : ce type n'existe que dans Gallop. | « Forme » ne passe pas en C : ce type n'existe que dans Gallop.
    method(int[]) donne(); //! « int[] » ne passe pas en C : le C ne dit pas combien un tableau a d'éléments. Solution : donne-lui plutôt un tableau à remplir.
    method(int?) peut(n: int?, s: Joueur?); //! « int? » ne passe pas en C : seuls un texte, un objet du C, une struct du C ou une fonction peuvent y être null. | « int? » ne passe pas en C : seuls un texte, un objet du C, une struct du C ou une fonction peuvent y être null. | « Joueur? » ne passe pas en C : ce type n'existe que dans Gallop.
    method((int) => int) fonction(); //! « (int) => int » ne passe pas en C : une fonction ne peut qu'être donnée au C, comme argument.
    method rappel(f: (int, Joueur) => void, g: (int) => string, h: (int[]) => void, i: (int) => Point); //! « (int, Joueur) => void » ne passe pas en C : pour son paramètre « Joueur », ce type n'existe que dans Gallop. | « (int) => string » ne passe pas en C : pour son résultat « string », le C ne saurait pas quand libérer ce texte. | « (int[]) => void » ne passe pas en C : pour son paramètre « int[] », le C ne dit pas combien un tableau a d'éléments. Solution : donne-lui plutôt un tableau à remplir. | « (int) => Point » ne passe pas en C : pour son résultat « Point », cette struct contient un texte, que le C ne saurait pas quand libérer.
}

enum Forme { Rond, Carre }
class Boite<T> { let x: T; }
class Joueur { let nom: string; }

method main() { }
