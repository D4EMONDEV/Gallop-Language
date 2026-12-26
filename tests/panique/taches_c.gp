//! taches_c.gp:13 : cette tâche n'a pas reçu ce « FILE » : ce qui vient du C reste à la tâche qui l'a créé
// Un objet du C, dans une classe que l'on recopie. Le destructeur de la copie n'y touche pas.
extern "stdio.h" {
    class FILE;
    method(FILE) fopen(chemin: string, mode: string);
    method(int) feof(f: FILE);
    method(int) fclose(f: FILE);
}

class Fichier {
    private let f: FILE;
    constructor(chemin: string) { f = fopen(chemin, "r"); }
    method(bool) estFini() { return feof(f) != 0; }
    destructor() { fclose(f); }
}

method main() {
    let f = Fichier("/dev/null");
    println(f.estFini());
    start(() => { println("rien : ${f == f}"); }).wait();
    start(() => f.estFini()).wait();
}
