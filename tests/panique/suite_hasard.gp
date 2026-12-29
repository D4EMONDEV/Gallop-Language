method main(args: string[]) {
    let r = args.length + 1..0;
    println(random(r)); //! suite_hasard.gp:3:13 « random » n'a rien à tirer dans une suite vide.
}
