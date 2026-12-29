// Les pauses et les durées se comptent en secondes.
class Chat { let sleep: int = 1; method dort() { sleep(sleep); } }
method f(t: DateTime, d: DateTime?) {
    sleep(); //! « sleep » attend 1 argument, et tu n'en donnes pas. Solution : écris « sleep(secondes) ».
    sleep("a"); //! Pour les secondes de « sleep », j'attendais un « double », et tu donnes un « string ».
    sleep(1, 2); //! « sleep » attend 1 argument, et tu en donnes 2. Solution : écris « sleep(secondes) ».
    println(sleep(1)); //! Cet appel ne renvoie aucune valeur.
    let c = clock; //! « clock » n'est pas une valeur. Solution : écris « () => clock() ».
    let n = now; //! « now » n'est pas une valeur. Solution : écris « () => now() ».
    let s = sleep; //! « sleep » n'est pas une valeur. Solution : écris « x => sleep(x) ».
    println(clock(1)); //! « clock » n'attend aucun argument, et tu en donnes 1. Solution : écris « clock() ».
    println(now(2)); //! « now » n'attend aucun argument, et tu en donnes 1. Solution : écris « now() ».
    let i: int = clock(); //! Pour la variable « i », j'attendais un « int », et tu donnes un « double ». Solution : convertis-le avec « int(...) ».
}
