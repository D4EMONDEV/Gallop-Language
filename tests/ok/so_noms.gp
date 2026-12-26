// int32 n'est pas un mot du langage : un programme peut donner ce nom à ce qu'il veut.
struct int32 { n: int; }
class uint8 { let nom: string; }

extern "libc.so.6" {
    struct Paire { un: Reste; deux: Reste[2]; }     // celle qu'elle contient est décrite après elle
    struct Reste { quotient: int8; reste: double; }
    method(int64) bcmp(a: Paire?, b: Paire?, n: int);
    method(int64) toupper(c: int);
    method(int64) labs(n: int64);
}

method(int32) double_(x: int32) { return int32 { n: x.n * 2 }; }

method main() {
    println(double_(int32 { n: 4 }));
    println(uint8 { nom: "octet" }.nom);
    println("${labs(-7)} ${toupper(98)}");
    let r = Reste { quotient: -1, reste: 0.5 };
    let p = Paire { un: r, deux: [r, r] };
    println("${bcmp(p, p, 1)} ${bcmp(p, p with { un: Reste { quotient: 1, reste: 0.5 } }, 1) != 0}");
}
