// La seule erreur du programme est lancée par une fonction créée à l'abri d'un « catch », mais appelée ailleurs.
exception Vide { }

method main() {
    var plusTard = () => println("jamais");
    try { plusTard = () => { throw Vide { }; }; } catch (e) { println("jamais"); }
    try {
        plusTard();
        println("jamais");
    } catch (e) { println("attrapée : ${e}"); }
}
