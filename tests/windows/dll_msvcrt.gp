// Un nombre à virgule donné à une fonction qui prend n'importe quels arguments, et une variable lue dans une DLL.
extern "msvcrt.dll" {
    method(int32) _snprintf(to: uint8[], size: int, form: string, x: double, s: string, i: int, y: double, last: int32);
    method(int32) sprintf(to: uint8[], form: string, i: int32, x: double);
    let _fmode: int32;
}
method main() {
    let size = _snprintf([0], 1, "", 0.0, "", 0, 0.0, 0);
    let to = (0..<60).map(_ => 0);
    let n = _snprintf(to, 60, "%.3f|%s|%I64d|%.2f|%d", 3.14159, "été", 7_000_000_000, -2.5, 12);
    println("${size} ${n} ${to.slice(0, n).toText() ?? "?"}");
    println("${sprintf(to, "%03d %g", 7, 0.5)} ${to.slice(0, 7).toText() ?? "?"}");
    println(_fmode >= 0);
}
