//! so_taches.gp:16:40 Cette tâche n'a pas reçu ce « FILE ».
extern "libc.so.6" or "msvcrt.dll" {
    class FILE;
    method(FILE) fopen(chemin: string, mode: string);
    method(int32) feof(f: FILE);
    method(int32) fclose(f: FILE);
}

class Fichier {
    private let f: FILE;
    constructor(chemin: string) { f = fopen(chemin, "r"); }
    method(FILE) donne() { return f; }
    destructor() { fclose(f); }
}

method(bool) fini(f: Fichier) { return feof(f.donne()) != 0; }

method main() {
    let f = Fichier(if (getEnv("OS") == "Windows_NT") "NUL" else "/dev/null");
    println(fini(f));
    start(() => { println("rien"); }).wait();
    start(() => fini(f)).wait();
}
