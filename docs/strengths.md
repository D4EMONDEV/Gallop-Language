---
titre : Forces et faiblesses
résumé : Ce que Gallop fait bien et ce qu'il fait moins bien, surtout pour la mémoire et la vitesse, avec des mesures.
---

# Forces et faiblesses

Aucun langage n'est bon partout. Cette page dit où Gallop est fort, où il l'est moins, et pourquoi. Elle parle surtout de la [mémoire](#la-mémoire) et de la
[vitesse](#la-vitesse).

Les mesures datent du 30 décembre 2026. Elles sont prises sur un ordinateur portable (Intel i5-1135G7, Ubuntu 26.04), branché et au repos.

| | Ses forces | Ses faiblesses |
|---|---|---|
| [Mémoire](#la-mémoire) | rien à rendre soi-même ; pas d'accès à un objet disparu ; deux tâches ne se gênent jamais | deux objets qui se retiennent l'un l'autre restent en mémoire ; du code C peut tout casser |
| [Vitesse](#la-vitesse) | proche de C et de Rust sur des programmes écrits simplement ; démarre aussitôt | vérifier les calculs coûte cher dans une petite boucle, comme celles qui traitent une image |
| [Erreurs](#ce-qui-arrête-un-programme) | un message en français, avec la ligne et souvent la solution | un indice faux arrête tout le programme, même un serveur |
| [Le reste](#le-reste) | un seul fichier à donner ; fenêtres, réseau, JSON et sons font partie du langage | né en décembre 2026 ; quinze paquets ; ni Mac, ni téléphone |

## La mémoire

### Qui range ?

Un programme crée sans cesse des objets, des textes et des tableaux. Il faut rendre leur place quand ils ne servent plus. En C, c'est à vous de le faire. En Java, en C# et en
JavaScript, un « ramasse-miettes » passe de temps en temps. En Rust, le compilateur le décide d'avance, et demande de l'aider.

Gallop **compte**. Chaque objet sait combien de variables, de champs et de tableaux le désignent. À zéro, il disparaît, tout de suite :

```gallop
class Ballon {
    let couleur: string;
    destructor() { println("le ${couleur} s'envole"); }
}

method main() {
    var a = Ballon { couleur: "rouge" };
    let b = a;                            // deux noms, un seul ballon
    a = Ballon { couleur: "bleu" };       // « b » tient encore le rouge
    a = Ballon { couleur: "vert" };       // plus personne ne tient le bleu
    println("fin de main, avec le ${b.couleur}");
}
```

```text
le bleu s'envole
fin de main, avec le rouge
le rouge s'envole
le vert s'envole
```

### Ce qui ne peut pas arriver

Ces accidents sont courants en C, et beaucoup de failles de sécurité viennent d'eux. Gallop est fait pour qu'aucun n'arrive dans un programme qui n'appelle pas de C :

| L'accident | Pourquoi il n'arrive pas |
|---|---|
| se servir d'un objet déjà effacé, ou l'effacer deux fois | un objet reste tant que quelque chose le désigne, et personne ne l'efface à la main |
| lire ou écrire à côté d'un tableau | chaque indice est vérifié ; le programme s'arrête avant |
| utiliser `null` comme si c'était un objet | seul un type avec `?` peut être `null`, et le compilateur oblige à le tester |
| lire une variable jamais remplie | le compilateur la refuse |
| prendre un objet pour un autre | on ne retrouve sa vraie classe qu'en la [vérifiant](decisions.md#retrouver-la-classe), avec `is` ou `match` |
| un nombre qui dépasse et devient faux | le calcul [arrête le programme](decisions.md#un-nombre-trop-grand) |
| deux tâches qui changent la même chose | chaque tâche [travaille sur une copie](decisions.md#une-tâche-travaille-sur-une-copie) |
| des appels sans fin qui débordent | un message dit [quelle méthode s'appelle sans fin](decisions.md#une-méthode-qui-sappelle-sans-fin) |

### Ce qui plaît moins

**Deux objets qui se retiennent l'un l'autre ne disparaissent jamais.** Chacun attend que l'autre le lâche. Ce n'est pas dangereux, mais leur place est perdue jusqu'à la fin du
programme. Un ramasse-miettes, lui, les trouverait. En Gallop, il faut écrire `weak` d'un côté : ce champ désigne sans retenir, et devient `null` quand l'objet disparaît.

```gallop
class Dossier {
    let nom: string;
    let enfants: Dossier[] = [];
    weak var parent: Dossier? = null;     // sans « weak », les deux dossiers resteraient
}

method main() {
    let photos = Dossier { nom: "Photos" };
    photos.enfants.push(Dossier { nom: "Été", parent: photos });
    println(photos.enfants[0].parent?.nom ?? "aucun");
}
```

```text
Photos
```

`gallop run --leak-check` montre les oublis, et [quels champs les causent](decisions.md#trouver-une-fuite).

**Un objet prend plus de place que ce qu'il contient.** Il faut au moins 16 octets de plus, pour son compte et son type :

| | Octets |
|---|---:|
| une `struct` de deux `int`, dans un tableau | 16 |
| un objet de deux `int` | 32, et 8 à chaque endroit qui le désigne |
| un texte de trois lettres | 32, et 8 de même |
| un texte de douze lettres | 48, et 8 de même |
| une clé et une valeur `int`, dans un grand dictionnaire | 36 environ |

**La place des petits objets n'est rendue au système qu'à la fin.** Elle ressert pour les suivants, mais un programme qui a eu besoin de 180 Mo un instant les garde ensuite.

**Une grande structure disparaît d'un coup.** Gallop ne fait jamais de pause pour ranger. Mais oublier un arbre d'un million d'objets prend 12 millièmes de seconde, à ce moment-là : dans un
jeu, cela se verrait presque.

**Donner beaucoup de données à une tâche les recopie.** C'est ce qui la rend sûre. Recopier mille textes prend 60 millionièmes de seconde ; des centaines de milliers se sentent.

**Une bibliothèque écrite en C échappe à tout cela.** Un bloc [`extern`](decisions.md#appeler-du-c) appelle du code que Gallop ne peut pas vérifier. S'il se trompe, il peut abîmer la mémoire de tout le programme.

### Comment on le vérifie

- Un essai fait disparaître des valeurs [de treize façons](../tests/ok/memoire_malmenee.gp) pendant que l'on s'en sert : vider un tableau que l'on parcourt, remplacer un champ que l'on lit...
- Tous les essais repassent avec [un moteur piégé](../tests/moving.gp) : les tableaux y déménagent sans cesse, et la mémoire rendue est remplie de déchets. Une adresse gardée trop
  longtemps se voit alors aussitôt.
- Des programmes [inventés au hasard](../tests/hasard_comptes.py) comparent le vrai compte des objets à celui que le compilateur a simplifié.
- Ces trois essais repassent à chaque envoi sur GitHub, sur un processeur x86-64 et sur un ARM64.

**Ce n'est pas une preuve.** Le moteur est jeune, et ces essais y trouvent encore des fautes. Deux exemples de la fin de décembre 2026, corrigés depuis : sur ARM64, un programme avec des tâches pouvait
lire une mauvaise adresse ; sous Windows, deux tâches dont la pile débordait ensemble se prenaient l'une pour l'autre. Les [nouveautés](news.md) le disent chaque fois.

## La vitesse

### Où il en est

Huit petits programmes, écrits de la façon habituelle dans chaque langage. Gallop vaut 1 ; 2 veut dire deux fois plus de temps.

| | En moyenne |
|---|---:|
| **Gallop** | **1** |
| C | 1,15 |
| Rust | 1,19 |
| Java | 1,84 |
| C# | 1,87 |
| JavaScript | 3,26 |
| PHP | 12,7 |
| Python | 17,7 |

Gallop n'est pas « plus rapide que C » pour autant. Il gagne largement deux de ces programmes, et cela tire sa moyenne :

- **le tri** : 0,10 s contre 0,49 en C et 0,19 en Rust, car `t.sort()` range les nombres chiffre par chiffre, sans les comparer ;
- **les petits objets** : 0,14 s contre 0,26 en C et 0,43 en Rust, car il leur garde des places toutes prêtes.

Un programme C ou Rust écrit exprès pour aller vite ferait mieux. Le [tableau complet](decisions.md#vitesse) donne les dix programmes, et `make benchmarks` refait les mesures chez vous.

Il est aussi rapide avant même de travailler :

| | |
|---|---:|
| démarrer « Bonjour » | 0,1 ms |
| le compiler | 43 ms |
| sa taille, sans rien d'autre à installer | 16 Ko |
| compiler [Mon budget](../applications/budget) et ses paquets | 0,3 s |
| compiler Gallop lui-même, 48 000 lignes | 2,6 s |

### Où il est derrière

| | Gallop | Le meilleur | Pourquoi |
|---|---:|---:|---|
| flouter une image, six fois | 50 ms | Rust, 25 ms | treize additions et multiplications vérifiées pour chaque point |
| la même, dont la taille est dans un objet | 74 ms | de même | les indices aussi, car un champ peut contenir n'importe quel nombre |
| `map`, `filter` et `sum`, à la suite | 0,07 s | Rust, 0,04 s | Gallop fait un vrai tableau à chaque étape |
| les planètes, calcul à virgule | 0,11 s | Rust, 0,07 s | Rust calcule deux nombres à la fois dans [plus de cas](decisions.md#deux-nombres-à-la-fois) |
| produit de matrices | 0,19 s | C, 0,13 s | chaque ligne d'un `double[][]` est un objet à part, qu'il faut lire avant ses nombres |
| lire et découper un fichier | 0,14 s | C et Rust, 0,10 s | chaque morceau devient un texte à part ; Rust montre seulement où il est |
| la mémoire de deux millions de mots | 180 Mo | Rust, 51 Mo | de même |

**Vérifier chaque calcul est ce qui coûte le plus.** Pour neuf des dix programmes du tableau complet, cela ne se voit pas. Mais une petite boucle qui ne fait presque que calculer des indices
peut prendre jusqu'à deux fois plus de temps. Rust, d'habitude, ne vérifie pas ces calculs ; quand on le lui demande, son flou passe de 25 à 44 ms. Gallop préfère s'arrêter
que se tromper, et `wrap(...)` permet de choisir autrement, là où il le faut : voir juste après.

**Mais il ne vérifie pas pour rien.** Dans `grille[y * largeur + x]`, le compilateur cherche, dans tout le programme, entre quels nombres restent `y`, `largeur` et `x`. Si le calcul ne peut pas dépasser, il
[n'est plus vérifié](decisions.md#ce-qui-ne-peut-pas-dépasser). C'est ainsi qu'un sudoku difficile est résolu en 1,08 s, contre 1,28 en Rust. Ce qui vient d'un champ, d'un tableau ou d'un fichier reste
inconnu, et donc vérifié.

### Écrire un programme rapide

La façon la plus simple d'écrire est presque toujours la bonne. Quand un calcul est vraiment long, ceci compte :

- **Parcourir un tableau dans l'ordre où il est rangé.** C'est ce qui rapporte le plus. Ce produit de matrices prend 186 ms avec les boucles dans l'ordre `i`, `j`, `k`, et 34 ms ainsi :

  <!-- avec: let n = 2; -->
  <!-- avec: let a = [[1.0, 2.0], [3.0, 4.0]]; let b = [[5.0, 6.0], [7.0, 8.0]]; let c = [[0.0, 0.0], [0.0, 0.0]]; -->
  ```gallop
  for (let i in 0..<n) {
      for (let k in 0..<n) {
          let x = a[i][k];
          for (let j in 0..<n) { c[i][j] += x * b[k][j]; }   // toute une ligne à la fois
      }
  }
  ```

- **Écrire `wrap(...)` autour du calcul d'une très petite boucle**, une fois le programme juste. Rien n'y est plus vérifié, sauf que l'indice est bien dans le tableau. Le flou
  d'une image dont la taille est dans un objet passe alors de 74 à 45 ms :

  <!-- avec: let image = [0; 25]; let largeur = 5; let i = 1; let j = 1; let a = 0; let b = 0; var v = 0; -->
  ```gallop
  v = wrap(v + image[(j + b) * largeur + i + a]);
  ```

  En échange, [un nombre trop grand](decisions.md#un-nombre-trop-grand) y devient faux sans que rien ne le dise.
- **Partager un long calcul entre les processeurs.** `t.parallelMap(x => ...)` s'écrit comme `t.map(...)`. Sur cet ordinateur, qui a quatre cœurs, un calcul qui ne fait que compter va cinq fois plus vite.
- **Préférer une `struct` pour une petite valeur**, comme un point ou une couleur. Dans un tableau, un point de deux `int` prend 16 octets au lieu de 40, et parcourir ces points prend un tiers de temps en moins.
- **Lire un gros fichier au fil de l'eau**, avec `for (let ligne in readLines(chemin)!)` : 3 Mo de mémoire pour un fichier de 83 Mo.
- **Ne pas mesurer avec `--debug`**, qui laisse tout tel quel pour que l'on puisse suivre le programme pas à pas.

Pour savoir où passe le temps : `let debut = clock();`, puis `println(clock() - debut);`.

## Ce qui arrête un programme

Un fichier absent ou une page qui ne répond pas sont des choses qui arrivent : le programme reçoit `null`, ou une [exception](decisions.md#exceptions) qu'il peut attraper.

Un indice faux, une division par zéro ou un nombre trop grand sont des fautes dans le programme. Il s'arrête alors aussitôt, et dit où :

<!-- fichier: notes.gp -->
```gallop
method main() {
    let notes = [12, 15, 9];
    for (let i in 0..notes.length) { println(notes[i]); }
}
```

```console
$ gallop run notes.gp
12
15
9
╭─ Erreur ── notes.gp:3:46
│
│  for (let i in 0..notes.length) { println(notes[i]); }
│                                           ^^^^^^^^
│  La place 3 n'existe pas : le tableau a 3 éléments, de 0 à 2.
╰─
```

- **La force** : le programme ne continue pas comme si de rien n'était, et l'on sait aussitôt quelle ligne corriger.
- **La faiblesse** : cela ne se rattrape pas. Si une seule page d'un serveur a une telle faute, le visiteur qui la demande arrête le serveur entier. Il faut donc le faire relancer par le système, et
  vérifier ce que l'on reçoit. Rust ne voit pas non plus un indice faux avant de lancer le programme, mais laisse les autres tâches continuer.

## Le reste

**Ses forces :**

- **Un seul fichier à donner.** Le programme se lance sans rien installer sous Linux, et [sous Windows](decisions.md#pour-windows) aussi, à partir du même code. Une fenêtre demande une
  [bibliothèque de plus](decisions.md#ce-quil-faut-sur-lordinateur) sous Linux.
- **Beaucoup de choses sans rien importer** : fichiers, dates, JSON, réseau, fenêtres, sons, tâches. Voir la [bibliothèque standard](library.md).
- **Des messages en français**, qui disent quoi écrire à la place.
- **Il est écrit en lui-même.** Son compilateur, son moteur et presque tous ses paquets sont entièrement en Gallop : chacun peut les lire.

**Ses faiblesses :**

- **Il est tout jeune.** Il est né le 22 décembre 2026. Il a très peu servi en dehors de ses propres programmes, et le langage peut encore changer avant la version 1.
- **Il a quinze [paquets](https://gallop-packages.darklash.fr).** Python ou Rust en ont des centaines de milliers. Ce qui manque est à écrire, ou à prendre [en C](decisions.md#appeler-du-c).
- **Il ne marche pas partout** : ni sur un Mac, ni sur un téléphone, ni dans une page web. Sous Windows, il manque SQLite et le débogueur, et la 3D passe par le paquet `native`, qui demande `SDL3.dll` à côté du programme.
- **Peu de réponses à trouver en ligne** : pas de livre, pas de forum. Il reste ce site, les [exemples](../examples) et les [vrais programmes](../applications).

La liste précise de ce qui manque est dans [Pas encore disponible](decisions.md#pas-encore-disponible).

## Pour quoi le choisir ?

| Il convient bien à | Mieux vaut autre chose pour |
|---|---|
| apprendre à programmer, en français | un métier où l'équipe et les outils existent déjà |
| une application de bureau, un petit jeu en 2D | un grand jeu, ou une application de téléphone |
| un outil en ligne de commande, à copier d'un ordinateur à l'autre | un programme dont dépend la sécurité de quelqu'un |
| un petit site ou un petit service | un service qui ne doit jamais s'arrêter |
| un calcul long, sur des nombres et des tableaux | le traitement d'images ou de vidéos en temps réel |
