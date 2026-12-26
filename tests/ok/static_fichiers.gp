// Les membres « static » entre plusieurs fichiers. À la fin, ceux du fichier principal disparaissent d'abord, puis ceux des
// fichiers qu'il importe.
import static_fichiers.banque;
import static_fichiers.trace;

let LIMITE = Banque.PLAFOND / 2;

class Ici { static var trace: Trace? = null; }

method main() {
    let a: int[Banque.TAILLE] = [1; Banque.TAILLE];
    println("${a.length} ${LIMITE} ${Banque.solde}");
    Banque.verse(30);
    Banque.solde += 5;
    println("${Banque.solde} ${Banque.nom()} ${total(2)}");
    Banque.trace = Trace("banque");
    Ici.trace = Trace("ici");
    Trace.derniere = Trace("trace");
    println(match (1000) { Banque.PLAFOND => "plafond"; else => "autre"; });
}
