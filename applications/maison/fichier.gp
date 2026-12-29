// Le fichier où la maison est gardée.
import documents;
import modele;
import paths;

method(Document<Maison>) fichierDe(chemin: string?) { return Document<Maison> { path: chemin, version: VERSION }; }

// Là où les applications rangent ce qui appartient à l'utilisateur.
method(string) fichierHabituel() { return "${dataFolder("maison")}/maison.json"; }
