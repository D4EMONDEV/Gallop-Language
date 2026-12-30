// La méthode qui donne l'adresse d'une fonction ne la trouve pas : le message montre l'appel, même si elle en a fait d'autres entre-temps.
//! so_adresse.gp:14:13 « find » ne trouve pas « nulle_part ».
extern "libc.so.6" { method(int64) dlsym(library: int64, name: string); }
extern find {
    method(int32) abs(n: int32);
    method(int32) nulle_part(n: int32);
}

method(int) find(name: string) { return dlsym(0, name); }

method main() {
    println(abs(-2));
    let n = 3;
    println(nulle_part(n));
}
