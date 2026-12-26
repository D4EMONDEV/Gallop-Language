// Des essais qui lancent des tâches.
class Porte { let nom: string; static var n: int = 0; static method plus() { n++; } destructor() { } }
exception Oups { a: int; }
test "une tâche" { check(start(() => 3).wait() == 3); }
test "échoue dans une tâche" { start(() => { check(1 == 2); }).wait(); }
test "erreur dans une tâche" { start(() => { throw Oups { a: 4 }; }).wait(); }
test "erreur jamais attendue" { start(() => { throw Oups { a: 5 }; }); sleep(0.05); }
test "faute dans une tâche" { let t = [1, 2]; println(start(() => t[5]).wait()); }
test "statiques" { Porte.n++; check(Porte.n == 1); check(start(() => { Porte.plus(); return Porte.n; }).wait() == 2); check(Porte.n == 1); }
test "encore" { check(Porte.n == 0); check([1, 2, 3].parallelMap(x => x * 2) == [2, 4, 6]); }
test "bloqué" { Channel<int>().receive(); }
test "après" { check(true); }
