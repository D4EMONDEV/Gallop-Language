method main(args: string[]) {
    let r = args.length..3;
    println(r[args.length + 4]); //! suite_indice.gp:3:13 La place 4 n'existe pas : cette suite a 4 valeurs, et la dernière place est 3.
}
