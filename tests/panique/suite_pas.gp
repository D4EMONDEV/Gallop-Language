method main(args: string[]) {
    let r = 0..5 by args.length; //! suite_pas.gp:2:21 Le pas d'une suite ne peut pas être 0.
    println(r);
}
