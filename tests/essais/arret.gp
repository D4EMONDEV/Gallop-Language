// exit dans un test : il n'a pas réussi, même avec exit(0).
method quitte(code: int) { exit(code); }

test "exit 0" { quitte(0); }
test "exit 2" { check(1 == 1); exit(2); }
test "les autres se lancent" { check(true); }
