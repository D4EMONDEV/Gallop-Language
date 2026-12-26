// Les pauses et les durées se comptent en secondes.
class Chat { let sleep: int = 1; method dort() { sleep(sleep); } }
method f(t: DateTime, d: DateTime?) {
    sleep(); //! « sleep » attend 1 argument, 0 reçu : sleep(secondes)
    sleep("a"); //! secondes de « sleep » : « double » attendu, « string » reçu
    sleep(1, 2); //! « sleep » attend 1 argument, 2 reçus : sleep(secondes)
    println(sleep(1)); //! ne renvoie
    let c = clock; //! « clock » n'est pas une valeur ; écrivez () => clock()
    let n = now; //! « now » n'est pas une valeur ; écrivez () => now()
    let s = sleep; //! « sleep » n'est pas une valeur ; écrivez x => sleep(x)
    println(clock(1)); //! « clock » n'attend aucun argument, 1 reçu : clock()
    println(now(2)); //! « now » n'attend aucun argument, 1 reçu : now()
    let i: int = clock(); //! « int » attendu, « double » reçu
}
