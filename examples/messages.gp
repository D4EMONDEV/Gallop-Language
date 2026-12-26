// Lit des messages précédés de leur taille, comme s'en envoient beaucoup de programmes. Elle se compte en octets, et
// « é » en occupe deux :
//   printf '4\nZoé8\nBonjour!3\nFin' | gallop run examples/messages.gp

// Le message suivant ; null s'il n'y en a plus, ou s'il est coupé.
method(string?) nextMessage() {
    return if (let size = readLine()?.trim().toInt() && size >= 0) readInput(size) else null;
}

method main() {
    var count = 0;
    while (let message = nextMessage()) {
        count++;
        println("${count}. ${message} (${message.length} caractères)");
    }
    println(if (count == 0) "aucun message" else "fini");
}
