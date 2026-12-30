<p align="center">
  <img src="logo/readme.png" alt="Gallop : un cheval au galop dans un fer à cheval" width="440">
</p>

# Gallop

Langage compilé, typé statiquement, avec gestion automatique de la mémoire.
Le compilateur est écrit en Gallop, comme presque tout ce projet, et fabrique lui-même ses exécutables, sans l'aide d'un autre compilateur : pour Linux, sur un processeur
x86-64 ou [ARM64](docs/decisions.md#pour-un-processeur-arm64), et [pour Windows](docs/decisions.md#pour-windows).

**[Le site de Gallop](https://d4emondev.github.io/Gallop-Language/)** : le guide pour apprendre, la référence, [ses forces et ses faiblesses](docs/strengths.md), et [ce qu'apporte la version 0.3](docs/news.md).

```gallop
class Player {
    let name: string;
    var health: int = 100;

    method takeDamage(amount: int) {
        health -= amount;
    }
}

method main() {
    let hero = Player { name: "Épona" };
    hero.takeDamage(30);
    println("${hero.name} : ${hero.health} PV");
}
```

**Pour apprendre : [le guide](docs/guide.md)**, du premier programme à la première fenêtre. **Pour retrouver une méthode : [la bibliothèque standard](docs/library.md)**, tout ce qui s'écrit
sans rien importer.

## Forces et faiblesses

| | Ses forces | Ses faiblesses |
|---|---|---|
| Mémoire | rien à rendre soi-même ; pas d'accès à un objet disparu ; deux tâches ne se gênent jamais | deux objets qui se retiennent l'un l'autre restent en mémoire, sauf avec `weak` ; du code C peut tout casser |
| Vitesse | en moyenne au niveau de C et de Rust sur [huit petits programmes](benchmarks) ; un programme démarre en 0,1 ms | deux à trois fois plus lent que Rust dans de petites boucles, comme pour flouter une image |
| Erreurs | un message en français, avec la ligne et souvent la solution | un indice faux arrête tout le programme, même un serveur |
| Le reste | un seul fichier à donner ; fenêtres, réseau, JSON et sons font partie du langage | né en décembre 2026 ; seize paquets ; ni Mac, ni téléphone |

Les mesures, leurs raisons, et comment écrire un programme rapide : **[Forces et faiblesses](docs/strengths.md)**.

## Installer

Sur un ordinateur sous Linux, un seul fichier suffit :

```bash
sh gallop-0.3.0-linux-x86_64.sh
```

`make installer` le fabrique, dans `dist/`, et `make arm64-installer` celui d'un ordinateur à [processeur ARM64](docs/decisions.md#pour-un-processeur-arm64), comme un Raspberry Pi. Ce qu'il fait, et comment l'enlever, est dans [la référence](docs/decisions.md#installer).

## Démarrer depuis les sources

Il faut Linux et `make` (Python 3 et GCC ou Clang pour les tests, et git pour les paquets). Sur un processeur ARM64, [installez](#installer) d'abord Gallop : c'est lui qui construira le nouveau.

```bash
git clone https://github.com/D4EMONDEV/Gallop-Language.git
cd Gallop-Language
make
./gallop run examples/bonjour.gp
./gallop run examples/tour.gp
./gallop run examples/balle.gp
./gallop run examples/feu.gp
./gallop run examples/vie.gp
./gallop run examples/distributeur.gp
./gallop run examples/donjon.gp
./gallop run examples/compresse.gp README.md    # se sert de zlib, une bibliothèque écrite en C
./gallop run examples/page.gp https://example.com
./gallop run examples/scores.gp Zoé 42          # garde les scores dans scores.json
./gallop run examples/meteo.gp Lyon             # demande le temps à un site
./gallop run examples/livre.gp                  # puis ouvrir http://localhost:8080
./gallop run examples/discussion.gp Zoé         # puis, dans un autre terminal : ... discussion.gp Max localhost
./gallop run examples/fractale.gp fractale.png
./gallop run examples/pixels.gp
./gallop run examples/nature.gp docs/budget.png    # dit ce qu'est un fichier
./gallop run examples/melodie.gp air.wav           # écrit un petit air
./gallop run examples/cherche.gp parallelMap examples
./gallop run examples/calendrier.gp 2 2028
./gallop run examples/agenda.gp
./gallop run examples/ticket.gp
./gallop run examples/spectacle.gp
./gallop run examples/brouillons.gp
./gallop run examples/tombola.gp 12
./gallop run examples/annuaire.gp
./gallop run examples/course.gp
./gallop run examples/labyrinthe.gp
./gallop run examples/bataille.gp
./gallop run examples/navires.gp               # une bataille navale
./gallop run examples/reflexes.gp
./gallop run examples/horloge.gp 10 9
./gallop run examples/anniversaire.gp 1990-05-17
./gallop run examples/tableaux.gp
./gallop run examples/calculatrice.gp
./gallop run examples/aventure.gp
./gallop run examples/mots.gp
./gallop run examples/trous.gp Zoé
./gallop run examples/invitation.gp Zoé 2026-12-31
./gallop run examples/anagrammes.gp chien niche table
./gallop run examples/bulletin.gp
./gallop run examples/romains.gp 2026 XIV
./gallop test examples/romains.gp
./gallop run examples/fonctions.gp
./gallop run examples/historique.gp
./gallop run examples/fichiers.gp README.md
./gallop run examples/inventaire.gp examples
./gallop run examples/banque.gp
./gallop run examples/briques.gp
./gallop run examples/peinture.gp
./gallop run examples/diagramme.gp Lundi=12 Mardi=19 Mercredi=8
./gallop run examples/boutique.gp
./gallop run examples/verifie.gp commandes.txt
printf '4\nZoé8\nBonjour!3\nFin' | ./gallop run examples/messages.gp
(cd examples/vingt-et-un && ../../gallop run)   # un projet, qui se sert du paquet examples/cartes
(cd applications/budget && ../../gallop run exemple)    # une vraie application, avec une année inventée
(cd applications/photos && ../../gallop run exemple)    # une autre, avec des photos inventées
(cd applications/maison && ../../gallop run exemple)    # une troisième : une maison à visiter en 3D
(cd applications/echecs && ../../gallop run exemple)    # une partie d'échecs contre l'ordinateur, à finir en deux coups
(cd applications/site && ../../gallop run voir ../../docs)    # la documentation de Gallop, dans le navigateur
```

| Commande | Effet |
|---|---|
| `gallop run x.gp [arguments]` | compile et exécute |
| `gallop build x.gp -o nom` | produit un exécutable |
| `gallop build --windows x.gp` | produit [un programme pour Windows](docs/decisions.md#pour-windows), `x.exe` |
| `gallop build --arm64 x.gp` | produit [un programme pour un processeur ARM64](docs/decisions.md#pour-un-processeur-arm64), sous Linux |
| `gallop test x.gp` | lance [ses tests](docs/decisions.md#tests) et ceux des fichiers qu'il importe |
| `gallop check x.gp` | vérifie sans compiler |
| `gallop tokens x.gp` | affiche le découpage en mots et symboles |
| `gallop tree x.gp` | affiche l'arbre syntaxique du fichier |
| `gallop types x.gp` | affiche le programme avec le type de chaque expression |
| `gallop new mon-jeu` | crée un [projet](docs/decisions.md#projets-et-paquets), où `gallop run`, `test`, `build` et `check` se passent de fichier |
| `gallop search [mot]` | montre les [bibliothèques](docs/decisions.md#les-bibliothèques) du [registre](https://gallop-packages.darklash.fr) |
| `gallop add elements` | ajoute un paquet au projet, par son nom, son adresse git ou son dossier |
| `gallop remove nom`, `gallop update`, `gallop packages` | retire un paquet, les met à jour, ou en donne la liste |
| `gallop login`, `gallop publish 1.2.0` | [publie](docs/decisions.md#publier-un-paquet) une version de son propre paquet |
| `gallop lsp`, `gallop debug` | répondent à un [éditeur de texte](#dans-vs-code), qui les lance lui-même |

Avec `--windows`, elle fait un `.exe` à donner à quelqu'un qui a Windows 10 ou 11, sans rien à installer là-bas. La commande elle-même marche sous Linux et [sous Windows](docs/decisions.md#la-commande-gallop-sous-windows) :
`make windows-installer` fabrique [un installateur](docs/decisions.md#installer-sous-windows), un seul fichier à lancer d'un double-clic, et `make windows-archive` une archive à
déballer. À chaque envoi, tout cela est essayé sur un vrai Windows. Avec `--arm64`, elle fait un programme pour un ordinateur sous Linux à processeur ARM64, où la commande marche aussi ; c'est essayé sur un vrai également.

Avec `run`, les options se placent avant le fichier. `--debug` permet de déboguer le source `.gp`
[dans gdb](docs/decisions.md#chercher-une-erreur-avec-gdb) ; dans VS Code, un bouton suffit. `--leak-check` signale les objets jamais libérés et ce qui les retient. `make install` copie `gallop` dans
`~/.local/bin`.

## De vrais programmes

[« Mon budget »](applications/budget) est une application de bureau entièrement écrite en Gallop : ce que l'on gagne, ce que l'on dépense, et où part l'argent.

![Un mois de Mon budget](docs/budget.png)

[« Mes photos »](applications/photos) range un dossier de photos par année et par mois, et trouve celles qui sont en double. Lui non plus n'a pas une ligne de C.

![L'année 2026 dans Mes photos](docs/photos.png)

[« Mes échecs »](applications/echecs) joue aux échecs contre vous, à la force que vous voulez.

![Une partie contre l'ordinateur dans Mes échecs](docs/echecs.png)

Les trois se compilent aussi pour Windows, sans une ligne à changer : `gallop build --windows`, dans leur dossier. Un programme est toujours un seul fichier, même avec des images et
des sons, qu'il [emporte](docs/decisions.md#emporter-des-fichiers) avec lui.

[« Ma maison »](applications/maison) dessine le plan d'une maison vu de dessus, s'y promène en 3D à l'heure que l'on veut, et en tire une photo où la lumière rebondit d'un mur à
l'autre. Elle se sert du paquet [scene](https://gallop-packages.darklash.fr/scene), et demande donc Linux et Vulkan.

![Le plan d'une maison dans Ma maison](docs/maison.png)

![Le salon de cette maison, le soir](docs/maison-soir.jpg)

[« Mon site »](applications/site) fait un site web à partir de simples textes, et le montre dans le navigateur pendant que l'on écrit. Le voici avec la documentation de Gallop.

![Le guide de Gallop dans Mon site](docs/site.png)

## Dans VS Code

```bash
make install install-vscode
```

Les fichiers `.gp` ont alors leurs couleurs, leurs erreurs soulignées pendant la frappe avec une correction proposée, le survol, la
définition, la complétion, les paramètres et les types affichés, et des boutons ▶ Lancer, Déboguer et ▶ Tester. Un clic dans la marge
arrête le programme à une ligne : on [avance alors pas à pas](docs/decisions.md#déboguer), en voyant les variables. F2 renomme un nom dans tout le
projet, Maj+F12 trouve ses utilisations et Ctrl+T cherche partout. Si VS Code était ouvert, relancez-le ou choisissez « Developer: Reload Window ». Le
détail, et ce qu'il faut pour un autre éditeur, est dans [la référence](docs/decisions.md#dans-un-éditeur).

## Organisation

| Dossier | Rôle |
|---|---|
| `compiler/` | le compilateur, écrit en Gallop : [ses étapes](docs/decisions.md#un-compilateur-écrit-en-gallop) ; `compiler/windows/` a ce qui change dans `gallop.exe` |
| `runtime/engine/` | le [moteur](docs/decisions.md#du-programme-au-processeur) : mémoire, textes, affichage, fichiers, réseau, dessin ; chaque programme en emporte ce qui lui sert. Ce qui change d'un système ou d'un processeur à l'autre est dans ses dossiers `linux/` et `windows/` |
| `runtime/library.gp` | la partie du langage écrite en Gallop : la date et l'heure ; ajoutée aux programmes qui s'en servent |
| `runtime/network.gp`, `runtime/graphics.gp`, `runtime/json.gp` | de même, le réseau, puis le dessin, les fenêtres et les sons, et le [JSON](docs/decisions.md#json) |
| `runtime/tasks.gp`, `runtime/server.gp` | les tâches, et le serveur web qui s'en sert |
| `bootstrap/gallop` | une version précédente du compilateur, pour [construire celle-ci](docs/decisions.md#un-compilateur-écrit-en-gallop) |
| `examples/`, `tests/` | exemples et tests |
| `benchmarks/` | [dix programmes en huit langages](benchmarks), pour mesurer la vitesse |
| `applications/` | de vrais programmes : [Mon budget](applications/budget), [Mes photos](applications/photos), [Ma maison](applications/maison), [Mes échecs](applications/echecs), [Mon site](applications/site) et le [registre](applications/registre) des paquets |
| `editors/vscode/` | l'extension VS Code |
| `logo/` | les deux dessins du logo ; `gallop run tools/logos.gp` en refait l'image du README et l'icône de l'extension |
| `installer/` | [l'installateur](docs/decisions.md#installer) |
| `tools/` | outils de construction |
| `archive/compilateur-c/` | le premier compilateur, écrit en C, qui n'évolue plus |
| `archive/essais-code-machine/` | trois essais faits avant de [se passer du C](docs/decisions.md#gallop-et-le-c) |

## Tests

```bash
make unit
make machine
make test
make test-installer
make windows
make arm64
```

`make unit` lance en quelques secondes les tests du compilateur, eux aussi écrits en Gallop, et `make machine` ceux du
[code machine](docs/decisions.md#du-programme-au-processeur). `make test` lance les uns et les autres, vérifie que le compilateur se reconstruit à l'identique, lance les programmes de `tests/`, puis met
le compilateur à l'épreuve avec des programmes tirés au hasard. Chaque exemple du [guide](docs/guide.md) et de la [bibliothèque standard](docs/library.md) est lancé aussi, et chaque exemple de la [référence](docs/decisions.md) est compilé.
`make windows` fabrique les mêmes programmes pour Windows et les lance avec [Wine](https://www.winehq.org), qu'il faut installer : ils doivent afficher la même chose que sous Linux. Il essaie aussi la commande `gallop.exe` et son installateur.
`make arm64` les fabrique pour un processeur ARM64 et les lance avec [QEMU](https://www.qemu.org), à installer aussi.
`make windows-tests` prépare une archive qui refait tout cela [sur un PC sous Windows](docs/decisions.md#pour-windows), d'un double-clic.

Chaque fichier de [tests/](tests) dit en tête ce qu'il vérifie et comment le lancer seul. Les principaux :

| Essai | Ce qu'il vérifie |
|---|---|
| [run.gp](tests/run.gp) | les programmes de `tests/` : ce qu'ils affichent, où ils s'arrêtent, ce que le compilateur refuse |
| [moving.gp](tests/moving.gp) | les mêmes, avec un moteur piégé qui trahit une adresse gardée trop longtemps |
| [ordre.py](tests/ordre.py) | les mêmes, dont les méthodes et les types sont mélangés |
| [guide.gp](tests/guide.gp) | les exemples et les liens de la documentation |
| [compiler.py](tests/compiler.py), [conseils.py](tests/conseils.py) | la commande `gallop` et ses messages, puis des milliers de programmes abîmés |
| [recursions.py](tests/recursions.py) | les méthodes qui s'appellent sans fin, dans une tâche ou plusieurs |
| `hasard_*.py`, comme [hasard_programmes.py](tests/hasard_programmes.py) | des programmes inventés, comparés à eux-mêmes sans optimisation ou à la réponse connue |
| [reseau.py](tests/reseau.py), [fenetre.py](tests/fenetre.py), [noms.py](tests/noms.py) | le réseau, les fenêtres, et les noms de fichiers difficiles |
| [editeur.py](tests/editeur.py), [debogueur.py](tests/debogueur.py), [debogage.py](tests/debogage.py) | `gallop lsp` et `gallop debug`, à qui ils parlent comme un éditeur, puis gdb |
| [applications.gp](tests/applications.gp), [paquets.py](tests/paquets.py), [registre.py](tests/registre.py), [libraries.gp](tests/libraries.gp) | les vrais programmes, les projets, le registre et ses paquets |
| [windows.py](tests/windows.py), [commande_windows.py](tests/commande_windows.py), [installateur_windows.py](tests/installateur_windows.py), [arm64.py](tests/arm64.py) | les mêmes programmes sous Windows et sur un processeur ARM64 |

À chaque envoi, GitHub refait tout cela sous Linux, sur un processeur x86-64 et sur un vrai ARM64, puis lance ces programmes, `gallop.exe` et son installateur sur un vrai Windows : voir
[tests.yml](.github/workflows/tests.yml) et [les derniers résultats](https://github.com/D4EMONDEV/Gallop-Language/actions/workflows/tests.yml). `make check-libraries` essaie en plus les
[bibliothèques](docs/decisions.md#les-bibliothèques), qu'il prend en ligne.

Après un changement du langage, `make bootstrap` adopte la nouvelle version pour les prochaines constructions.

## Documentation

- [Apprendre Gallop](docs/guide.md) : un guide qui part de zéro, avec un aide-mémoire
- [Bibliothèque standard](docs/library.md) : chaque méthode et chaque type que Gallop fournit, par sujet
- [Référence](docs/decisions.md) : ce que fait chaque partie du langage, dans le détail, et [comment choisir](docs/decisions.md#quand-deux-écritures-conviennent) entre deux écritures
- [Forces et faiblesses](docs/strengths.md) : ce que vaut Gallop, surtout pour la mémoire et la vitesse, avec des mesures
- [Nouveautés](docs/news.md) : ce que chaque version a apporté
- [Spécification 0.1](docs/specification-0.1.md) : le texte de départ, et [ce qu'il est devenu](docs/decisions.md#depuis-la-spécification)

## Licence

Gallop est distribué sous [licence MIT](LICENSE) : chacun peut l'utiliser, le modifier et le redistribuer, même dans un produit payant,
en gardant le texte de cette licence et le nom de son auteur.

Les programmes que vous écrivez en Gallop sont à vous. Un exécutable emporte un peu du code de Gallop, celui qui le fait tourner : vous
pouvez le distribuer sous la licence de votre choix, sans joindre celle de Gallop.
