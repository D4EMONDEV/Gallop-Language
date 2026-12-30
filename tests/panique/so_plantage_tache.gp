// Une bibliothèque s'arrête d'elle-même, dans une tâche.
//! so_plantage_tache.gp:6:40 « abort » a arrêté le programme.
extern "libc.so.6" { method abort(); }

method main() {
    let t = start(() => { sleep(0.01); abort(); });
    println("affiché avant");
    t.wait();
}
