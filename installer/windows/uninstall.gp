// Retire Gallop, et tout ce que son installateur a ajouté. Ce programme est dans le dossier de Gallop.
import place;
import system;

method(int) main(args: string[]) {
    let isYes = args.contains("--yes") || args.contains("-y");
    let unknown = args.find(a => a != "--yes" && a != "-y");
    if (unknown != null) { return fail("option inconnue « ${unknown} » ; il n'y a que --yes, pour ne pas être interrogé"); }
    let me = programPath();
    let folder = parentOf(me);
    let n = notesOf(folder) ?? return fail("Gallop n'a pas été installé dans ${shown(folder)} par son installateur");
    if (!isYes) {
        if (!hasKeyboard()) { return fail("personne ne peut répondre ici ; ajoutez --yes pour retirer Gallop sans question"); }
        if (!agrees("Retirer ${n.version} de ${shown(folder)} ?")) { println("Rien n'a été retiré."); return 0; }
    }
    leaveFolder(getEnv("TEMP") ?? "C:/");
    eraseOld();
    try {
        if (n.hasExtension && codeAccepts(["--uninstall-extension", EXTENSION])) { println("  ✓ extension de VS Code retirée"); }
        if (n.hasPath) { leavePath(folder, n.isNewPath); }
    } catch (e: SetupError) { println("  ! ${e.message} ; retirez vous-même ${shown(folder)} de « Path »"); }

    eraseFiles(folder, n.files.filter(f => f != UNINSTALLER));
    eraseSettings(APPLICATION);
    deleteFile("${folder}/${NOTES}");
    moveAway(me);
    let folders = n.folders.copy();
    folders.sortDownBy(d => d.length);              // le plus profond d'abord
    for (let d in folders) { deleteFolder(d); }     // refusé s'il contient encore quelque chose
    println("${n.version} est retiré de ${shown(folder)}.");
    if (folderExists(folder)) { println("Il y reste des fichiers qui ne viennent pas de l'installateur, ou qui servent encore."); }
    return 0;
}

method leavePath(folder: string, isNew: bool) {
    let path = readSetting(VARIABLES, "Path") ?? return;
    if (!hasFolder(path.text, folder)) { return; }
    let left = withoutFolder(path.text, folder);
    if (left == "" && isNew) { eraseSetting(VARIABLES, "Path"); } else { writeSetting(VARIABLES, "Path", path with { text: left }); }
    tellPrograms();
    println("  ✓ dossier retiré de « Path »");
}
