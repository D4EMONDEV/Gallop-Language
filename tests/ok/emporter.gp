// Des fichiers rangés dans l'exécutable : readFile, readLines et readBytes les lisent là où ils sont ; pour le reste, le programme les sort
// dans un dossier provisoire.
import emporter.lire;

method(int) sizes(i: int) {
    let path = inside("emporter/images/brut.bin");
    if (i % 5 == 0) { deleteFile(path); }           // une autre tâche peut l'avoir effacé : inside le remet
    return readBytes(inside("emporter/images/brut.bin"))!.length;
}

method main() {
    println(readFile(inside("emporter/lignes.txt"))!.length);       // sans la marque du début
    println(readLines(inside("emporter/lignes.txt"))!);
    println("[${readFile(inside("emporter/vide.txt"))!}] ${readLines(inside("emporter/vide.txt"))!} ${readBytes(inside("emporter/vide.txt"))!}");
    println(brut());
    println(readBytes(inside("emporter/images/brut.bin"), 1, 2)!);
    println(readBytes(inside("emporter/images/brut.bin"), 3, 20)!);
    println(readBytes(inside("emporter/images/brut.bin"), 30, 20)!);

    // Un chemin comme un autre
    let path = note();
    println(path.contains("gallop-") && path.endsWith("/emporter/note.txt"));
    println(path == inside("./emporter/images/../note.txt"));
    println(readFile(path)!.trim());
    println(fileSize(inside("emporter/images/brut.bin"))!);
    println(fileExists(inside("emporter/vide.txt")));

    // Effacé ou changé, il est remis comme il était.
    println(deleteFile(path));
    println(fileExists(note()));
    writeFile(path, "autre chose");
    println(readFile(note())!.trim());
    println(readFile(inside("emporter/note.txt"))!.trim());

    let tasks: Task<int>[] = [];
    for (let i in 1..20) { tasks.push(start(() => sizes(i))); }
    println(tasks.map(t => t.wait()).sum());
}
