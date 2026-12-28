// Après seedRandom, les tirages ne dépendent ni de l'ordre des tâches, ni du nombre de processeurs. Et 32 tâches au moins travaillent à la fois,
// mais pas toutes.
method(int) fils() { return readLines("/proc/self/status")!.find(l => l.startsWith("Threads:"))!.split("\t")[1].toInt()!; }

method main() {
    seedRandom(42);
    println(random(1..1000));
    let t = start(() => "${random(1..1000)} ${random(1..1000)}");
    println(random(1..1000));
    println(t.wait());
    let l: int[] = [];
    for (let i in 1..100) { l.push(i); }
    println(l.parallelMap(x => random(1..1000)));
    println(l.parallelMap(x => random(1..1000) + random(1..1000)).sum());
    println(start(() => start(() => random(1..1000)).wait()).wait());

    let beaucoup: Task<int>[] = [];
    for (let i in 1..400) {
        beaucoup.push(start(() => {
            var plus = fils();
            let fin = clock() + 0.002;
            while (clock() < fin || plus <= 8 && clock() < fin + 5) { plus = max(plus, fils()); }       // les premières attendent les suivantes
            return plus;
        }));
    }
    let plus = beaucoup.map(x => x.wait()).max()!;
    println("${plus > 8} ${plus < 300}");
}
