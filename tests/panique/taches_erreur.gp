//! taches_erreur.gp:7:9 Personne n'attrape cette erreur, lancée dans une tâche : Panne { quoi: "plus de papier" }
// Une erreur que personne n'attend ne doit pas passer inaperçue.
exception Panne { quoi: string; }

method main() {
    start(() => {
        throw Panne { quoi: "plus de papier" };
    });
    sleep(60);
}
