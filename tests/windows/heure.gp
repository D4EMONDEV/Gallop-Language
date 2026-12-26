// L'heure, les pauses et le hasard.
method main() {
    let avant = clock();
    sleep(0.05);
    let passe = clock() - avant;
    println("${passe >= 0.05} ${passe < 0.5}");
    let n = now();
    println("${n.year >= 2026} ${n.month >= 1 && n.month <= 12} ${n.weekday >= 1 && n.weekday <= 7} ${n.weekday == date(n.year, n.month, n.day).weekday}");
    let a = random(1..1_000_000_000); let b = random(1..1_000_000_000);
    println(a != b);
    seedRandom(42);
    println([random(1..1000), random(1..1000), random(1..1000)]);
}
