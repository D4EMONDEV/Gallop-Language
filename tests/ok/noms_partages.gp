// Une classe a sa propre méthode start, min ou open : celle de Gallop reste là pour un autre nombre d'arguments.
method travaille() { println("au travail"); }

class Moteur {
    var tours: int = 0;
    method start() { tours++; }
    method(int) min() { return 3; }
    method(int) calcul() { return min(4, 5) + min(); }
    method lance() {
        let t = start(() => 6 * 7);
        start();
        start(travaille).wait();
        println("${t.wait()} ${tours} ${calcul()}");
    }
}
class Fusee extends Moteur { method part() { start(); println("${start(() => 5).wait()} ${tours}"); } }
class Voiture { method start(vitesse: int) { println(vitesse); } method roule() { start(30); } }

method main() {
    Moteur { }.lance();
    Fusee { }.part();
    Voiture { }.roule();
}
