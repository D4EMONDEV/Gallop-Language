// Une bibliothèque s'arrête dans une tâche, d'une faute qu'aucune d'elles ne rattrape.
//! dll_plantage.gp:5:0 « RaiseException » a arrêté le programme.
extern "kernel32.dll" { method RaiseException(code: uint32, flags: uint32, count: uint32, more: int64); }
method main() {
    let t = start(() => { sleep(0.01); RaiseException(0xE0000001, 0, 0, 0); });
    println("affiché avant");
    t.wait();
}
