// inside("images/logo.png") : les fichiers qu'un programme emporte dans son exécutable.
//
// Le compilateur les ajoute à la fin de celui-ci, morceau par morceau : une longue musique ne doit pas remplir la mémoire. readFile,
// readLines et readBytes les lisent là où ils sont. Pour tout le reste, une image par exemple, le programme les sort au besoin dans un
// dossier provisoire, et « inside » donne leur chemin : voir runtime/engine/files.gp.
import externs;
import frame;
import modules;
import source;
import system;

// Ce que contient un bloc de l'exécutable : voir m_ir.gp.
struct Carried {
    path: string;
    size: int;                      // au moment où l'on construit le programme
}

// Un fichier demandé, ou la raison pour laquelle il ne peut pas être emporté.
struct InsideFile {
    path: string = "";
    name: string = "";              // celui qu'il gardera dans le dossier provisoire : images/logo.png
    problem: string = "";
}

let CARRIED_UNIT = 16;              // chaque contenu commence à un multiple de ce nombre
let CARRIED_MOST = 1 << 30;         // en tout : au-delà, Windows ne lancerait plus le programme
private let PIECE = 1 << 20;

method(int) carriedRoom(size: int) { return (size + CARRIED_UNIT) / CARRIED_UNIT * CARRIED_UNIT; }   // au moins un octet nul à la fin

// Le chemin part du dossier du fichier qui l'écrit, comme ceux d'un bloc « extern ».
method(InsideFile) wantedFile(written: string, from: Module) {
    let refused = (problem: string) => InsideFile { problem: problem };
    if (written.trim() == "") { return refused("« inside » attend le chemin d'un fichier.\nSolution : écris « inside(\"images/logo.png\") »."); }
    if (isWholePath(written) || written.startsWith("~")) {
        return refused("« ${written} » n'existe peut-être que sur cet ordinateur.\nSolution : écris un chemin qui part du dossier de ce fichier .gp.");
    }
    let folder = folderOf(from.source.path);
    let path = shortPath(folder + written);
    let top = if (from.home.folder == "/") "/" else folderText(shortPath(from.home.folder));
    if (!path.startsWith(top) || path.startsWith("../") && !top.startsWith("../") || path.substring(top.length).startsWith("../")) {
        return refused("« ${written} » est en dehors du projet : ailleurs, le programme ne se construirait pas.\nSolution : copie ce fichier dans son dossier.");
    }
    if (folderExists(path)) { return refused("« ${written} » est un dossier, et « inside » prend un fichier à la fois."); }
    let isMisnamed = ON_WINDOWS && otherCase(folder, written) != null;
    if (!fileExists(path) || isMisnamed) { return refused("Je ne trouve pas le fichier « ${path} ».${hintFor(written, top, folder)}"); }
    if (readBytes(path, 0, 1) == null) { return refused(readProblem(path)); }
    let name = path.substring(top.length);
    // Deux paquets peuvent avoir chacun leur « style.css ».
    return InsideFile { path: path, name: if (from.home.rank == 0) name else ".paquets/${from.home.rank}/${name}" };
}

private method(string) folderText(path: string) { return if (path == "") "" else path + "/"; }

private method(string) hintFor(written: string, top: string, folder: string) {
    if (written.contains("\\")) { return "\nSolution : sépare les dossiers par « / »."; }
    if (let real = otherCase(folder, written)) { return caseHint(real, "inside(\"${real}\")"); }
    if (folder != "" && fileExists(top + written)) {
        let steps = shortPath(folder).substring(top.length).split('/').map(x => "..").join("/");
        return "\nPourquoi : le chemin part du dossier de ce fichier .gp.\nSolution : écris « ${steps}/${written} ».";
    }
    return "";
}

// Ajoute ces fichiers à la fin de cet exécutable. Renvoie ce qui l'en a empêché.
// Windows refuse un exécutable qui ne finit pas par un bloc entier de 512 octets (Wine, lui, l'accepte) ; Linux n'y regarde pas.
method(string?) carry(files: Carried[], exe: string) {
    for (let f in files) {
        var at = 0;
        while (at < f.size) {
            let bytes = readBytes(f.path, at, min(PIECE, f.size - at)) ?? return readProblem(f.path);
            if (bytes.length == 0) { return "« ${f.path} » a changé pendant la construction du programme.\nSolution : recommence."; }
            if (!appendBytes(exe, bytes)) { return cannotWrite(exe); }
            at += bytes.length;
        }
        if (!appendBytes(exe, [0; carriedRoom(f.size) - f.size])) { return cannotWrite(exe); }
    }
    let over = files.map(f => carriedRoom(f.size)).sum() % 512;
    if (over > 0 && !appendBytes(exe, [0; 512 - over])) { return cannotWrite(exe); }
    return null;
}

test "ajoute les fichiers emportés, chacun suivi d'octets nuls" {
    let folder = createTempFolder()!;
    writeFile("${folder}/a", "1234567890abcdef");
    writeFile("${folder}/b", "");
    writeFile("${folder}/exe", "E");
    check(carriedRoom(0) == 16);
    check(carriedRoom(15) == 16);
    check(carriedRoom(16) == 32);
    let a = Carried { path: "${folder}/a", size: 16 };
    check(carry([a, Carried { path: "${folder}/b", size: 0 }, a], "${folder}/exe") == null);
    check(readFile("${folder}/exe") == "E1234567890abcdef${"".alignLeft(32, '\0')}1234567890abcdef${"".alignLeft(16 + 512 - 80, '\0')}");
}

test "refuse un fichier qui a raccourci, ou disparu, depuis qu'il a été vérifié" {
    let folder = createTempFolder()!;
    writeFile("${folder}/a", "123");
    check(carry([Carried { path: "${folder}/a", size: 4 }], "${folder}/exe")!.contains("a changé pendant la construction"));
    check(carry([Carried { path: "${folder}/b", size: 4 }], "${folder}/exe")!.contains("Je ne trouve pas le fichier"));
}
