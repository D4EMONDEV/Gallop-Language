//! taches_principal.gp:7 :
// Une erreur du programme principal l'arrête aussitôt, sans attendre ses tâches.
exception Panne { }

method main() {
    let t = start(() => { sleep(60); });
    throw Panne { };
}
