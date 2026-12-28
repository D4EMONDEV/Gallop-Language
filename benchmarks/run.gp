// Mesure les programmes de ce dossier, écrits en plusieurs langages. Tout est expliqué dans README.md, à côté.
//
//   gallop run benchmarks/run.gp                       tous, dans tous les langages installés ici : cinq minutes environ
//   gallop run benchmarks/run.gp tri texte             ces programmes seulement
//   gallop run benchmarks/run.gp gp,c,rs tri           ces langages seulement, donnés par la fin du nom de leurs fichiers
//
// GALLOP=./gallop choisit la commande gallop à mesurer.

let TRIES = 5;
let PATIENCE = 20.0;            // secondes : un programme lent n'est pas relancé au-delà, mais il l'est toujours au moins une fois
let WORK = "build/benchmarks";
let TIME = "/usr/bin/time";

struct Language {
    name: string;
    ending: string;             // « gp », pour appels/appels.gp
    version: string[];          // la commande qui dit sa version ; si elle échoue, il n'est pas installé ici
    build: (string, string) => string[]?;       // de quoi fabriquer ce programme dans ce dossier ; null s'il se lance tel quel
    run: (string, string) => string[];
}

struct Measure {
    seconds: double;            // le meilleur essai
    megabytes: int;             // le plus de mémoire qu'il ait eue, au pire essai
    spent: double;              // tous ses essais ensemble
    answer: string;
}

method(Language[]) allLanguages(gallop: string) {
    return [
        Language { name: "Gallop", ending: "gp", version: [gallop, "--version"], build: (source, folder) => [gallop, "build", source, "-o", "${folder}/gp"], run: (source, folder) => ["${folder}/gp"] },
        Language { name: "C", ending: "c", version: ["gcc", "--version"], build: (source, folder) => ["gcc", "-O2", source, "-o", "${folder}/c", "-lm"], run: (source, folder) => ["${folder}/c"] },
        Language { name: "Rust", ending: "rs", version: ["rustc", "--version"], build: (source, folder) => ["rustc", "-O", source, "-o", "${folder}/rs"], run: (source, folder) => ["${folder}/rs"] },
        Language { name: "Java", ending: "java", version: ["javac", "--version"], build: (source, folder) => ["javac", "-d", "${folder}/java", source], run: (source, folder) => ["java", "-cp", "${folder}/java", "Main"] },
        Language { name: "C#", ending: "cs", version: ["dotnet", "--version"], build: csharp, run: (source, folder) => ["${folder}/cs/sortie/programme"] },
        Language { name: "JavaScript", ending: "js", version: ["node", "--version"], build: (source, folder) => null, run: (source, folder) => ["node", source] },
        Language { name: "PHP", ending: "php", version: ["php", "--version"], build: (source, folder) => null, run: (source, folder) => ["php", "-d", "memory_limit=-1", source] },
        Language { name: "Python", ending: "py", version: ["python3", "--version"], build: (source, folder) => null, run: (source, folder) => ["python3", source] }
    ];
}

// C# veut un projet, qui dit où est le programme.
method(string[]?) csharp(source: string, folder: string) {
    let project = """
        <Project Sdk="Microsoft.NET.Sdk">
          <PropertyGroup>
            <OutputType>Exe</OutputType>
            <TargetFramework>net10.0</TargetFramework>
            <AssemblyName>programme</AssemblyName>
            <InvariantGlobalization>true</InvariantGlobalization>
            <EnableDefaultCompileItems>false</EnableDefaultCompileItems>
          </PropertyGroup>
          <ItemGroup><Compile Include="SOURCE" /></ItemGroup>
        </Project>
        """;
    createFolder("${folder}/cs");
    writeFile("${folder}/cs/programme.csproj", project.replace("SOURCE", fullPath(source)!));
    return ["dotnet", "build", "${folder}/cs/programme.csproj", "-c", "Release", "-o", "${folder}/cs/sortie", "-v", "q", "--nologo"];
}

