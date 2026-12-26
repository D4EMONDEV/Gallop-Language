method profond(n: int, reste: int[]) {
    if (n == 0) {
        println(reste[3]);                      // faute
    }
    profond(n - 1, reste);
}
method sansFin(n: int) {
    sansFin(n + 1);                             // sans fin
    println(n);
}
method main(args: string[]) {
    println("avant");
    if (args.length > 0) { sansFin(1); } else { profond(3, [1, 2]); }
}
