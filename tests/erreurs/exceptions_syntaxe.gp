exception Panne { let code: int; } //! un champ d'exception s'écrit « nom: type; », sans « let »
exception { } //! nom d'exception attendu
exception Autre implements Truc { } //! seule une classe peut implémenter une interface
private exception Cachee { private code: int = 1; method(int) deux() { return code * 2; } }
exception Panne2 { constructor() { } } //! une exception n'a pas de constructeur ; elle se crée avec Panne2 { champ: valeur }
exception Panne3 { destructor() { } } //! une exception n'a pas de destructeur : elle est copiée, et chaque copie le lancerait ; utilisez une classe
exception Panne4 { static var n: int = 0; }
method f() {
    throw; //! « throw » attend l'erreur à lancer ; pour relancer celle que l'on vient d'attraper : throw e;
    let x = throw Panne { }; //! « throw » ne donne pas de valeur : il s'écrit seul, ou après « ?? », pour s'en aller si une valeur est null
    catch (e) { } //! « catch » suit toujours un « try { ... } »
    finally { }
    try { } //! « try » attend une suite : try { ... } catch (e) { ... }, ou try { ... } finally { ... }
    try { } catch { } //! donnez un nom à l'erreur attrapée : catch (e) { ... }
    try { } catch e { } //! « ( » attendu après « catch » : catch (e) { ... }
    try { } catch (Panne e) { } //! le type se place après le nom : catch (e: Panne)
    try { } catch () { } //! nom attendu pour l'erreur attrapée : catch (e) { ... }
    try { } finally { } catch (e) { } //! « finally » s'écrit une seule fois, après tous les « catch »
    try { } finally { } finally { } //! « finally » s'écrit une seule fois, après tous les « catch »
    try println("a"); //! « { » attendu pour ouvrir le bloc
    let t = x ?? throw; //! « throw » attend l'erreur à lancer ; pour relancer celle que l'on vient d'attraper : throw e;
    let try = 1; //! « try » est un mot-clé et ne peut pas servir de nom
}
method main() { }