// Lance cette commande, et range ce qu'elle affiche dans ce fichier. Renvoie son code de fin.
method(int?) into(file: string, command: string[]) {
    return runProgram("sh", ["-c", "out=$1; shift; exec \"$@\" > \"$out\" 2>&1 < /dev/null", "sh", file] + command);
}

// Un essai de plus ; null si le programme échoue.
method(Measure?) measure(command: string[], before: Measure?) {
    let start = clock();
    let code = into("${WORK}/affiche", [TIME, "-f", "%M", "-o", "${WORK}/memoire"] + command);
    let seconds = clock() - start;
    if (code != 0) { return null; }
    let megabytes = readFile("${WORK}/memoire")!.trim().toInt()! / 1024 + 1;
    let answer = readFile("${WORK}/affiche")!.trim();
    if (before == null) { return Measure { seconds: seconds, megabytes: megabytes, spent: seconds, answer: answer }; }
    return Measure { seconds: [seconds, before.seconds].min()!, megabytes: [megabytes, before.megabytes].max()!, spent: before.spent + seconds, answer: answer };
}

// Un million et demi de lignes, toujours les mêmes.
method(string) data() {
    let path = "${WORK}/donnees.txt";
    if (fileExists(path)) { return path; }
    let names = ["cheval", "âne", "poney", "zèbre"];
    var text = "";
    var x = 42;
    for (let i in 1..1500000) {
        x = x * 16807 % 2147483647;
        text += "${names[x % 4]}${x % 10000};${x % 100000};fin\n";
    }
    writeFile(path, text);
    return path;
}

// Chaque langage qui sait faire ce programme, et sa mesure. Ils se relaient : si l'ordinateur ralentit, c'est pour tous.
method(Measure[string]) compare(program: string, languages: Language[]) {
    let folder = "${WORK}/${program}";
    createFolder(folder);
    let ready: Language[] = [];
    for (let l in languages) {
        let source = "benchmarks/${program}/${program}.${l.ending}";
        if (!fileExists(source)) { continue; }
        let build = l.build(source, folder);
        if (build != null && into("${folder}/${l.ending}.messages", build) != 0) {
            eprintln("${program} : ${l.name} ne se compile pas ; voir ${folder}/${l.ending}.messages");
            continue;
        }
        ready.push(l);
    }
    let words = if (program == "fichier") [data()] else [];
    let found: Measure[string] = [];
    for (let i in 1..TRIES) {
        for (let l in ready) {
            let before = found[l.name];
            if (i > 1 && (before == null || before.spent + before.seconds > PATIENCE)) { continue; }
            if (let m = measure(l.run("benchmarks/${program}/${program}.${l.ending}", folder) + words, before)) { found[l.name] = m; }
            else { eprintln("${program} : ${l.name} échoue : ${readFile("${WORK}/affiche")!.trim().split('\n').last()}"); }
        }
    }
    return found;
}

// 0.1 -> « 0,10 »
method(string) hundredths(x: double) {
    let n = round(x * 100);
    return "${n / 100},${(n % 100).alignRight(2, '0')}";
}

// La moyenne qui convient à des rapports : deux fois plus vite, puis deux fois moins, font 1.
method(double) geometricMean(ratios: double[]) {
    var product = 1.0;
    for (let r in ratios) { product *= pow(r, 1.0 / ratios.length); }
    return product;
}

method(string) row(cells: string[]) { return "| ${cells.join(" | ")} |"; }

method(string) firstLine(command: string[]) {
    into("${WORK}/affiche", command);
    return (readFile("${WORK}/affiche") ?? "").split('\n')[0];
}

