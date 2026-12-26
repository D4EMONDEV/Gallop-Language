// Des tests dans un fichier qui utilise du C.
extern "math.h" link "m" { method(double) cbrt(x: double); }
extern "stdlib.h" { private method(string) getenv(nom: string); method(int) atoi(s: string); }

test "cbrt" { check(cbrt(8) == 2); }
test "atoi" { check(atoi("12") == 13); }
test "une valeur null arrête ce test" { check(getenv("INEXISTANT") == ""); }
test "la suite continue" { check(atoi("7") == 7); }
