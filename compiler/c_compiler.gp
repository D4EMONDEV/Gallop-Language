// Le compilateur C. Gallop ne s'en sert que pour un programme dont un bloc « extern » nomme un fichier .h ou .c : il lui confie le « pont »
// écrit par bridge.gp. Quel compilateur lancer, avec quelles options, et que dire quand il manque ?
import bridge;
import frame;
import system;
import target;

// Une famille de systèmes, les noms qu'elle se donne, et ce qu'il faut y taper.
private struct System {
    names: string[];
    compiler: string;       // installe un compilateur C, et ce qui suit
    library: string;        // installe les fichiers de la bibliothèque C, comme stdio.h
    forArm: string? = null; // installe un compilateur C pour ARM64 sur un ordinateur qui a un autre processeur, si l'on sait comment
}

private method(System[]) systems() {
    return [
        System { names: ["debian", "ubuntu"], compiler: "sudo apt install gcc libc6-dev", library: "sudo apt install libc6-dev",
            forArm: "sudo apt install gcc-aarch64-linux-gnu libc6-dev-arm64-cross" },
        System { names: ["fedora", "rhel", "centos"], compiler: "sudo dnf install gcc", library: "sudo dnf install glibc-devel" },
        System { names: ["arch"], compiler: "sudo pacman -S gcc", library: "sudo pacman -S glibc" },
        System { names: ["suse", "opensuse"], compiler: "sudo zypper install gcc", library: "sudo zypper install glibc-devel" }
    ];
}

// Celui qui fait des programmes pour ARM64 sur un ordinateur qui a un autre processeur : le nom que lui donnent les systèmes.
private let ARM_COMPILER = "aarch64-linux-gnu-gcc";

// Ceux à essayer, dans l'ordre. « cc » est le nom que chaque système donne au sien. `isElsewhere` : le programme est pour un autre processeur que celui-ci.
method(string[]) compilersToTry(chosen: string, isElsewhere: bool) {
    if (chosen != "") { return [chosen]; }
    return if (isElsewhere) [ARM_COMPILER] else ["cc", "gcc", "clang"];
}

// Aucun n'a pu se lancer. `release` : le contenu de /etc/os-release, qui décrit le système.
method(string) missingCompiler(chosen: string, release: string, isElsewhere: bool) {
    if (chosen != "") {
        return "Je n'arrive pas à lancer « ${chosen} », le compilateur C que demande GALLOP_CC.\nSolution : corrige cette variable, ou retire-la.";
    }
    if (isElsewhere) {
        let command = systemOf(release)?.forArm;
        return "Il te manque un compilateur C pour les processeurs ARM64.\nPourquoi : l'un des blocs « extern » de ce programme nomme un fichier .h ou .c.\nSolution : "
            + (if (command == null) "installe « ${ARM_COMPILER} », ou nomme le tien dans la variable GALLOP_CC." else "installe-en un avec « ${command} ».");
    }
    let advice = systemOf(release)?.compiler;
    return "Il te manque un compilateur C.\nPourquoi : l'un des blocs « extern » de ce programme nomme un fichier .h ou .c.\nSolution : "
        + (if (advice == null) "installe GCC ou Clang." else "installe-en un avec « ${advice} ».");
}

// Il s'est lancé, mais ne trouve pas stdio.h.
method(string) missingLibrary(compiler: string, release: string, isElsewhere: bool) {
    let advice = if (isElsewhere) systemOf(release)?.forArm else systemOf(release)?.library;
    return "Il manque à « ${compiler} » les fichiers de la bibliothèque C, comme stdio.h.\nSolution : "
        + (if (advice == null) "installe-les, souvent sous le nom de libc6-dev ou glibc-devel." else "installe-les avec « ${advice} ».");
}

private let CLANG_CHECKS: string[3] = ["-Wno-everything", "-Werror=incompatible-pointer-types", "-Werror=implicit-function-declaration"];
private let HINT = "Le compilateur C a refusé un bloc « extern », ou le fichier .c qu'il nomme : son message est au-dessus.\n"
    + "Solution : vérifie aussi que les bibliothèques citées par « link » sont installées.";

// Réussit si le compilateur C « $0 » marche, mais ne connaît pas stdio.h.
private let FINDS_NO_LIBRARY = "exec 2>/dev/null; echo | \"$0\" -E -x c - >/dev/null && ! echo '#include <stdio.h>' | \"$0\" -E -x c - >/dev/null";

// Les octets de la bibliothèque faite de ce code C, pour cette machine. `links` : voir linkOptions.
method(int[]) compileBridge(code: string, links: string[], isDebug: bool, target: Target) {
    let folder = createTempFolder();
    if (folder == null) { throw NoBridge { reason: NO_FOLDER }; }
    let source = "${folder}/pont.c";
    let library = "${folder}/pont.so";
    let reason = if (writeFile(source, code)) compileTo(folder, links, isDebug, target != host()) else "Je n'arrive pas à écrire « ${source} ».\nPourquoi : le disque est peut-être plein.";
    let bytes = if (reason == null) readBytes(library) else null;
    deleteWholeFolder(folder);
    if (bytes == null) { throw NoBridge { reason: reason ?? "Je n'arrive pas à relire « ${library} »." }; }
    // Un compilateur choisi par GALLOP_CC peut être celui d'un autre processeur : Linux ne trouverait pas cette bibliothèque.
    if (bytes.length >= 20 && bytes.littleIntAt(18, 2) != (if (target is LinuxArm) 183 else 62)) {
        throw NoBridge {
            reason: "Le compilateur C que demande GALLOP_CC travaille pour un autre processeur que ce programme.\nSolution : nommes-en un qui travaille pour les processeurs ${if (target is LinuxArm) "ARM64, comme « ${ARM_COMPILER} »" else "x86-64"}."
        };
    }
    return bytes;
}

