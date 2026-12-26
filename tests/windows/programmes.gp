// Lancer un programme sous Windows : celui-ci se lance lui-même, et vérifie que chaque argument arrive tel quel.
method(string) dit(x: int?) { return if (x == null) "null" else "${x}"; }
method(string) dit(x: string?) { return x ?? "null"; }
method montre(args: string[]) { for (let a in args) { println("<${a}>"); } }

method(int) profond(n: int) { let t = [n; 200].copy(); return if (n < 0) 0 else profond(n + 1) + t[n % 200]; }

method main(args: string[]) {
    let moi = args[0];
    if (args.length > 1) {
        match (args[1]) {
            "montre" => { montre(args.slice(2)); exit(args.length - 2); }
            "pile" => { println("avant"); println(profond(1)); }
            "code" => exit(args[2].toInt()!);
            "lit" => { println("lu : ${readLine() ?? "rien"}"); }
            else => println("?");
        }
        return;
    }
    println(dit(runProgram(moi, [moi, "montre", "deux mots", "", "l'\"été\"", "fin\\", "a\\\\\"b", "\\\\serveur\\", "%PATH% & ^ | <x>", "🐎"])));
    println(dit(runProgram(moi, [moi, "code", "7"])));
    println(dit(runProgram(moi, [moi, "code", "300"])));
    println(dit(runProgram("programme-absent-0", [])));
    println(dit(runProgram("", [])));
    println(dit(runProgram("C:/windows", [])));
    println(dit(runProgram("a\0b", [])));
    println(dit(runProgram(moi, [moi, "pile"])));
    println(dit(runProgram(moi, [moi, "lit"])));
    println(dit(runProgram("cmd", ["/c", "exit 5"])));

    // Dans un « .bat », Windows relit les arguments : ceux qui pourraient lancer autre chose sont refusés.
    let d = createTempFolder()!;
    let bat = "${d}/essai.bat";
    writeFile(bat, "@exit 3\r\n");
    println("${dit(runProgram(bat, ["simple"]))} ${dit(runProgram(bat, ["a&b"]))} ${dit(runProgram(bat, ["\""]))} ${dit(runProgram(bat, ["%PATH%"]))}");

    println("${getEnv("HOME") != null} ${getEnv("home") == dit(getEnv("HOME"))} ${getEnv("HOME")!.contains("\\")} ${getEnv("USERPROFILE") == dit(getEnv("HOME"))}");
    println("${getEnv("WinDir") != null} ${dit(getEnv("PAS_DEFINI"))} ${dit(getEnv(""))} ${dit(getEnv("PATH="))} ${dit(getEnv("PATH\0"))}");
}
