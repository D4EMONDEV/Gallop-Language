// Ce que l'on ne peut pas faire d'une erreur attrapée.
exception Panne { code: int; nom: string? = null; }
exception Autre { }
exception Pas<T> { valeur: T; }
struct Point { x: int; }
class Boite { let n: int; }
enum Sens { Nord }

method utiliser() {
    try { println("a"); } catch (e: Panne) { e = Panne { code: 1 }; e.code = 2; } //! Tu ne peux pas changer l'erreur attrapée « e ». Solution : copie-la dans une « var ». | Tu ne peux pas changer l'erreur attrapée « e ». Solution : copie-la dans une « var ».
    try { println("a"); } catch (e) { println(e.code); e.afficher(); if (e == e) { } } //! Cette erreur peut être de n'importe quel type. Solution : pour lire « code », attrape d'abord celui qui convient, « catch (e: Type) ». | Cette erreur peut être de n'importe quel type. Solution : pour appeler « afficher », attrape d'abord celui qui convient, « catch (e: Type) ». | « == » ne s'applique pas à un « exception » et un « exception ».
    try { println("a"); } catch (e) { let t: string = e; let u = e + 1; match (e) { else => {} } } //! Pour la variable « t », j'attendais un « string », et tu donnes un « exception ». Solution : utilise « string(...) » ou « "${...}" ». | « + » ne s'applique pas à un « exception » et un « int ». | « match » ne distingue pas les erreurs. Solution : écris un « catch » par type, « catch (e: Type) { ... } ».
    try { println("a"); } catch (e: Panne) { println(e.nom.length); println(e.rien); } //! Cette valeur, de type « string? », est peut-être null. Solution : teste-la en la nommant, « if (let x = ...) », ou utilise « ?. », « ?? » ou « ! ». | « Panne » n'a pas de champ « rien ».
    println(e); //! Je ne connais pas le nom « e ».
}

method main() { }