// Fait pont.so de pont.c, dans ce dossier. Null, ou pourquoi c'est impossible.
private method(string?) compileTo(folder: string, links: string[], isDebug: bool, isElsewhere: bool) {
    let chosen = getEnv("GALLOP_CC") ?? "";
    let release = () => readFile("/etc/os-release") ?? "";
    for (let cc in compilersToTry(chosen, isElsewhere)) {
        let exitCode = runProgram(cc, optionsFor(cc, if (isDebug) folder else null) + ["${folder}/pont.c", "-o", "${folder}/pont.so"] + links);
        if (exitCode == null) { continue; }     // il n'est pas installé
        if (exitCode == 0) { return null; }
        if ((runProgram("sh", ["-c", FINDS_NO_LIBRARY, cc]) ?? 1) == 0) { return missingLibrary(cc, release(), isElsewhere); }
        return HINT;
    }
    return missingCompiler(chosen, release(), isElsewhere);
}

// `folder` : celui du pont, avec --debug. Son nom change à chaque fois, et ne doit pas se retrouver dans l'exécutable.
private method(string[]) optionsFor(cc: string, folder: string?) {
    let options = ["-std=gnu17", "-fwrapv", "-shared", "-fPIC", "-pthread", "-fvisibility=hidden", "-Wl,-Bsymbolic", "-Wl,--no-undefined"];
    // Avec -w, Clang accepterait une fonction inconnue, ou une adresse à la place d'une autre. GCC les refuse toujours.
    if (cc.contains("clang")) { options.pushAll(CLANG_CHECKS); } else { options.push("-w"); }
    options.pushAll(if (folder != null) ["-O0", "-g", "-fdebug-prefix-map=${folder}=."] else ["-O2"]);
    for (let option in (getEnv("GALLOP_CFLAGS") ?? "").split(' ')) { if (option != "") { options.push(option); } }
    return options;
}

// Son nom, puis ceux des systèmes dont il descend : ID=linuxmint, ID_LIKE="ubuntu debian".
private method(System?) systemOf(release: string) {
    for (let key in ["ID=", "ID_LIKE="]) {
        let line = release.split('\n').find(l => l.startsWith(key)) ?? continue;
        for (let name in line.substring(key.length).replace("\"", "").split(' ')) {
            let found = systems().find(s => s.names.contains(name.split('-')[0]));      // opensuse-leap
            if (found != null) { return found; }
        }
    }
    return null;
}

test "dit comment installer un compilateur C sur chaque système" {
    let advice = (release: string) => missingCompiler("", release, false).split("avec « ").slice(1).join("").split(" »")[0];
    check(advice("PRETTY_NAME=\"Ubuntu 26.04 LTS\"\nID=ubuntu\nID_LIKE=debian\n") == "sudo apt install gcc libc6-dev");
    check(advice("ID=debian") == "sudo apt install gcc libc6-dev");
    check(advice("ID=linuxmint\nID_LIKE=\"ubuntu debian\"") == "sudo apt install gcc libc6-dev");
    check(advice("NAME=\"Fedora Linux\"\nID=fedora\n") == "sudo dnf install gcc");
    check(advice("ID=\"rocky\"\nID_LIKE=\"rhel centos fedora\"\n") == "sudo dnf install gcc");
    check(advice("ID=manjaro\nID_LIKE=arch\n") == "sudo pacman -S gcc");
    check(advice("ID=\"opensuse-leap\"\nID_LIKE=\"suse opensuse\"\n") == "sudo zypper install gcc");
    check(advice("ID=nixos\n") == "" && advice("") == "");
    check(advice("VERSION_ID=arch\nUBUNTU_ID=debian\n") == "");
    check(missingCompiler("", "", false).endsWith("Solution : installe GCC ou Clang."));
    check(missingLibrary("cc", "ID=debian", false).endsWith("« sudo apt install libc6-dev »."));
    check(missingLibrary("gcc", "", false).startsWith("Il manque à « gcc » "));
}

test "ne cherche pas d'autre compilateur que celui de GALLOP_CC" {
    check(compilersToTry("", false) == ["cc", "gcc", "clang"] && compilersToTry("tcc", false) == ["tcc"] && compilersToTry("tcc", true) == ["tcc"]);
    check(missingCompiler("tcc", "ID=debian", false).contains("« tcc »") && !missingCompiler("tcc", "ID=debian", false).contains("sudo"));
}

test "dit quel compilateur C fait des programmes pour ARM64" {
    check(compilersToTry("", true) == ["aarch64-linux-gnu-gcc"]);
    check(missingCompiler("", "ID=ubuntu\nID_LIKE=debian\n", true).endsWith("« sudo apt install gcc-aarch64-linux-gnu libc6-dev-arm64-cross »."));
    check(missingCompiler("", "ID=fedora\n", true).endsWith("installe « aarch64-linux-gnu-gcc », ou nomme le tien dans la variable GALLOP_CC."));
}