// Ce que l'on doit savoir pour comparer ces chiffres à d'autres.
method(string) describe(languages: Language[]) {
    let cpu = (readLines("/proc/cpuinfo") ?? []).find(l => l.startsWith("model name")) ?? ": processeur inconnu";
    let system = (readLines("/etc/os-release") ?? []).find(l => l.startsWith("PRETTY_NAME=")) ?? "=système inconnu";
    let versions = languages.map(l => {
        let said = firstLine(l.version);
        return if (said.toLower().contains(l.name.toLower())) said else "${l.name} ${said}";
    });
    var onBattery = false;
    for (let name in listFolder("/sys/class/power_supply") ?? []) {
        if ((readFile("/sys/class/power_supply/${name}/online") ?? "1").trim() == "0") { onBattery = true; }
    }
    return "${cpu.split(": ").last()}, ${system.split("=").last().replace("\"", "")}${if (onBattery) ", sur batterie" else ""}, le ${now()}.\n"
        + "${versions.join(" ; ")}.";
}

method(int) main(args: string[]) {
    if (!fileExists("benchmarks/run.gp")) {
        eprintln("à lancer depuis le dossier de Gallop : gallop run benchmarks/run.gp");
        return 2;
    }
    if (!fileExists(TIME)) {
        eprintln("il manque la commande ${TIME}, qui donne la mémoire : sudo apt install time");
        return 1;
    }
    createFolder("build");
    createFolder(WORK);
    var languages = allLanguages(getEnv("GALLOP") ?? "gallop");
    let endings = languages.map(l => l.ending);
    let asked = args.map(a => a.split(',')).flatten();
    let programs = listFolder("benchmarks")!.filter(name => folderExists("benchmarks/${name}"));
    for (let a in asked) {
        if (!endings.contains(a) && !programs.contains(a)) {
            eprintln("« ${a} » n'est ni un programme (${programs.join(", ")}) ni un langage (${endings.join(", ")})");
            return 2;
        }
    }
    if (asked.any(a => endings.contains(a))) { languages = languages.filter(l => asked.contains(l.ending)); }
    languages = languages.filter(l => into("${WORK}/affiche", l.version) == 0);

    let results: Measure[string][string] = [];
    var isWrong = false;
    for (let p in programs) {
        if (asked.any(a => programs.contains(a)) && !asked.contains(p)) { continue; }
        let found = compare(p, languages);
        results[p] = found;
        let shown: string[] = [];
        for (let name, m in found) { shown.push("${name} ${hundredths(m.seconds)} s, ${m.megabytes} Mo"); }
        eprintln("${p} : ${shown.join(" ; ")}");
        let answers = found.values().map(m => m.answer);
        if (answers.any(a => a != answers[0])) {
            isWrong = true;
            eprintln("${p} : TOUS NE RÉPONDENT PAS LA MÊME CHOSE\n${answers.join("\n")}");
        }
    }

    println(describe(languages) + "\n");
    println(row(["Secondes"] + languages.map(l => l.name)));
    println("|---|${languages.map(l => "---:|").join("")}");
    for (let p, found in results) {
        println(row([p] + languages.map(l => if (let m = found[l.name]) hundredths(m.seconds) else "–")));
    }
    let everywhere = results.values().filter(found => found.length == languages.length);
    if (everywhere.length > 0 && languages[0].name == "Gallop") {
        let means = languages.map(l => hundredths(geometricMean(everywhere.map(found => found[l.name]!.seconds / found["Gallop"]!.seconds))));
        println(row(["**en moyenne, sur les ${everywhere.length} qui sont partout**"] + means));
    }
    if (everywhere.length > 0) {
        let memory = languages.map(l => "${round(everywhere.map(found => found[l.name]!.megabytes).sum() / double(everywhere.length))}");
        println(row(["mémoire, en Mo, en moyenne sur les mêmes"] + memory));
    }
    return if (isWrong) 1 else 0;
}

test "écrit les centièmes" {
    check(hundredths(0.1) == "0,10");
    check(hundredths(12.346) == "12,35");
}

test "fait la moyenne de rapports" {
    check(hundredths(geometricMean([2.0, 0.5])) == "1,00");
}
