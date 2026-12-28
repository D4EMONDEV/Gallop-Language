// Lire un fichier d'un million et demi de lignes « cheval42;1234;fin », et en découper chacune. Son chemin est donné au programme.
method main(args: string[]) {
    var total = 0;
    var longs = 0;
    for (let ligne in readLines(args[0])!) {
        let bouts = ligne.split(';');
        total += bouts[1].toInt()!;
        if (bouts[0].length > 8) { longs++; }
    }
    println("${total} ${longs}");
}
