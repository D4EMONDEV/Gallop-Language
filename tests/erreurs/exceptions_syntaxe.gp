exception Panne { let code: int; } //! Un champ d'exception s'écrit sans « let ». Solution : écris « nom: type; ».
exception { } //! Il manque le nom de l'exception.
exception Autre implements Truc { } //! Seule une classe peut implémenter une interface.
private exception Cachee { private code: int = 1; method(int) deux() { return code * 2; } }
exception Panne2 { constructor() { } } //! Une exception n'a pas de constructeur. Solution : pour la créer, écris « Panne2 { champ: valeur } ».
exception Panne3 { destructor() { } } //! Une exception n'a pas de destructeur. Pourquoi : elle est copiée, et chaque copie le lancerait. Solution : utilise une classe.
exception Panne4 { static var n: int = 0; }
method f() {
    throw; //! « throw » attend l'erreur à lancer. Solution : pour relancer celle que tu viens d'attraper, écris « throw e; ».
    let x = throw Panne { }; //! « throw » ne donne pas de valeur. Solution : écris-le seul, ou après « ?? » pour t'en aller si une valeur est null.
    catch (e) { } //! Il n'y a pas de « try » avant ce « catch ». Solution : écris d'abord « try { ... } ».
    finally { }
    try { } //! Ce « try » n'a pas de suite. Solution : ajoute « catch (e) { ... } » ou « finally { ... } » après lui.
    try { } catch { } //! Il manque un nom pour l'erreur attrapée. Solution : écris « catch (e) { ... } ».
    try { } catch e { } //! Il manque « ( » après « catch ». Solution : écris « catch (e) { ... } ».
    try { } catch (Panne e) { } //! Le type se place après le nom. Solution : écris « catch (e: Panne) ».
    try { } catch () { } //! Il manque un nom pour l'erreur attrapée. Solution : écris « catch (e) { ... } ».
    try { } finally { } catch (e) { } //! « finally » s'écrit une seule fois, après tous les « catch ».
    try { } finally { } finally { } //! « finally » s'écrit une seule fois, après tous les « catch ».
    try println("a"); //! Il manque « { » pour ouvrir le bloc.
    let t = x ?? throw; //! « throw » attend l'erreur à lancer. Solution : pour relancer celle que tu viens d'attraper, écris « throw e; ».
    let try = 1; //! « try » est un mot de Gallop : il ne peut pas servir de nom. Solution : choisis un autre nom.
}
method main() { }
