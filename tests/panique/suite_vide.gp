method main(args: string[]) {
    let r = args.length + 1..0;
    println(r.length);
    println(r.last()); //! suite_vide.gp:4:13 Une suite vide n'a pas de dernière valeur.
}
