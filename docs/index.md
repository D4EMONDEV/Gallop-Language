---
résumé : Gallop, un langage de programmation compilé dont le compilateur est écrit en Gallop.
---

<img src="embleme.webp" alt="Un cheval au galop dans un fer à cheval" width="280" height="262">

# Gallop

Un langage de programmation compilé, où les types sont vérifiés et où la mémoire s'occupe d'elle-même. Son compilateur est écrit en Gallop, et fabrique
directement des programmes pour Linux et pour Windows.

```gallop
struct Livre {
    titre: string;
    pages: int;
}

method main() {
    let livres = [
        Livre { titre: "Candide", pages: 176 },
        Livre { titre: "Germinal", pages: 591 }
    ];
    for (let l in livres.filter(l => l.pages < 300)) {
        println("À lire ce soir : ${l.titre}");
    }

    let notes = readFile("notes.txt") ?? return;   // sans ce fichier, on s'arrête là
    println("${notes.split('\n').length} lignes de notes");
}
```

- **[Apprendre](guide.md)** : le guide, du premier programme à la première fenêtre
- **[Bibliothèque standard](library.md)** : tout ce que l'on peut écrire sans rien importer, un chapitre par sujet
- **[Référence](decisions.md)** : ce que fait chaque partie du langage, et pourquoi
- **[Forces et faiblesses](strengths.md)** : ce que Gallop fait bien et moins bien, surtout pour la mémoire et la vitesse
- **[Des exemples](../examples)** : une cinquantaine de petits programmes, à lire et à changer
- **[Nouveautés](news.md)** : ce qu'apporte la version 0.3
- **[Des paquets](https://gallop-packages.darklash.fr)** : du code déjà écrit, à ajouter à un projet avec `gallop add`

## Ce qu'il sait faire

Un programme Gallop lit et écrit des fichiers, parle à Internet, répond à un navigateur, dessine dans une fenêtre, joue des sons et fait plusieurs choses à la
fois : tout cela fait partie du langage, et se trouve dans sa [bibliothèque standard](library.md). Il devient un seul fichier, avec ses [images et ses sons](decisions.md#emporter-des-fichiers), que l'on peut copier sur un autre ordinateur, même [sous Windows](decisions.md#pour-windows) ou sur [un Raspberry Pi](decisions.md#pour-un-processeur-arm64) :

```bash
gallop build jeu.gp              # jeu, pour Linux
gallop build --windows jeu.gp    # jeu.exe, pour Windows
gallop build --arm64 jeu.gp      # jeu, pour Linux sur un processeur ARM64
```

![Mon budget, un programme écrit en Gallop](budget.png)

« Mon budget », « Mes photos », « Ma maison », « Mes échecs » et ce site lui-même sont faits [en Gallop](../applications).

## Ce qu'il vaut

- **La mémoire s'occupe d'elle-même**, sans pause : un objet disparaît dès que plus rien ne le désigne. En échange, deux objets qui se retiennent l'un l'autre restent, sauf si l'on écrit `weak`.
- **Il est rapide** : en moyenne au niveau de C et de Rust sur huit petits programmes. Mais vérifier chaque calcul le ralentit dans de petites boucles, comme celles qui traitent une image.
- **Il est tout jeune**, avec seize paquets et peu d'habitués.

Le détail, les mesures et les raisons sont dans [Forces et faiblesses](strengths.md).

## L'essayer

La commande `gallop` marche sous Linux, et [sous Windows](decisions.md#installer-sous-windows), où elle est encore toute neuve. Pour la construire sous Linux, avec un processeur x86-64, il faut `git` et `make` ([avec un ARM64](decisions.md#installer), un installateur) :

```bash
git clone https://github.com/D4EMONDEV/Gallop-Language.git
cd Gallop-Language
make
./gallop run examples/tour.gp
```

Gallop est libre, sous [licence MIT](../LICENSE).
