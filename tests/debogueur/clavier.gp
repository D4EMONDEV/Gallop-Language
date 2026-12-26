method main() {
    let nom = readLine();                       // lire
    println("bonjour ${nom ?? "personne"}");
    var tours = 0;
    while (readLine() != "stop") { tours++; }
    println(tours);                             // stop
}
