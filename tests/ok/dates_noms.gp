// Le nom « date » reste libre, et ceux dont le langage se sert pour lui-même aussi.
import dates_noms.outils;
struct DateTime { jour: int; }
let DAY = 5;
let ERA = "ère";
method(int) order() { return DAY; }

method main() {
    let d = date(2026, 12, 25);                 // celle de « outils » est « private »
    println("${d} ${DateTime { jour: 3 }} ${DAY} ${ERA} ${order()}");
    let date = date(2027, 1, 1);
    println("${date.addDays(1)} ${d < date} ${jour(4)}");
}
