method(int) fib(n: int) {
    if (n < 2) { return n; }
    return fib(n - 1) + fib(n - 2);
}

method(int) infini() {
    var i = 0;
    while (true) {
        i++;
        if (i > 10) { return i; }
    }
}

method(string) signe(n: int) {
    if (n > 0) {
        return "positif";
    } else if (n < 0) {
        return "negatif";
    } else {
        return "nul";
    }
}

method(bool) pair(n: int) { if (n == 0) { return true; } return impair(n - 1); }
method(bool) impair(n: int) { if (n == 0) { return false; } return pair(n - 1); }

method(int) main() {
    println("${fib(20)} ${infini()} ${signe(5)} ${signe(-5)} ${signe(0)} ${pair(10)}");
    for (var i = 0; i < 3; i++) {
        for (var j = 0; j < 3; j++) {
            if (j == 1) { continue; }
            if (i == 2) { break; }
            printf("${i}${j} ");
        }
    }
    println();
    var n = 0;
    for (;;) { n++; if (n == 5) { break; } }
    while (n < 100) { n *= 2; if (n % 3 == 0) { continue; } }
    println("${n}");
    { let n = "masquée dans un bloc"; println(n); }
    // Des noms qui sont des mots-clés ou des macros en C.
    let register = 1; let NULL = 2; let main = 3; let int64_t = 4; let self = 5; let t1 = 6;
    println("${register}${NULL}${main}${int64_t}${self}${t1}");
    return 0;
}
