method main(args: string[]) {
    let r = args.length..3;
    println(r[args.length + 4]); //! indice 4 hors limites (longueur 4)
}
