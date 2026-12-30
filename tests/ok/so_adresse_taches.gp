// Plusieurs tâches cherchent les mêmes fonctions au même moment.
extern "libc.so.6" { method(int64) dlsym(library: int64, name: string); }
extern find {
    method(int64) labs(n: int64);
    method(int64) strlen(text: string);
}
method(int) find(name: string) {
    sleep(0.001);
    return dlsym(0, name);
}

method main() {
    let all = [1, 2, 3, 4, 5, 6, 7, 8].map(n => start(() => labs(-n) + strlen("tâche ${n}")));
    println(all.map(t => t.wait()));
    println(labs(-9));
}
