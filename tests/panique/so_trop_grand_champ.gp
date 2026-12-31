//! so_trop_grand_champ.gp:4:40 Pour « Division.reste », -3000000000 n'entre pas dans un « int32 ».
extern "libc.so.6" or "msvcrt.dll" {
    method(string?) asctime(d: Division?);
    struct Division { quotient: int32; reste: int32; }
}
method main() { println(asctime(Division { quotient: 1, reste: -3_000_000_000 }) ?? ""); }
