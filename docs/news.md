---
titre : Nouveautés
résumé : Ce que chaque version de Gallop a apporté.
---

# Nouveautés

## Depuis la 0.3.0

Gallop aide mieux celui qui se trompe, et un calcul entre des `int` ne donne plus un nombre faux sans le dire.

- **[Un `int` trop grand](decisions.md#un-nombre-trop-grand)** arrête le programme, avec sa ligne et les deux nombres : « 21 * 2432902008176640000 est trop grand pour un « int ». » Avant, le calcul
  repartait du plus petit nombre, et le programme continuait avec un résultat faux.
- **`wrap(...)`** est nouveau : `h = wrap(h * 31 + n);` laisse ce calcul dépasser, pour les programmes qui le veulent, comme ceux qui calculent une empreinte. **Si l'un des vôtres comptait dessus, il
  s'arrêtera maintenant à cette ligne** : il suffit d'y écrire `wrap`.
- Cela [coûte peu](decisions.md#des-calculs-vérifiés) : rien ou presque dans la plupart des programmes, d'un à quatre dixièmes de temps en plus pour une méthode qui ne fait que s'appeler elle-même, et jusqu'à deux
  fois plus dans les petites boucles qui ne font qu'additionner ou multiplier des entiers. `wrap(...)` y rend toute la vitesse.
- **[Un calcul qui ne peut pas dépasser](decisions.md#ce-qui-ne-peut-pas-dépasser)** n'est plus vérifié. Le compilateur le prouve lui-même en regardant tout le programme : il n'y a rien à écrire. Flouter une
  image va deux fois plus vite, et résoudre un sudoku difficile, une fois et demie.
- **[Les petites boucles](decisions.md#de-petites-boucles-et-des-textes-plus-légers)** dans une grande vont jusqu'à deux fois et demie plus vite, comme celles qui comptent les voisins d'une case, et chercher dans un long texte, quatre fois.
- **Un petit texte prend moins de mémoire** : environ un cinquième de moins pour un tableau de mots. En échange, un seul texte ne peut plus dépasser 4 Go.
- **[Une méthode qui s'appelle sans fin](decisions.md#une-méthode-qui-sappelle-sans-fin)** est nommée, avec sa ligne. Avant, le message parlait seulement de mémoire interdite.
- **[Ce qui est permis mais étrange](decisions.md#ce-que-gallop-trouve-étrange)** est signalé : une division entre deux `int` rangée dans un `double`, une condition toujours vraie, un élément
  retiré pendant qu'on parcourt son tableau.
- **[Les habitudes d'un autre langage](decisions.md#les-habitudes-dun-autre-langage)** donnent ce qu'il faut écrire à la place, comme `let n = 3;` pour `int n = 3;`.
- Une accolade oubliée montre celle qui reste ouverte, et une accolade en trop le dit.
- **Un cinquième vrai programme**, [« Mes échecs »](../applications/echecs), joue aux échecs contre vous. Il existe aussi pour Windows.
- Deux sortes de lignes, qui n'étaient jamais justes, sont maintenant refusées : un calcul que personne ne garde, comme `s.trim();`, et une place négative, comme `t[-1]`.
- **Une classe avec une méthode générique** pouvait arrêter le compilateur : il oubliait les méthodes génériques dont se servaient les méthodes écrites avant elle, comme `fromJson<Joueur>(...)`. C'est corrigé.
- **[Un paquet rangé en plusieurs fichiers](decisions.md#un-paquet-en-plusieurs-fichiers)** s'importe d'une seule ligne : son auteur écrit `shows = ["scene", "maths.space"]` dans `gallop.toml`. Rien ne change dans le langage.
- **`%` marche aussi entre des nombres à virgule** : `370.5 % 360` vaut `10.5`, et `angle %= 360;` ramène un angle dans un tour. [Le résultat est exact](decisions.md#calcul).
- **[Une méthode d'une classe](decisions.md#surcharge)** ne cache plus celles qui portent le même nom ailleurs, dans Gallop ou dans le projet, si le nombre d'arguments n'est pas le même : avec sa propre méthode `start()`, une classe lance
  encore une tâche par `start(() => ...)`. S'il est le même, le message dit laquelle est cachée, et comment l'appeler.
- **[Une bibliothèque qui plante](decisions.md#nommer-la-bibliothèque)** est nommée, avec la ligne qui l'appelle, et ce que le programme avait affiché n'est plus perdu.
- **[Suivre un programme pas à pas](decisions.md#déboguer)** marche aussi sous Windows, dans VS Code : points d'arrêt, valeurs, tâches et erreurs, comme sous Linux.
- Le débogueur ne s'arrête plus quand un très petit nombre se trouve sur la pile, pendant qu'une fonction du C travaille.
- **[Une fonction dont on n'a que l'adresse](decisions.md#une-fonction-dont-on-na-que-ladresse)** s'appelle maintenant comme les autres : `extern find { ... }` annonce des fonctions que `find`, une méthode du
  programme, sait trouver par leur nom. C'est ainsi que se donnent toutes les extensions de Vulkan et d'OpenGL.
- **[Une bibliothèque écrite en C sous Windows](decisions.md#une-bibliothèque-sous-windows)** : `extern "libSDL3.so.0" or "SDL3.dll" { ... }` donne ses deux noms, et le même programme se fait pour les deux systèmes. Avant, un
  programme pour Windows ne pouvait appeler aucune bibliothèque. Un paquet peut apporter sa DLL : `gallop run` la trouve chez lui.
- Sous Windows, ce qu'affiche un programme à fenêtre va bien dans le fichier demandé, comme dans `jeu.exe > journal.txt`. Avant, il partait parfois dans le terminal, et le fichier restait vide.
- `gallop test`, dans un projet, donnait 0 aux champs `static` de certains fichiers au lieu de leur valeur de départ : ceux que le premier fichier du projet n'importait pas. C'est corrigé.
- **Un paquet de plus, [native](https://gallop-packages.darklash.fr/native)**, donne tout Vulkan, tout OpenGL et tout SDL3 sous leurs vrais noms, pour écrire un moteur de jeu ou se servir directement de la carte graphique. `scene` et `game`, qui en
  montraient une petite partie, sont retirés.
- Un programme est **plus petit** quand il se sert d'un grand paquet : il n'emporte plus les méthodes des classes dont il ne crée aucun objet, et ne demande à une bibliothèque que les fonctions qu'il appelle.
- `let u = t.sort();` explique que `sort` trie le tableau lui-même, `max(1, 2, 3)` et `texte.slice(0, 3)` montrent ce qu'il faut écrire à la place.
- **[Une erreur qui revient](decisions.md#messages-derreur)** plusieurs fois dans un fichier n'est montrée qu'une fois, avec les lignes où elle se trouve : « Pareil aux lignes 5, 6 et 12. » Un nom mal écrit partout
  ne cache donc plus les autres erreurs. Un éditeur souligne toujours chaque endroit.
- **[`?? exit(1)`](decisions.md#null)** arrête le programme quand une valeur est `null`, comme `?? return` quitte une méthode. Avant, il fallait un bloc.
- Une variable qui s'appelle `new` ou `lambda` peut être suivie de `is`, `by` ou `with`, comme les autres : `if (new is Chat)`. Avant, Gallop croyait lire la création d'un objet.
- `t.insertAt(0, 5)` donne la bonne méthode : `insert`.
- **Dans un éditeur**, un paquet rangé en plusieurs fichiers ne propose plus que les noms qu'il montre. Et un nom inconnu qui en rappelle un, « private », d'un paquet n'est plus expliqué par lui : ce n'était qu'un hasard.
- `gallop run jeu.gp -- x` donne seulement « x » au programme, comme `gallop run -- x`. Avant, il recevait aussi le « -- ».
- `enum Vue { Pres; Loin; }` dit d'écrire une virgule entre deux cas ; avant, le message disait de retirer le « ; », ce qui donnait une autre erreur.
- `toJson` accepte une classe `abstract` dont le seul champ est `weak`, et un objet qui n'a que des champs `weak` s'écrit `{}`.
- `t.slice(12, 5)` et `s.substring(12, 5)` disaient sortir du tableau ou du texte. Le message dit maintenant que la fin vient avant le début, et ce qu'il faut écrire pour en prendre 5 : `t.slice(12, 17)`.
- Arrêter `gallop run` ou `gallop test` de l'extérieur, comme le fait `timeout 5 gallop run jeu.gp`, arrête aussi le programme qu'il avait lancé, sous Linux comme sous Windows. Avant, celui-ci continuait tout seul.
- Sous Windows, `gallop run` dit pourquoi un programme s'est arrêté quand Windows l'a tué sans le laisser parler, comme quand une bibliothèque abîme sa mémoire. Avant, il rendait 116, sans un mot.
- Un constructeur qui en appelle un autre de sa classe, `this(x, 0);`, donnait trois erreurs sans rapport. Il n'y en a plus qu'une, qui dit quoi écrire à la place.
- Changer la variable d'un parcours, comme `p` dans `for (let p in points)`, donne un meilleur conseil : `p` est une copie, et le message montre comment changer `points[i]`.
- Sur un ordinateur ARM64, un programme qui lançait des tâches pouvait s'arrêter sans raison, en lisant une mauvaise adresse. C'est corrigé.
- **[Forces et faiblesses](strengths.md)** : une nouvelle page dit ce que Gallop fait bien et moins bien, surtout pour la mémoire et la vitesse, avec des mesures.
- Plusieurs tâches qui remplissaient leur pile au même moment arrêtaient le programme sans un mot, et ce qu'il venait d'afficher était perdu. Elles donnent maintenant le même message qu'une seule, sous Windows aussi.
- Deux `gallop` lancés au même moment sur un projet, dans un terminal et dans l'éditeur par exemple, se gênaient quand un paquet changeait de version : l'un d'eux échouait souvent. Chacun laisse maintenant finir l'autre.
- Sous Windows, copier ou coller ne faisait parfois rien, quand un autre programme tenait le presse-papiers à cet instant. Gallop attend maintenant son tour.
- **[Essayer Gallop sur un PC sous Windows](decisions.md#pour-windows)** se fait d'un double-clic : `make windows-tests` prépare une archive avec tous les essais, et une fenêtre qui pose les questions auxquelles seule une personne peut répondre.

## Gallop 0.3.0

29 décembre 2026

La 0.2 faisait des programmes entiers pour Linux et pour Windows. La 0.3 les fait aussi pour les processeurs ARM64, les rend plus rapides, et apporte quatre paquets.

**Vos programmes ne changent pas.** Le langage est le même que celui de la 0.2 : rien ne s'y ajoute et rien n'en disparaît. Il suffit d'installer la nouvelle version, puis de refaire un programme pour qu'il
profite de la vitesse.

### Il marche aussi sur ARM64

`gallop build --arm64 jeu.gp` fait un programme pour un ordinateur sous Linux qui a [un processeur ARM64](decisions.md#pour-un-processeur-arm64), comme un Raspberry Pi ou beaucoup de serveurs, sans quitter le vôtre. La
commande `gallop` y marche tout entière, avec son installateur. À chaque changement de Gallop, tout cela est essayé sur un vrai ARM64.

### Encore plus rapide

Les [dictionnaires, les textes et les fichiers](decisions.md#dictionnaires-textes-et-fichiers) vont plus vite, sans rien changer à votre programme : un tiers de temps en moins pour lire dans un dictionnaire d'un million de clés, trois fois
moins s'il est petit, et cinq fois moins pour mettre en majuscules un texte plein d'accents. Gallop se compile aussi lui-même en 40 % de temps en moins.

Voici le temps de chaque langage, si Gallop vaut 1, en moyenne sur les huit programmes de mesure qui s'écrivent dans tous :

| Gallop | C | Rust | Java | C# | JavaScript | PHP | Python |
|---:|---:|---:|---:|---:|---:|---:|---:|
| 1 | 1,17 | 1,20 | 1,90 | 1,92 | 3,30 | 12,7 | 17,8 |

### Quatre paquets de plus

- [documents](https://gallop-packages.darklash.fr/documents) garde le travail de quelqu'un sans jamais le perdre : une écriture coupée n'abîme rien, la copie d'avant reste, et un fichier illisible est mis de côté.
- [website](https://gallop-packages.darklash.fr/website) fait un site ou un petit service : des adresses comme `/joueurs/NOM`, des pages, des formulaires, et les protections de base.
- [charts](https://gallop-packages.darklash.fr/charts) dessine des courbes, des barres, des points et des camemberts, dans une fenêtre ou dans une image.
- `game` faisait des jeux en 2D. Il a été retiré depuis.

`gallop add charts`, par exemple, en ajoute un à votre projet. Mon budget, Ma maison et le registre des paquets s'en servent déjà.

### Et aussi

- `gallop search markdown` montre les versions de ce paquet, et `gallop add markdown 1.0.1` en [choisit une](decisions.md#versions). Demander une version qui n'existe pas donne la liste de celles qui existent.
- Un texte JSON qui s'arrête trop tôt est signalé à l'endroit où il s'arrête, et non plus à son premier caractère.
- Deux défauts rares de l'optimisation sont corrigés : dans une boucle, une valeur gardée du tour d'avant pouvait se perdre. Ils ont été trouvés avec des programmes inventés au hasard, et aucun vrai programme connu
  n'était touché. En cas de doute, refaites vos programmes avec cette version.

## Gallop 0.2.0

29 décembre 2026

La version 0.1 savait trier des tableaux, lire des fichiers et se compiler elle-même, avec l'aide d'un compilateur C. La 0.2 n'a plus besoin de personne, ouvre
des fenêtres, parle à Internet et fait des programmes entiers, pour Linux et pour Windows.

**Vos programmes ne changent pas.** Les tests et les exemples de la 0.1 marchent encore sans une ligne à retoucher. Une seule commande a disparu : `gallop emit-c`, qui montrait du C que Gallop
n'écrit plus.

### Gallop se passe du C

La 0.1 traduisait votre programme en C, et GCC en faisait un exécutable. Gallop [écrit maintenant l'exécutable lui-même](decisions.md#gallop-et-le-c). Il n'y a plus rien d'autre à installer, et
un programme reste un seul fichier, avec les images et les sons qu'il [emporte](decisions.md#emporter-des-fichiers).

Le C reste à portée de main : `extern` se sert d'[une bibliothèque déjà écrite](decisions.md#appeler-du-c).

### Il marche aussi sous Windows

`gallop build --windows jeu.gp` fait un `jeu.exe`, sans quitter Linux. La commande `gallop` existe aussi pour Windows, avec [son installateur](decisions.md#installer-sous-windows). À chaque
changement de Gallop, tout cela est essayé sur un vrai Windows.

### Des programmes entiers

Tout ceci s'écrit [sans rien importer](library.md) :

| Pour | On écrit, par exemple |
|---|---|
| ouvrir [une fenêtre](decisions.md#fenêtres-et-dessin), dessiner, lire le clavier et la souris | `Window("Balle", 800, 600)` |
| montrer une image, jouer un son | `loadImage("chat.png")`, `loadSound("pan.wav")` |
| demander [une page web](decisions.md#réseau), télécharger | `httpGet("https://example.com")` |
| répondre à un navigateur | `serve(8080, r => Response { body: "Bonjour" })` |
| faire [plusieurs choses à la fois](decisions.md#tâches) | `start(() => calcule())`, `photos.parallelMap(p => reduis(p))` |
| garder ses données en [JSON](decisions.md#json) | `toJson(joueur)`, `fromJson<Joueur>(texte)` |
| calculer avec [des dates](decisions.md#temps) | `now().daysUntil(date(2027, 1, 1))` |
| copier, déplacer ou parcourir [un dossier](decisions.md#dossiers-entiers) | `copyFolder("photos", "copie")` |
| lire n'importe quel fichier, [octet par octet](decisions.md#lire-et-écrire-des-octets) | `readBytes("photo.png")` |

### Un langage plus complet

Les classes ont maintenant l'[héritage](decisions.md#héritage), les [interfaces](decisions.md#interfaces), des membres [`private`](decisions.md#membres-private) et
[`static`](decisions.md#membres-static), et un [destructeur](decisions.md#destructeurs). S'y ajoutent les [types génériques](decisions.md#types-génériques), les
[exceptions](decisions.md#exceptions), les [constantes](decisions.md#constantes) et les [tableaux de taille fixe](decisions.md#tableaux-de-taille-fixe).

Beaucoup de petites choses rendent aussi le code plus court :

```gallop
struct Joueur {
    nom: string;
    score: int;
}

method main() {
    let joueurs = [
        Joueur { nom: "Zoé", score: 12 },
        Joueur { nom: "Max", score: 7 },
        Joueur { nom: "Léa", score: 15 }
    ];
    joueurs.sortDownBy(j => j.score);
    for (let i, j in joueurs) {
        println("${i + 1}. ${j.nom.alignLeft(8, '.')}${j.score.alignRight(2, '.')}");
    }

    // Une copie, avec un seul champ changé.
    println(joueurs[0] with { score: 20 });

    var lettres: int[char] = [];
    for (let c in "galop au galop") {
        if (c is ' ' or 'p') { continue; }
        (lettres[c] ?? 0) += 1;     // une lettre jamais vue part de 0
    }
    println(lettres);

    let age = "douze".toInt() ?? {
        println("Ce n'est pas un nombre.");
        return;
    };
    println(age);
}
```

```text
1. Léa.....15
2. Zoé.....12
3. Max......7
Joueur { nom: "Léa", score: 20 }
['g': 2, 'a': 3, 'l': 2, 'o': 2, 'u': 1]
Ce n'est pas un nombre.
```

Pour s'y retrouver quand deux écritures conviennent, la référence dit [laquelle choisir](decisions.md#quand-deux-écritures-conviennent).

### Des erreurs qui expliquent

Une erreur montre la ligne, dit ce qui ne va pas, et propose une [solution](decisions.md#messages-derreur) :

<!-- refusé -->
```gallop
method main() {
    let vie = 100;
    vie -= 30;
}
```

```text
╭─ Erreur ── essai.gp:3:5
│
│  vie -= 30;
│  ^^^
│  Tu ne peux plus changer « vie » : il est déclaré avec « let ».
│
├─ essai.gp:2:9 ── Déclaré ici
│  let vie = 100;
│      ^^^
╰─ Solution : déclare-le avec « var ».
```

Gallop signale aussi [ce qui ne sert à rien](decisions.md#conseils), comme une variable jamais lue. Et `--leak-check` dit [ce qui retient un objet](decisions.md#trouver-une-fuite) que le programme a
oublié.

### Plus rapide

Sur dix petits programmes, Gallop se tient tout près du C et de Rust. Voici le temps de chaque langage, si Gallop vaut 1, en moyenne
sur les huit qui s'écrivent dans tous :

| Gallop | C | Rust | Java | C# | JavaScript | PHP | Python |
|---:|---:|---:|---:|---:|---:|---:|---:|
| 1 | 1,07 | 1,09 | 1,72 | 1,73 | 2,98 | 11,5 | 15,9 |

Ce sont de petits programmes, pas le vôtre : [le détail](decisions.md#vitesse) dit où C et Rust restent devant, et `make benchmarks` refait les mesures chez vous.

### Des paquets à partager

`gallop new` crée un [projet](decisions.md#projets-et-paquets), et `gallop add` y ajoute du code déjà écrit. [Douze paquets](https://gallop-packages.darklash.fr) sont en ligne : des boutons et des listes
(`elements`), de la 3D (`scene`, retiré depuis), du calcul (`maths`), des bases de données (`sqlite`), des archives (`zip`), le français (`french`) et d'autres.

### Tests, éditeur et débogueur

- [`gallop test`](decisions.md#tests) lance les blocs `test "..." { ... }` écrits à côté du code, et montre les deux valeurs quand une vérification échoue.
- [L'extension de VS Code](decisions.md#dans-un-éditeur) souligne les erreurs pendant la frappe et propose de les corriger, complète les noms, les renomme partout, et suit un programme
  [pas à pas](decisions.md#déboguer).

### Quatre vrais programmes

Ils ont été écrits en Gallop, et ont montré ce qui lui manquait : [« Mon budget »](../applications/budget), [« Mes photos »](../applications/photos), [« Mon site »](../applications/site), qui fait ces
pages, et [« Ma maison »](../applications/maison), où l'on dessine un plan pour le visiter en 3D.

![Le salon de Ma maison, le soir](maison-soir.jpg)

### Ce qui manque encore

À sa sortie, cette version ne connaissait que Linux et Windows, sur un processeur x86-64, et la 3D ne marche que sous Linux. La liste complète est [dans la référence](decisions.md#pas-encore-disponible).

### Passer à la 0.2

Depuis le dossier des sources :

```bash
git pull
make install install-vscode
gallop --version
```

## Gallop 0.1.0

23 décembre 2026

La première version dont le compilateur est écrit en Gallop. Elle avait les classes, les struct, les enums et `match`, les tableaux et les dictionnaires, les fonctions que l'on donne à une
autre, la mémoire qui s'occupe d'elle-même, et `?`, qui oblige à penser à `null`. Tout est parti de [la spécification 0.1](specification-0.1.md), écrite la veille.
