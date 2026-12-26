// Ce que l'on ne peut pas faire d'une erreur attrapée.
exception Panne { code: int; nom: string? = null; }
exception Autre { }
exception Pas<T> { valeur: T; }
struct Point { x: int; }
class Boite { let n: int; }
enum Sens { Nord }

method utiliser() {
    try { println("a"); } catch (e: Panne) { e = Panne { code: 1 }; e.code = 2; } //! l'erreur attrapée « e » n'est pas modifiable ; copiez-la dans une « var » | l'erreur attrapée « e » n'est pas modifiable ; copiez-la dans une « var »
    try { println("a"); } catch (e) { println(e.code); e.afficher(); if (e == e) { } } //! cette erreur peut être de n'importe quel type ; pour lire « code », attrapez d'abord celui qui convient : catch (e: Type) | cette erreur peut être de n'importe quel type ; pour appeler « afficher », attrapez d'abord celui qui convient : catch (e: Type) | « == » ne s'applique pas à « exception » et « exception »
    try { println("a"); } catch (e) { let t: string = e; let u = e + 1; match (e) { else => {} } } //! variable « t » : « string » attendu, « exception » reçu ; utilisez string(...) ou "${...}" | « + » ne s'applique pas à « exception » et « int » | « match » ne distingue pas les erreurs ; écrivez un « catch » par type : catch (e: Type) { ... }
    try { println("a"); } catch (e: Panne) { println(e.nom.length); println(e.rien); } //! cette valeur de type « string? » peut être null ; testez-la en la nommant, if (let x = ...), ou utilisez « ?. », « ?? » ou « ! » | « Panne » n'a pas de champ « rien »
    println(e); //! nom inconnu « e »
}

method main() { }
