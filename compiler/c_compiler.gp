// Le compilateur C, à qui Gallop confie la dernière étape : lequel lancer, et que dire quand il manque.

// Une famille de systèmes, les noms qu'elle se donne, et ce qu'il faut y taper.
private struct System {
    names: string[];
    compiler: string;       // installe un compilateur C, et ce qui suit
    library: string;        // installe les fichiers de la bibliothèque C, comme stdio.h
}

private method(System[]) systems() {
    return [
        System { names: ["debian", "ubuntu"], compiler: "sudo apt install gcc libc6-dev", library: "sudo apt install libc6-dev" },
        System { names: ["fedora", "rhel", "centos"], compiler: "sudo dnf install gcc", library: "sudo dnf install glibc-devel" },
        System { names: ["arch"], compiler: "sudo pacman -S gcc", library: "sudo pacman -S glibc" },
        System { names: ["suse", "opensuse"], compiler: "sudo zypper install gcc", library: "sudo zypper install glibc-devel" }
    ];
}

// Ceux à essayer, dans l'ordre. « cc » est le nom que chaque système donne au sien.
method(string[]) compilersToTry(chosen: string) { return if (chosen != "") [chosen] else ["cc", "gcc", "clang"]; }

// Aucun n'a pu se lancer. `release` : le contenu de /etc/os-release, qui décrit le système.
method(string) missingCompiler(chosen: string, release: string) {
    if (chosen != "") {
        return "impossible de lancer « ${chosen} », le compilateur C que demande GALLOP_CC ; corrigez cette variable, ou retirez-la";
    }
    let advice = systemOf(release)?.compiler;
    return "il manque un compilateur C, à qui Gallop confie la dernière étape ; "
        + (if (advice == null) "installez GCC ou Clang" else "pour en installer un :\n\n    ${advice}\n");
}

// Il s'est lancé, mais ne trouve pas stdio.h.
method(string) missingLibrary(compiler: string, release: string) {
    let advice = systemOf(release)?.library;
    return "il manque à « ${compiler} » les fichiers de la bibliothèque C, comme stdio.h ; "
        + (if (advice == null) "installez-les, souvent sous le nom de libc6-dev ou glibc-devel" else "pour les installer :\n\n    ${advice}\n");
}

// Son nom, puis ceux des systèmes dont il descend : ID=linuxmint, ID_LIKE="ubuntu debian".
private method(System?) systemOf(release: string) {
    for (let key in ["ID=", "ID_LIKE="]) {
        let line = release.split('\n').find(l => l.startsWith(key));
        if (line == null) { continue; }
        for (let name in line.substring(key.length).replace("\"", "").split(' ')) {
            let found = systems().find(s => s.names.contains(name.split('-')[0]));      // opensuse-leap
            if (found != null) { return found; }
        }
    }
    return null;
}

test "dit comment installer un compilateur C sur chaque système" {
    let advice = (release: string) => missingCompiler("", release).split('\n').find(l => l.startsWith("    "))?.trim() ?? "rien";
    check(advice("PRETTY_NAME=\"Ubuntu 26.04 LTS\"\nID=ubuntu\nID_LIKE=debian\n") == "sudo apt install gcc libc6-dev");
    check(advice("ID=debian") == "sudo apt install gcc libc6-dev");
    check(advice("ID=linuxmint\nID_LIKE=\"ubuntu debian\"") == "sudo apt install gcc libc6-dev");
    check(advice("NAME=\"Fedora Linux\"\nID=fedora\n") == "sudo dnf install gcc");
    check(advice("ID=\"rocky\"\nID_LIKE=\"rhel centos fedora\"\n") == "sudo dnf install gcc");
    check(advice("ID=manjaro\nID_LIKE=arch\n") == "sudo pacman -S gcc");
    check(advice("ID=\"opensuse-leap\"\nID_LIKE=\"suse opensuse\"\n") == "sudo zypper install gcc");
    check(advice("ID=nixos\n") == "rien" && advice("") == "rien");
    check(advice("VERSION_ID=arch\nUBUNTU_ID=debian\n") == "rien");
    check(missingCompiler("", "") == "il manque un compilateur C, à qui Gallop confie la dernière étape ; installez GCC ou Clang");
    check(missingLibrary("cc", "ID=debian").endsWith(" :\n\n    sudo apt install libc6-dev\n"));
    check(missingLibrary("gcc", "").startsWith("il manque à « gcc » "));
}

test "ne cherche pas d'autre compilateur que celui de GALLOP_CC" {
    check(compilersToTry("") == ["cc", "gcc", "clang"] && compilersToTry("tcc") == ["tcc"]);
    check(missingCompiler("tcc", "ID=debian").contains("« tcc »") && !missingCompiler("tcc", "ID=debian").contains("sudo"));
}
