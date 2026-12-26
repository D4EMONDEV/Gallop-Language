// Des fichiers et des programmes, depuis plusieurs tâches.
// Les signaux que ce programme ignore : runProgram ignore Ctrl-C pendant l'attente, puis remet tout en place.
method(string) ignores() { return readLines("/proc/self/status")!.find(l => l.startsWith("SigIgn"))!; }

method main() {
    let avant = ignores();
    let d = createTempFolder()!;
    let codes = [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16].parallelMap(i => {
        var s = 0;
        for (let k in 1..10) {
            writeFile("${d}/f${i}_${k}", "texte ${i} ".alignLeft(i * 100));
            s += runProgram("sh", ["-c", "test -s ${d}/f${i}_${k} && exit ${i}"]) ?? -1;
            let t = readFile("${d}/f${i}_${k}")!;
            s += t.length;
            deleteFile("${d}/f${i}_${k}");
        }
        return s;
    });
    println(codes);
    println(listFolder(d)!.length);
    println(deleteFolder(d));
    let t: Task<int?>[] = [];
    for (let i in 0..<100) { t.push(start(() => runProgram("sh", ["-c", "exit ${i % 7}"]))); }
    println(t.map(x => x.wait() ?? -1).sum());
    println(ignores() == avant);
}
