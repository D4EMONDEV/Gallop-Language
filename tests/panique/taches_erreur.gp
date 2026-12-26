//! taches_erreur.gp:7, dans une tâche :
// Une erreur que personne n'attend ne doit pas passer inaperçue.
exception Panne { quoi: string; }

method main() {
    start(() => {
        throw Panne { quoi: "plus de papier" };
    });
    sleep(60);
}
