// Le choix d'un fichier dans un programme Windows, avec la vraie fenêtre du système : tests/fenetre.py y tape au clavier.
method dit(quoi: string, chemin: string?) { println("${quoi} : ${chemin ?? "rien"}"); }

method main(args: string[]) {
    let w = Window("Essai du choix", 200, 100);
    w.show();
    dit("fichier", w.chooseFile());
    dit("renonce", w.chooseFile());
    dit("json", w.chooseFile(["json", ".csv"]));
    dit("nouveau", w.chooseNewFile("${args[0]}/neuf.json"));
    dit("dossier", w.chooseFolder());
    dit("dossier", w.chooseFolder());
    w.show();
    println(w.isOpen());
}
