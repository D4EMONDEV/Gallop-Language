// Préparer un shader pour la carte graphique. Ce fichier sert à scene.gp et à card.gp : un programme n'en a pas besoin.
import scene;

private let READY_MADE = 0x07230203;        // les quatre premiers octets d'un fichier .spv

// À quoi sert un shader déjà préparé : « OpEntryPoint » dit s'il place des coins (0), colorie (4) ou calcule (5).
method(int) stageOf(code: int[]) {
    var at = 20;
    while (at < code.length) {
        let head = code.littleIntAt(at, 4);
        if (head & 0xFFFF == 15) { return code.littleIntAt(at + 4, 4); }
        at += max(head >> 16, 1) * 4;
    }
    return -1;
}

// Ce que contient ce fichier .spv, ou ce que « glslc » fait de ce fichier en GLSL.
method(int[]) prepared(path: string, stage: string) {
    let bytes = readBytes(path) ?? throw SceneError { message: "impossible de lire « ${path} »" };
    if (bytes.length >= 20 && bytes.length % 4 == 0 && bytes.littleIntAt(0, 4) == READY_MADE) { return bytes; }
    if (path.endsWith(".spv")) { throw SceneError { message: "« ${path} » n'est pas un shader préparé" }; }

    let kit = getEnv("VULKAN_SDK");
    let command = if (kit == null) "glslc" else "${kit}/bin/glslc";
    let folder = createTempFolder() ?? throw SceneError { message: "impossible de créer un dossier provisoire" };
    let made = "${folder}/shader.spv";
    let all = [inside("scene.glsl"), inside("move.glsl"), inside("corner.glsl"), inside("frame.glsl")];
    let help = fullPath(all[0]) ?? "";
    let code = runProgram(command, ["-O", "--target-env=vulkan1.3", "-fshader-stage=${stage}", "-I", help.substring(0, help.lastIndexOf("/")!), path, "-o", made]);
    if (code == null) {
        throw SceneError { message: "pour préparer « ${path} », il faut la commande « glslc » : le paquet du même nom sur Ubuntu et Debian" };
    }
    if (code != 0) { throw SceneError { message: "« glslc » n'a pas pu préparer « ${path} » : il en dit la raison ci-dessus" }; }
    return readBytes(made) ?? throw SceneError { message: "« glslc » n'a rien écrit pour « ${path} »" };
}
