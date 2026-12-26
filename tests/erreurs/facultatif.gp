struct A { a: A?; } //! se contient elle-même
class C { weak var x: int?; } //! doit avoir un type de classe

method f(n: int) {}

method main() {
    let n = "5".toInt();
    println(n + 1); //! peut être null ; testez-la d'abord
    println(n); //! ne peut pas être affichée ; testez d'abord qu'elle n'est pas null
    f(n); //! mais cette valeur peut être null
    if (n > 5) {} //! peut être null ; testez-la d'abord
    if (n == "5") {} //! « == » ne s'applique pas à « int? » et « string »
    let s = readLine();
    println(s.length); //! peut être null
    println(s.trim()); //! peut être null
    println(s[0]); //! peut être null
    for (let c in s) {} //! pas une valeur de type « string? »
    var x: int? = 1;
    x += 1;
    x = null;
    x += 1; //! « += » ne s'applique pas à « int? »
    let y: int = null; //! déclarez le type « int? »
    readLine("a", "b"); //! attend au plus un message
    let d: double? = n; //! « double? » attendu, « int? » reçu
    let z = 5!; //! « ! » est inutile
}
