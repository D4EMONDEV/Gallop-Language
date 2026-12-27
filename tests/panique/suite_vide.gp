method main(args: string[]) {
    let r = args.length + 1..0;
    println(r.length);
    println(r.last()); //! « last » sur une suite vide
}
