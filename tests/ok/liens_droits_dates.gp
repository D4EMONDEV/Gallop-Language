// isLink, isExecutable et setFileDate.
method main() {
    let d = createTempFolder()!;
    let f = "${d}/lance.sh";
    writeFile(f, "#!/bin/sh\nexit 3\n");
    println("${isExecutable(f)} ${makeExecutable(f)} ${isExecutable(f)} ${runProgram(f, []) ?? -1}");
    println("${isExecutable(d)} ${isExecutable("${d}/absent")} ${isExecutable("")}");

    runProgram("ln", ["-s", "lance.sh", "${d}/lien"]);
    runProgram("ln", ["-s", "nulle part", "${d}/mort"]);
    runProgram("ln", ["-s", d, "${d}/dossier"]);
    println(["lien", "mort", "dossier", "lance.sh", "absent"].map(n => isLink("${d}/${n}")));
    println("${isLink("")} ${isExecutable("${d}/lien")} ${isExecutable("${d}/mort")} ${fileExists("${d}/mort")}");

    // Une date d'été, une d'hiver, avant 1970, et celle d'un dossier.
    for (let quand in [date(2024, 7, 14, 15, 30, 12), date(2020, 1, 2, 3, 4, 5), date(1965, 8, 9), date(2026, 3, 29, 3, 0, 0), date(2026, 10, 25, 12, 0, 0)]) {
        println("${setFileDate(f, quand)} ${fileDate(f)!} ${fileDate(f)! == quand}");
    }
    println("${setFileDate(d, date(2019, 5, 6))} ${fileDate(d)!}");
    println("${setFileDate("${d}/absent", now())} ${setFileDate("", now())} ${setFileDate("a\0b", now())}");
    println("${setFileDate(f, date(2024, 1, 31).addMonths(1))} ${fileDate(f)!} ${fileSize(f)!}");
    println(setFileDate("${d}/lien", date(2021, 2, 3)) && fileDate(f)! == date(2021, 2, 3));     // le fichier, et non le lien
}
