// lastIndexOf : la dernière place d'un texte, ou d'une valeur dans un tableau.
struct Point { x: int; y: int; }
enum Sens { Haut, Bas }

method main() {
    let chemin = "photos/2026/mer.jpg";
    println("${chemin.lastIndexOf('/')!} ${chemin.lastIndexOf("/")!} ${chemin.lastIndexOf('\\') == null}");
    println("été d'été à été".lastIndexOf("été") ?? -1);
    println("${"aaaa".lastIndexOf("aa")!} ${"aaaa".indexOf("aa")!} ${"a".lastIndexOf("aa") == null} ${"".lastIndexOf("a") == null}");
    println("${"été".lastIndexOf("")!} ${"".lastIndexOf("")!} ${"abc".lastIndexOf("abc")!}");
    if (let i = chemin.lastIndexOf('.')) { println(chemin.substring(i)); }

    let t = [3, 1, 3, 2];
    println("${t.lastIndexOf(3)!} ${t.indexOf(3)!} ${t.lastIndexOf(9) == null}");
    println("${["a", "b", "a" + ""].lastIndexOf("a")!} ${[Point { x: 1, y: 2 }, Point { x: 1, y: 2 }].lastIndexOf(Point { x: 1, y: 2 })!}");
    println("${[Sens.Haut, Sens.Bas, Sens.Haut, Sens.Bas].lastIndexOf(Sens.Haut)!} ${[1.5, 2.5, 1.5].lastIndexOf(1.5)!}");
    let vide: int[] = [];
    let fixe: int[4] = [7, 8, 7, 8];
    println("${vide.lastIndexOf(1) == null} ${fixe.lastIndexOf(7)!} ${"Zoé".toBytes().lastIndexOf(0xC3)!} ${(0..9 by 3).lastIndexOf(6)!}");
}
