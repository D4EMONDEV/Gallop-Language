---
résumé : Tout ce que Gallop sait faire sans rien importer : textes, tableaux, calcul, fichiers, dates, JSON, réseau, fenêtres, sons, tâches.
---

# Bibliothèque standard

Tout ce qui est sur cette page fait partie de Gallop : **rien à installer, rien à importer**. `sqrt(2)` ou `readFile("notes.txt")` s'écrivent dans n'importe quel
fichier, et un programme n'emporte que ce dont il se sert. Les noms des chapitres, comme `math`, servent à s'y retrouver ; ils ne s'écrivent pas dans un programme.

| Chapitre | Pour |
|---|---|
| [console](#console) | afficher, et lire ce que l'on tape |
| [text](#text) | chercher, découper, remplacer, aligner |
| [lists](#lists) | les tableaux : ajouter, trier, choisir, transformer |
| [maps](#maps) | les dictionnaires : une valeur pour chaque clé |
| [math](#math) | calculer, arrondir, compter les bits |
| [random](#random) | tirer au hasard, mélanger |
| [time](#time) | la date, les durées, les pauses |
| [files](#files) | lire, écrire et ranger des fichiers et des dossiers |
| [bytes](#bytes) | les fichiers qui ne sont pas du texte |
| [json](#json) | échanger des données avec d'autres programmes |
| [system](#system) | les réglages, les autres programmes, la fin du programme |
| [tasks](#tasks) | faire plusieurs choses à la fois |
| [web](#web) | demander une page, en servir |
| [network](#network) | relier deux programmes |
| [window](#window) | une fenêtre, le clavier, la souris, des boutons |
| [drawing](#drawing) | des formes, des couleurs, du texte, des images |
| [sound](#sound) | jouer des sons |
| [test](#test) | vérifier son programme |

Ce qui ne sert qu'à certains programmes [s'ajoute en une commande](#ce-qui-sajoute).

Dans ce qui suit, `texte`, `c`, `t`, `d` et `n` sont un texte, un caractère, un tableau, un dictionnaire et un nombre. `T` est le type de ce que contient le tableau ou le
dictionnaire, et `K` celui des clés. Ce que donne une méthode est après la flèche ; un type suivi de `?` peut être [`null`](decisions.md#null).

## console

Afficher, et lire ce que l'on tape.

<!-- saisie: Zoé -->
```gallop
let nom = readLine("Ton nom : ") ?? "";
printf("Bonjour ");
println("${nom} !");
```

```text
Ton nom : Zoé
Bonjour Zoé !
```

<!-- méthodes: println printf eprintln eprintf readLine readInput isTerminal -->
- `println(valeur)`  
  Affiche cette valeur, puis passe à la ligne.
- `printf(valeur)`  
  Affiche cette valeur sans passer à la ligne.
- `eprintln(valeur)`  
  Comme println, sur la sortie d'erreur.
- `eprintf(valeur)`  
  Comme printf, sur la sortie d'erreur.
- `readLine(message)` → `string?`  
  Lit une ligne au clavier ; null à la fin de l'entrée. Le message, facultatif, s'affiche avant.
- `readInput(octets: int)` → `string?`  
  Lit exactement ce nombre d'octets, sans attendre de fin de ligne ; null si l'entrée se termine avant.
- `isTerminal()` → `bool`  
  Vrai si println écrit sur un écran, et non dans un fichier ou un autre programme : c'est là que des couleurs ont un sens.
<!-- fin -->

`println` montre toutes les valeurs, même un tableau ou une struct : voir [Afficher](decisions.md#afficher).

## text

Chercher, découper, remplacer, aligner. Un `string` est fait de caractères, avec leurs accents : `"Épona".length` vaut 5.

```gallop
let ligne = "  pomme;3;1.20 ";
let bouts = ligne.trim().split(';');
let prix = bouts[2].toDouble() ?? 0;
println("${bouts[0].toUpper().alignLeft(10, '.')}${prix.alignRight(6)} €");
println("06 12 34".filter(c => c != ' '));
```

```text
POMME.....   1.2 €
061234
```

<!-- texte: length last substring split trim contains startsWith endsWith indexOf lastIndexOf replace replaceFirst toUpper toLower alignLeft alignRight alignCenter find filter any all toInt toDouble toDate toBytes -->
- `texte.length: int`  
  Le nombre de caractères.
- `texte.last()` → `char`  
  Le dernier caractère. Un texte vide arrête le programme.
- `texte.substring(début: int, fin: int)` → `string`  
  Du début inclus à la fin exclue ; sans la fin, jusqu'au bout.
- `texte.split(séparateur: string)` → `string[]`  
  Les morceaux entre les séparateurs.
- `texte.trim()` → `string`  
  Sans les espaces, tabulations et fins de ligne des extrémités.
- `texte.contains(texte: string)` → `bool`  
  Contient-il ce texte ?
- `texte.startsWith(texte: string)` → `bool`  
  Commence-t-il par ce texte ?
- `texte.endsWith(texte: string)` → `bool`  
  Finit-il par ce texte ?
- `texte.indexOf(texte: string)` → `int?`  
  La position de ce texte ; null s'il est absent.
- `texte.lastIndexOf(texte: string)` → `int?`  
  La dernière position de ce texte ; null s'il est absent.
- `texte.replace(avant: string, après: string)` → `string`  
  Remplace partout un texte par un autre.
- `texte.replaceFirst(avant: string, après: string)` → `string`  
  Remplace un texte par un autre, la première fois seulement.
- `texte.toUpper()` → `string`  
  Le même texte en majuscules, accents compris.
- `texte.toLower()` → `string`  
  Le même texte en minuscules, accents compris.
- `texte.alignLeft(largeur: int)` → `string`  
  Complète à droite par des espaces, ou par le caractère donné ensuite.
- `texte.alignRight(largeur: int)` → `string`  
  Complète à gauche par des espaces, ou par le caractère donné ensuite.
- `texte.alignCenter(largeur: int)` → `string`  
  Complète des deux côtés par des espaces, ou par le caractère donné ensuite.
- `texte.find(condition: (char) => bool)` → `char?`  
  Le premier caractère qui convient, ou null.
- `texte.filter(condition: (char) => bool)` → `string`  
  Le texte des caractères qui conviennent.
- `texte.any(condition: (char) => bool)` → `bool`  
  Un caractère au moins convient-il ?
- `texte.all(condition: (char) => bool)` → `bool`  
  Tous les caractères conviennent-ils ?
- `texte.toInt()` → `int?`  
  Le nombre écrit dans ce texte ; null si ce n'en est pas un. "ff".toInt(16) le lit en base 16.
- `texte.toDouble()` → `double?`  
  Le nombre à virgule écrit dans ce texte ; null si ce n'en est pas un.
- `texte.toDate()` → `DateTime?`  
  La date écrite dans ce texte, comme 2026-12-25 ; null si ce n'en est pas une.
- `texte.toBytes()` → `int[]`  
  Les octets de ce texte en UTF-8, des nombres de 0 à 255.
<!-- fin -->

`texte[0]` est son premier caractère, `a + b` les met bout à bout, `a == b` les compare, et `"${x}"` y place une valeur. `<` ne s'applique pas à deux textes : pour les ranger, il y a `t.sort()`. `string(x)` donne le texte de
n'importe quelle valeur.

Un caractère, comme `'é'` ou `texte[0]` :

<!-- caractère: toUpper toLower alignLeft alignRight alignCenter -->
- `c.toUpper()` → `char`  
  La majuscule de cette lettre ; un autre caractère reste le même.
- `c.toLower()` → `char`  
  La minuscule de cette lettre ; un autre caractère reste le même.
- `c.alignLeft(largeur: int)` → `string`  
  Ce caractère, complété à droite par des espaces.
- `c.alignRight(largeur: int)` → `string`  
  Ce caractère, complété à gauche par des espaces.
- `c.alignCenter(largeur: int)` → `string`  
  Ce caractère, complété des deux côtés par des espaces.
<!-- fin -->

`int('A')` est son numéro, et `char(65)` le caractère qui a ce numéro. Pour en savoir plus : [Texte et saisie](decisions.md#texte-et-saisie).

## lists

Les tableaux : ajouter, trier, choisir, transformer.

```gallop
let notes = [12, 7, 15, 9];
notes.push(18);
notes.sort();
println(notes);
println(notes.filter(n => n >= 10).map(n => "${n}/20").join(", "));
println("moyenne : ${double(notes.sum()) / notes.length}");
```

```text
[7, 9, 12, 15, 18]
12/20, 15/20, 18/20
moyenne : 12.2
```

<!-- tableau: length push pushAll pop last insert insertAll removeAt clear contains indexOf lastIndexOf find filter map any all sort sortBy sortDown sortDownBy reverse slice copy flatten join sum min max -->
- `t.length: int`  
  Le nombre d'éléments.
- `t.push(valeur: T)`  
  Ajoute à la fin.
- `t.pushAll(tableau: T[])`  
  Ajoute à la fin tous les éléments d'un autre tableau, ou d'une suite comme 1..5.
- `t.pop()` → `T`  
  Retire et donne le dernier élément.
- `t.last()` → `T`  
  Le dernier élément, sans le retirer. Un tableau vide arrête le programme.
- `t.insert(position: int, valeur: T)`  
  Ajoute à cette position.
- `t.insertAll(position: int, tableau: T[])`  
  Ajoute à cette position tous les éléments d'un autre tableau, ou d'une suite comme 1..5.
- `t.removeAt(position: int)` → `T`  
  Retire et donne l'élément de cette position.
- `t.clear()`  
  Retire tous les éléments.
- `t.contains(valeur: T)` → `bool`  
  Contient-il cette valeur ?
- `t.indexOf(valeur: T)` → `int?`  
  La position de cette valeur ; null si elle est absente.
- `t.lastIndexOf(valeur: T)` → `int?`  
  La dernière position de cette valeur ; null si elle est absente.
- `t.find(condition: (T) => bool)` → `T?`  
  Le premier élément qui convient, ou null.
- `t.filter(condition: (T) => bool)` → `T[]`  
  Un nouveau tableau des éléments qui conviennent.
- `t.map(calcul: (T) => valeur)` → `valeur[]`  
  Un nouveau tableau des valeurs calculées.
- `t.any(condition: (T) => bool)` → `bool`  
  Un élément au moins convient-il ?
- `t.all(condition: (T) => bool)` → `bool`  
  Tous les éléments conviennent-ils ?
- `t.sort()`  
  Classe du plus petit au plus grand. Modifie le tableau.
- `t.sortBy(critère: (T) => valeur)`  
  Classe selon ce critère. Modifie le tableau.
- `t.sortDown()`  
  Classe du plus grand au plus petit. Modifie le tableau.
- `t.sortDownBy(critère: (T) => valeur)`  
  Classe du plus grand critère au plus petit. Modifie le tableau.
- `t.reverse()`  
  Met les éléments dans l'ordre inverse. Modifie le tableau.
- `t.slice(début: int, fin: int)` → `T[]`  
  Une copie du début inclus à la fin exclue ; sans la fin, jusqu'au bout.
- `t.copy()` → `T[]`  
  Une copie du tableau. Les tableaux et les objets qu'il contient restent partagés, même au fond d'une struct.
- `t.flatten()` → `T`  
  Un nouveau tableau, où les éléments de tous ces tableaux se suivent.
- `t.join(séparateur: string)` → `string`  
  Assemble un tableau de string en un seul texte.
- `t.sum()` → `T`  
  Le total d'un tableau de nombres.
- `t.min()` → `T?`  
  Le plus petit nombre ; null si le tableau est vide.
- `t.max()` → `T?`  
  Le plus grand nombre ; null si le tableau est vide.
<!-- fin -->

`t[0]` est le premier élément, `a + b` un nouveau tableau fait des deux, `a == b` compare leur contenu, et `[0; 100]` en crée un de cent zéros. `for (let x in t)` parcourt un
tableau, `for (let i, x in t)` donne aussi la position. Pour en savoir plus : [Tableaux](decisions.md#tableaux).

### int..

```gallop
let cases = 0..9;
println(cases.contains(12));
println(cases.map(i => i * i).sum());
let centaines = 100..500 by 100;
for (let c in centaines) { printf("${c} "); }
println("\n${centaines} : ${centaines.length} nombres");
```

```text
false
285
100 200 300 400 500 
100..500 by 100 : 5 nombres
```

<!-- type: int.. -->
Une suite de nombres, comme 0..9 ou 100..0 by -10. Elle ne change pas.

- `length: int`  
  Combien de nombres elle contient.
- `contains(n: int)` → `bool`  
  Ce nombre en fait-il partie ? Dans 0..10 by 5, il n'y a que 0, 5 et 10.
- `last()` → `int`  
  Le dernier nombre ; arrête le programme si la suite est vide.
- `toArray()` → `int[]`  
  Un tableau de ses nombres, que l'on peut ensuite changer.
- `toString()` → `string`  
  0..9, ou 100..0 by -10.
<!-- fin -->

Une suite a aussi `r[i]` et les méthodes d'un tableau qui ne le changent pas : `map`, `filter`, `find`, `any`, `all`, `sum`, `min`, `max`, `indexOf`, `lastIndexOf`, `slice`,
`pick` et `parallelMap`. `'a'..'z'` est une suite de
caractères, de type `char..`, avec les mêmes méthodes. Pour en savoir plus : [Garder une suite](decisions.md#garder-une-suite).

Pour tirer au hasard, voir [random](#random) ; pour les octets d'un fichier, [bytes](#bytes) ; pour calculer sur tous les processeurs à la fois, [tasks](#tasks).

## maps

Les dictionnaires : une valeur pour chaque clé, dans l'ordre où elles arrivent.

```gallop
let stock = ["pommes": 4, "poires": 2];
stock["pommes"] = 5;
(stock["figues"] ?? 0) += 1;             // part de 0 la première fois
for (let nom, nombre in stock) { println("${nom} : ${nombre}"); }
println(stock["kiwis"] ?? 0);
```

```text
pommes : 5
poires : 2
figues : 1
0
```

<!-- dictionnaire: length get contains remove setAll clear keys values copy -->
- `d.length: int`  
  Le nombre de clés.
- `d.get(clé: K, défaut: T)` → `T`  
  La valeur de cette clé, ou celle donnée ensuite si la clé est absente.
- `d.contains(clé: K)` → `bool`  
  A-t-il cette clé ?
- `d.remove(clé: K)` → `bool`  
  Retire cette clé ; false si elle était absente.
- `d.setAll(autre: T[K])`  
  Ajoute toutes les clés d'un autre dictionnaire ; une clé déjà là prend la nouvelle valeur.
- `d.clear()`  
  Retire toutes les clés.
- `d.keys()` → `K[]`  
  Un nouveau tableau des clés.
- `d.values()` → `T[]`  
  Un nouveau tableau des valeurs.
- `d.copy()` → `T[K]`  
  Une copie du dictionnaire. Les tableaux et les objets qu'il contient restent partagés, même au fond d'une struct.
<!-- fin -->

`d[clé]` donne la valeur, ou `null` si la clé manque ; `d[clé] = valeur;` l'ajoute ou la remplace. `d[clé] ?? 0` donne la même chose que `d.get(clé, 0)`, et `(d[clé] ?? 0) += 1`
compte. Pour en savoir plus : [Dictionnaires](decisions.md#dictionnaires).

## math

Calculer, arrondir, compter les bits.

```gallop
let rayon = 2.5;
println("aire : ${round(PI * pow(rayon, 2))} cm²");
println(max(3, abs(-7)));
println((255).toHex());
```

```text
aire : 20 cm²
7
ff
```

<!-- méthodes: abs min max round floor ceil sqrt pow wrap exp log log10 sin cos tan asin acos atan atan2 PI -->
- `abs(nombre)` → `nombre`  
  La valeur absolue, du même type que le nombre.
- `min(a, b)` → `nombre`  
  Le plus petit de deux nombres.
- `max(a, b)` → `nombre`  
  Le plus grand de deux nombres.
- `round(nombre: double)` → `int`  
  L'entier le plus proche.
- `floor(nombre: double)` → `int`  
  L'entier juste en dessous.
- `ceil(nombre: double)` → `int`  
  L'entier juste au-dessus.
- `sqrt(nombre: double)` → `double`  
  La racine carrée.
- `pow(nombre, exposant)` → `nombre`  
  La puissance : un int pour deux int, sinon un double.
- `wrap(calcul: int)` → `int`  
  Laisse ce calcul dépasser un int : après le plus grand vient le plus petit.
- `exp(nombre: double)` → `double`  
  L'exponentielle.
- `log(nombre: double)` → `double`  
  Le logarithme naturel.
- `log10(nombre: double)` → `double`  
  Le logarithme en base 10.
- `sin(angle: double)` → `double`  
  Le sinus d'un angle en radians.
- `cos(angle: double)` → `double`  
  Le cosinus d'un angle en radians.
- `tan(angle: double)` → `double`  
  La tangente d'un angle en radians.
- `asin(nombre: double)` → `double`  
  L'angle, en radians, qui a ce sinus.
- `acos(nombre: double)` → `double`  
  L'angle, en radians, qui a ce cosinus.
- `atan(nombre: double)` → `double`  
  L'angle, en radians, qui a cette tangente.
- `atan2(y: double, x: double)` → `double`  
  L'angle, en radians, vers le point (x, y).
- `PI: double`  
  3.141592653589793.
<!-- fin -->

`7 / 2` vaut 3, `7 % 2` le reste, 1, et `7 / 2.0` vaut 3.5. `370.5 % 360` vaut 10.5. `int(2.7)` retire ce qui suit la virgule et donne 2 ; `double(3)` donne 3.0. Pour en savoir plus :
[Calcul](decisions.md#calcul).

Aligner un nombre, ou regarder ses [bits](decisions.md#calcul-sur-les-bits) :

<!-- nombre: alignLeft alignRight alignCenter toHex toBinary countBits lowestBit -->
- `n.alignLeft(largeur: int)` → `string`  
  Le texte de cette valeur, complété à droite par des espaces.
- `n.alignRight(largeur: int)` → `string`  
  Le texte de cette valeur, complété à gauche par des espaces.
- `n.alignCenter(largeur: int)` → `string`  
  Le texte de cette valeur, complété des deux côtés par des espaces.
- `n.toHex(chiffres: int)` → `string`  
  Cet entier en base 16, complété à gauche par des 0 si un nombre de chiffres est donné.
- `n.toBinary(chiffres: int)` → `string`  
  Les bits de cet entier, en base 2, complétés à gauche par des 0 si un nombre de chiffres est donné.
- `n.countBits()` → `int`  
  Combien de bits de cet entier valent 1.
- `n.lowestBit()` → `int?`  
  La place du premier bit qui vaut 1, en partant de la droite et de 0 ; null si aucun.
<!-- fin -->

Pour le total, le plus petit ou le plus grand de tout un tableau : `t.sum()`, `t.min()` et `t.max()`, dans [lists](#lists).

## random

Tirer au hasard, mélanger.

```gallop
seedRandom(42);                 // toujours les mêmes tirages, pour essayer
let cartes = [1, 2, 3, 4, 5];
cartes.shuffle();
println(cartes.length);
println(random(1..6) <= 6);
```

```text
5
true
```

<!-- méthodes: random seedRandom randomKey -->
- `random(suite)` → `élément`  
  Un élément au hasard dans une suite. Sans rien entre les parenthèses, un nombre à virgule, de 0 compris à 1 non compris.
- `seedRandom(nombre: int)`  
  Les tirages qui suivent seront toujours les mêmes pour un même nombre.
- `randomKey()` → `string`  
  Une clé que personne ne peut deviner : 43 lettres et chiffres, tirés par le système. seedRandom n'y change rien.
<!-- fin -->

<!-- tableau: pick shuffle -->
- `t.pick()` → `T`  
  Un élément au hasard, sans le retirer.
- `t.shuffle()`  
  Mélange au hasard. Modifie le tableau.
<!-- fin -->

Sans `seedRandom`, chaque lancement donne d'autres tirages. Ils conviennent à un jeu, pas à un mot de passe : pour cela, il y a `randomKey()`. Pour en savoir plus : [Hasard](decisions.md#hasard) et
[Clés et empreintes](decisions.md#clés-et-empreintes).

## time

La date, les durées, les pauses.

```gallop
let noel = date(2026, 12, 25);
println(noel.addDays(7));
println(date(2026, 12, 1).daysUntil(noel));
println(noel.weekday);                      // de 1, lundi, à 7, dimanche
println("2026-02-30".toDate() == null);     // cette date n'existe pas
```

```text
2027-01-01 00:00:00
24
5
true
```

<!-- méthodes: now date clock sleep -->
- `now()` → `DateTime`  
  La date et l'heure de l'ordinateur.
- `date(année: int, mois: int, jour: int)` → `DateTime`  
  Une date, avec l'heure ensuite si l'on veut : date(2026, 12, 25, 20, 30).
- `clock()` → `double`  
  Un nombre de secondes qui avance sans cesse : la différence entre deux lectures mesure une durée.
- `sleep(secondes: double)`  
  Attend avant de continuer.
<!-- fin -->

### DateTime

<!-- type: DateTime -->
Une date et une heure, comme celles que donnent now() et date(2026, 12, 25). Les calculs suivent le calendrier, sans tenir compte des changements d'heure, et acceptent même un champ hors limites : le 32 janvier est le 1er février.

- `year: int`  
  L'année.
- `month: int`  
  De 1 à 12.
- `day: int`  
  De 1 à 31.
- `hour: int`  
  De 0 à 23.
- `minute: int`  
  De 0 à 59.
- `second: int`  
  De 0 à 59.
- `weekday: int`  
  De 1, lundi, à 7, dimanche.
- `addSeconds(n: int)` → `DateTime`  
  Autant de secondes plus tard ; plus tôt si le nombre est négatif.
- `addMinutes(n: int)` → `DateTime`  
  Autant de minutes plus tard.
- `addHours(n: int)` → `DateTime`  
  Autant d'heures plus tard.
- `addDays(n: int)` → `DateTime`  
  Autant de jours plus tard, à la même heure.
- `addYears(n: int)` → `DateTime`  
  Autant d'années plus tard ; le 29 février devient le 28 s'il n'existe pas.
- `addMonths(n: int)` → `DateTime`  
  Autant de mois plus tard : le même jour du mois, ou le dernier si le mois est trop court.
- `daysUntil(other: DateTime)` → `int`  
  Les nuits à passer jusqu'au jour de cette date ; négatif s'il est passé.
- `secondsUntil(other: DateTime)` → `int`  
  Les secondes jusqu'à cette date ; négatif si elle est passée.
- `toString()` → `string`  
  2026-12-23 20:05:41.
<!-- fin -->

`a < b` dit si une date vient avant une autre, et `d with { hour: 0 }` en change une partie. Pour en savoir plus : [Temps](decisions.md#temps).

## files

Lire, écrire et ranger des fichiers et des dossiers.

```gallop
writeFile("courses.txt", "pain\nlait\n");
appendFile("courses.txt", "œufs\n");
for (let ligne in readLines("courses.txt") ?? []) { println("- ${ligne}"); }
println(readFile("absent.txt") ?? "rien");
```

```text
- pain
- lait
- œufs
rien
```

Les fichiers :

<!-- méthodes: readFile readLines writeFile appendFile fileExists fileSize fileDate setFileDate copyFile moveFile replaceFile deleteFile makeExecutable isExecutable isLink -->
- `readFile(chemin: string)` → `string?`  
  Tout le contenu d'un fichier ; null s'il est illisible.
- `readLines(chemin: string)` → `string[]?`  
  Les lignes d'un fichier, sans leurs fins de ligne ; null s'il est illisible.
- `writeFile(chemin: string, texte: string)` → `bool`  
  Crée ce fichier, ou remplace tout son contenu ; false en cas d'échec.
- `appendFile(chemin: string, texte: string)` → `bool`  
  Ajoute ce texte à la fin d'un fichier, créé au besoin ; false en cas d'échec.
- `fileExists(chemin: string)` → `bool`  
  Ce fichier existe-t-il ? false pour un dossier.
- `fileSize(chemin: string)` → `int?`  
  La taille d'un fichier, en octets ; null s'il n'existe pas, ou si c'est un dossier.
- `fileDate(chemin: string)` → `DateTime?`  
  Quand ce fichier a changé pour la dernière fois ; null s'il n'existe pas.
- `setFileDate(chemin: string, date: DateTime)` → `bool`  
  Change la date d'un fichier ou d'un dossier, celle que donne fileDate. false en cas d'échec.
- `copyFile(ancien: string, nouveau: string)` → `bool`  
  Copie un fichier, sans jamais en écraser un autre ; false en cas d'échec.
- `moveFile(ancien: string, nouveau: string)` → `bool`  
  Déplace ou renomme un fichier, sans jamais en écraser un autre ; false en cas d'échec.
- `replaceFile(ancien: string, nouveau: string)` → `bool`  
  Met un fichier à la place d'un autre, d'un seul coup : l'ancien contenu ou le nouveau est toujours là. false en cas d'échec.
- `deleteFile(chemin: string)` → `bool`  
  Efface un fichier, jamais un dossier ; false en cas d'échec.
- `makeExecutable(chemin: string)` → `bool`  
  Permet de lancer ce fichier comme un programme, à tous ceux qui peuvent le lire. false en cas d'échec.
- `isExecutable(chemin: string)` → `bool`  
  Ce fichier peut-il se lancer comme un programme ? Sous Windows, c'est son nom qui le dit : .exe, .com, .bat ou .cmd.
- `isLink(chemin: string)` → `bool`  
  Est-ce un lien vers un autre fichier ou dossier ? Vrai même si ce qu'il désigne n'existe plus.
<!-- fin -->

Les dossiers :

<!-- méthodes: listFolder listAllFiles folderExists createFolder createTempFolder copyFolder moveFolder deleteFolder deleteWholeFolder moveToTrash fullPath -->
- `listFolder(chemin: string)` → `string[]?`  
  Les noms de ce que contient un dossier, dans l'ordre ; null s'il est illisible.
- `listAllFiles(chemin: string)` → `string[]?`  
  Les chemins de tous les fichiers d'un dossier et de ses sous-dossiers, dans l'ordre ; null s'il est illisible.
- `folderExists(chemin: string)` → `bool`  
  Ce dossier existe-t-il ? false pour un fichier.
- `createFolder(chemin: string)` → `bool`  
  Crée un dossier et ceux qui manquent au-dessus ; vrai aussi s'il existe déjà.
- `createTempFolder()` → `string?`  
  Le chemin d'un dossier provisoire, neuf et vide, qui s'efface tout seul à la fin du programme.
- `copyFolder(ancien: string, nouveau: string)` → `bool`  
  Copie un dossier et tout ce qu'il contient, sans jamais rien écraser ; false en cas d'échec, et il ne reste alors rien de la copie.
- `moveFolder(ancien: string, nouveau: string)` → `bool`  
  Déplace ou renomme un dossier, sans jamais rien écraser ; false en cas d'échec.
- `deleteFolder(chemin: string)` → `bool`  
  Efface un dossier, seulement s'il est vide.
- `deleteWholeFolder(chemin: string)` → `bool`  
  Efface un dossier et tout ce qu'il contient, sans retour possible. Refuse la racine et le dossier personnel ; false s'il en reste.
- `moveToTrash(chemin: string)` → `bool`  
  Met un fichier ou un dossier à la corbeille, d'où l'on peut encore le reprendre ; false en cas d'échec.
- `fullPath(chemin: string)` → `string?`  
  Le chemin complet de ce fichier ou de ce dossier, sans « .. » ni lien ; null s'il n'existe pas.
<!-- fin -->

Un programme peut emporter dans son exécutable les fichiers dont il a besoin, une image ou un texte par exemple ; il n'y a alors plus qu'un fichier à donner :

<!-- méthodes: inside -->
- `inside(fichier: string)` → `string`  
  Emporte ce fichier dans l'exécutable, et donne un chemin pour le lire. Il se cherche à partir du dossier du fichier .gp.
<!-- fin -->

Pour en savoir plus : [Fichiers et arguments](decisions.md#fichiers-et-arguments), [Emporter des fichiers](decisions.md#emporter-des-fichiers). Le paquet [paths](https://gallop-packages.darklash.fr/paths) découpe un chemin en dossier, nom et extension.

## bytes

Les fichiers qui ne sont pas du texte : images, sons, archives. Un octet est un `int` de 0 à 255, et un fichier un `int[]`.

```gallop
let entete = "GP".toBytes();
entete.pushInt(640, 2);
writeBytes("image.bin", entete);
let lu = readBytes("image.bin") ?? [];
println(lu);
println(lu.intAt(2, 2));
```

```text
[71, 80, 2, 128]
640
```

<!-- méthodes: readBytes writeBytes appendBytes sha256 -->
- `readBytes(chemin: string)` → `int[]?`  
  Les octets d'un fichier, des nombres de 0 à 255 ; null s'il est illisible. readBytes(chemin, début, nombre) n'en lit qu'un morceau.
- `writeBytes(chemin: string, tableau: int[])` → `bool`  
  Crée un fichier fait de ces octets, des nombres de 0 à 255, ou remplace tout son contenu ; false en cas d'échec.
- `appendBytes(chemin: string, tableau: int[])` → `bool`  
  Ajoute ces octets à la fin d'un fichier, créé au besoin ; false en cas d'échec.
- `sha256(bytes: int[])` → `string`  
  L'empreinte SHA-256 de ces octets, en 64 chiffres hexadécimaux. Deux contenus différents n'ont jamais la même : elle dit si un fichier est bien celui que l'on attend.
- `sha256(text: string)` → `string`  
  Celle d'un texte.
<!-- fin -->

<!-- tableau: intAt littleIntAt doubleAt littleDoubleAt pushInt pushLittleInt pushDouble pushLittleDouble toText -->
- `t.intAt(place: int, octets: int)` → `int`  
  Le nombre rangé sur 1 à 8 octets à partir de cette place, le plus fort d'abord, comme dans un PNG.
- `t.littleIntAt(place: int, octets: int)` → `int`  
  Le nombre rangé sur 1 à 8 octets à partir de cette place, le plus faible d'abord, comme dans un WAV ou un ZIP.
- `t.doubleAt(place: int, octets: int)` → `double`  
  Le nombre à virgule rangé sur 4 ou 8 octets à partir de cette place, le plus fort d'abord.
- `t.littleDoubleAt(place: int, octets: int)` → `double`  
  Le nombre à virgule rangé sur 4 ou 8 octets à partir de cette place, le plus faible d'abord.
- `t.pushInt(nombre: int, octets: int)`  
  Ajoute ce nombre à la fin, sur 1 à 8 octets, le plus fort d'abord.
- `t.pushLittleInt(nombre: int, octets: int)`  
  Ajoute ce nombre à la fin, sur 1 à 8 octets, le plus faible d'abord.
- `t.pushDouble(nombre: double, octets: int)`  
  Ajoute ce nombre à virgule à la fin, le plus fort d'abord ; sur 8 octets tel quel, sur 4 octets arrondi.
- `t.pushLittleDouble(nombre: double, octets: int)`  
  Ajoute ce nombre à virgule à la fin, le plus faible d'abord ; sur 8 octets tel quel, sur 4 octets arrondi.
- `t.toText()` → `string?`  
  Le texte que forment ces octets, en UTF-8 ; null s'ils n'en sont pas.
<!-- fin -->

Pour en savoir plus : [Lire et écrire des octets](decisions.md#lire-et-écrire-des-octets).

## json

Échanger des données avec d'autres programmes. Une struct devient du JSON, et en revient, sans rien décrire de plus.

```gallop
struct Joueur { nom: string; score: int; }

method main() {
    let texte = toJson([Joueur { nom: "Zoé", score: 12 }]);
    println(texte);
    for (let j in fromJson<Joueur[]>(texte)) { println("${j.nom} a ${j.score} points"); }
    println(parseJson(texte)[0]["nom"].text() ?? "inconnu");
}
```

```text
[{"nom":"Zoé","score":12}]
Zoé a 12 points
Zoé
```

<!-- méthodes: toJson fromJson parseJson -->
- `toJson<T>(value: T)` → `string`  
  Le texte JSON de cette valeur, sur une seule ligne.
- `toJson<T>(value: T, indent: int)` → `string`  
  Le texte JSON de cette valeur, sur plusieurs lignes : chaque niveau est décalé de ce nombre d'espaces.
- `fromJson<T>(text: string)` → `T`  
  La valeur que décrit ce texte : fromJson&lt;Joueur>(texte), ou fromJson&lt;Joueur[]>(texte).
- `fromJson<T>(value: Json)` → `T`  
  La valeur que décrit une partie d'un Json déjà lu : fromJson&lt;Joueur>(doc["joueur"]).
- `parseJson(text: string)` → `Json`  
  Lit un texte JSON dont on ne connaît pas la forme : parseJson(texte)["joueurs"][0]["nom"].text().
<!-- fin -->

### Json

<!-- type: Json -->
Une valeur dont on ne connaît pas la forme : doc["joueurs"][0]["nom"].text().

Ses cas : `Null`, `Bool(value: bool)`, `Int(value: int)`, `Double(value: double)`, `Text(value: string)`, `List(items: Json[])`, `Object(fields: Json[string])`.

- `text()` → `string?`  
  Ce texte ; null si ce n'en est pas un.
- `toInt()` → `int?`  
  Ce nombre entier ; null si ce n'en est pas un.
- `toDouble()` → `double?`  
  Ce nombre, entier ou non ; null si ce n'en est pas un.
- `toBool()` → `bool?`  
  Ce booléen, true ou false ; null si ce n'en est pas un.
- `items()` → `Json[]`  
  Les éléments de ce tableau ; aucun si ce n'en est pas un.
- `fields()` → `Json[string]`  
  Les champs de cet objet, par leur nom ; aucun si ce n'en est pas un.
- `isNull()` → `bool`  
  Est-ce null, ou un champ absent ?
- `toString()` → `string`  
  Le texte JSON de cette valeur, sur une seule ligne.
<!-- fin -->

### JsonError

<!-- type: JsonError -->
Un texte qui n'est pas du JSON, ou qui ne contient pas ce que l'on attend. « message » dit où, et pourquoi.

- `message: string`  
  Un texte qui n'est pas du JSON, ou qui ne contient pas ce que l'on attend. « message » dit où, et pourquoi.
<!-- fin -->

Pour en savoir plus : [JSON](decisions.md#json).

## system

Les réglages, les autres programmes, la fin du programme. Ce qui est écrit après `gallop run x.gp` arrive dans `main(args: string[])`.

```gallop
let maison = getEnv("HOME") ?? "";
println(maison != "");
let code = runProgram("true", []);
println(if (code == null) "introuvable" else "fini avec ${code}");
```

```text
true
fini avec 0
```

<!-- méthodes: getEnv runProgram open exit -->
- `getEnv(nom: string)` → `string?`  
  Un réglage du système (variable d'environnement) ; null s'il n'existe pas.
- `runProgram(programme: string, arguments: string[])` → `int?`  
  Lance un autre programme et attend sa fin. Donne son code de fin, ou null s'il n'a pas pu être lancé.
- `open(cible: string)` → `bool`  
  Ouvre un fichier, un dossier ou une adresse web avec le programme habituel de l'ordinateur ; false si rien n'a pu l'ouvrir.
- `exit(code: int)`  
  Arrête aussitôt le programme avec ce code de fin, sans lancer les destructeurs ; 0 veut dire que tout va bien.
<!-- fin -->

Pour en savoir plus : [Erreurs, réglages et autres programmes](decisions.md#erreurs-réglages-et-autres-programmes).

## tasks

Faire plusieurs choses à la fois. Une tâche travaille sur une copie de ce qu'elle utilise : deux tâches ne se gênent donc jamais.

```gallop
let total = start(() => { var s = 0; for (let i in 1..1000) { s += i; } return s; });
println("pendant ce temps...");
println(total.wait());
println([1, 2, 3].parallelMap(x => x * x));
```

```text
pendant ce temps...
500500
[1, 4, 9]
```

<!-- méthodes: start isCancelled -->
- `start<T>(work: () => T)` → `Task<T>`  
  Lance cette fonction pendant que le programme continue. Elle travaille sur une copie de tout ce qu'elle utilise.
- `isCancelled()` → `bool`  
  A-t-on demandé à cette tâche de s'arrêter, avec cancel() ?
<!-- fin -->

<!-- tableau: parallelMap -->
- `t.parallelMap(calcul: (T) => valeur)` → `valeur[]`  
  Comme map, en se servant de tous les processeurs à la fois. Utile quand chaque calcul est long.
<!-- fin -->

### Task

<!-- type: Task -->
Une tâche qui renvoie un T, lancée par start.

- `wait()` → `T`  
  Attend sa fin, et donne ce qu'elle a renvoyé. Si une erreur l'a arrêtée, cette erreur sort d'ici.
- `wait(seconds: double)` → `T?`  
  Attend sa fin au plus ce nombre de secondes, et donne ce qu'elle a renvoyé ; null si elle n'est pas finie.
- `isDone()` → `bool`  
  Est-elle finie ? Répond tout de suite.
- `cancel()`  
  Lui demande de s'arrêter. Elle le fait à sa prochaine attente, ou d'elle-même en regardant isCancelled().
<!-- fin -->

### Channel

<!-- type: Channel -->
Une file de messages, par laquelle des tâches se parlent. Chaque message est une copie, et n'arrive qu'à une seule d'entre elles.

- `Channel()` → `Channel`  
  Un canal qui garde autant de messages qu'il en arrive.
- `Channel(size: int)` → `Channel`  
  Un canal qui garde au plus ce nombre de messages : quand il est plein, send attend.
- `send(message: T)` → `bool`  
  Envoie une copie de ce message ; false si le canal est fermé.
- `receive()` → `T?`  
  Attend le prochain message ; null si le canal est fermé et vide.
- `receive(seconds: double)` → `T?`  
  Attend le prochain message au plus ce nombre de secondes ; null s'il n'est rien arrivé.
- `close()`  
  Plus rien ne sera envoyé. Les messages déjà envoyés arrivent encore.
- `isDone()` → `bool`  
  N'y a-t-il plus rien à en attendre ? Il est vide, et fermé ou abandonné par toutes les autres tâches. Répond tout de suite.
<!-- fin -->

### TaskCancelled

<!-- type: TaskCancelled -->
Ce que lance wait() quand on a arrêté la tâche avec cancel() : elle n'a rien renvoyé.
<!-- fin -->

Pour en savoir plus : [Tâches](decisions.md#tâches).

## web

Demander une page, en servir.

<!-- à lire -->
```gallop
try {
    let r = httpGet("https://example.com");
    println(if (r.status == 200) r.body else "Le site répond ${r.status}");
} catch (e: NetworkError) {
    println("Panne : ${e.message}");
}
```

Et de l'autre côté, un site qui répond à un navigateur :

<!-- à lire -->
```gallop
serve(8080, r => match (r.path) {
    "/" => Response { body: "Bonjour !" };
    else => Response { status: 404, body: "Rien ici" };
});
```

<!-- méthodes: httpGet httpPost httpRequest download urlEncode serve -->
- `httpGet(url: string)` → `Response`  
  La page à cette adresse. Un site qui répond « 404 » a répondu : c'est à « status » de le dire.
- `httpPost(url: string, body: string)` → `Response`  
  Envoie ce texte à cette adresse, et donne la réponse.
- `httpRequest(verb: string, url: string, body: string, headers: string[string])` → `Response`  
  Une demande dont on choisit tout : httpRequest("PUT", url, texte, ["Accept": "application/json"]).
- `httpRequest(verb: string, url: string, bytes: int[], headers: string[string])` → `Response`  
  De même avec des octets, comme ceux d'une image : httpRequest("PUT", url, readBytes("photo.png")!, []).
- `download(url: string, path: string)`  
  Range dans un fichier ce qui se trouve à cette adresse, même une image. Le fichier n'est écrit que si tout est arrivé.
- `urlEncode(text: string)` → `string`  
  Un mot à mettre dans une adresse : "thé & café" donne "th%C3%A9%20%26%20caf%C3%A9".
- `serve(port: int, handler: (Request) => Response)`  
  Un serveur web : appelle cette fonction pour chaque demande, l'une après l'autre, sans jamais s'arrêter.
- `serve(host: string, port: int, handler: (Request) => Response)`  
  Un serveur web qui n'écoute que par une adresse : serve("localhost", 8080, ...) ne répond qu'aux programmes de cet ordinateur.
<!-- fin -->

### Response

<!-- type: Response -->
La réponse d'un site, ou celle d'un serveur web. Les noms des en-têtes reçus sont en minuscules.

- `status: int`  
  200 : tout va bien ; 404 : cette page n'existe pas.
- `body: string`  
  Le texte de la page.
- `headers: string[string]`  
  Ses en-têtes.
- `file: string?`  
  Pour serve : envoie ce fichier au lieu de « body ».
- `bytes()` → `int[]`  
  Les octets reçus, tels quels.
<!-- fin -->

### Request

<!-- type: Request -->
Ce qu'un navigateur demande à un serveur web.

- `verb: string`  
  GET, POST...
- `path: string`  
  /photos/été.png.
- `query: string[string]`  
  Ce qui suit « ? » : ?mot=chat donne ["mot": "chat"].
- `headers: string[string]`  
  Leurs noms sont en minuscules.
- `body: string`  
  Ce qu'il envoie.
- `host: string`  
  L'adresse du visiteur.
- `bytes()` → `int[]`  
  Les octets qu'il envoie, tels quels : une image, une archive...
- `form()` → `string[string]`  
  Les réponses d'un formulaire envoyé par POST.
<!-- fin -->

Pour en savoir plus : [Demander une page](decisions.md#demander-une-page) et [Un serveur web](decisions.md#un-serveur-web).

## network

Relier deux programmes, sur le même ordinateur ou sur deux.

```gallop
let serveur = listen("localhost", 0);       // 0 : n'importe quel port libre
let client = connect("localhost", serveur.port);
client.write("bonjour\n");
println(serveur.accept().readLine() ?? "parti");
```

```text
bonjour
```

<!-- méthodes: connect listen openUdp -->
- `connect(host: string, port: int)` → `Connection`  
  Se connecte à un programme qui attend sur ce port, sur cet ordinateur (« localhost ») ou sur un autre.
- `listen(port: int)` → `Server`  
  Attend des connexions sur ce port, venues de n'importe quel ordinateur. Avec 0, un port libre est choisi.
- `listen(host: string, port: int)` → `Server`  
  Attend des connexions sur ce port, par une seule adresse : listen("localhost", 7000) n'accepte que les programmes de cet ordinateur.
- `openUdp(port: int)` → `UdpSocket`  
  Pour recevoir des messages UDP sur ce port, et en envoyer.
- `openUdp()` → `UdpSocket`  
  Pour envoyer des messages UDP depuis un port libre, et recevoir les réponses.
<!-- fin -->

### Connection

<!-- type: Connection -->
Une connexion avec un autre programme, donnée par connect ou accept. Elle se ferme seule quand plus rien ne l'utilise.

- `host: string`  
  L'adresse de l'autre programme : 192.168.1.12.
- `port: int`  
  Et son port.
- `timeout: double`  
  Secondes d'attente au plus, avant une NetworkError ; 0 : sans limite.
- `readLine()` → `string?`  
  La prochaine ligne reçue, sans sa fin ; null si l'autre programme a fermé la connexion.
- `readInput(size: int)` → `string?`  
  Exactement ce nombre d'octets ; null si l'autre programme s'arrête avant.
- `readAll()` → `string`  
  Tout ce que l'autre programme envoie, jusqu'à ce qu'il ferme la connexion.
- `write(text: string)`  
  Envoie ce texte. Il n'ajoute pas de fin de ligne.
- `close()`  
  Ferme la connexion tout de suite. L'autre programme lit alors null.
<!-- fin -->

### Server

<!-- type: Server -->
Ce que donne listen : il attend les connexions des autres programmes.

- `port: int`  
  Utile après listen(0), qui choisit un port libre.
- `timeout: double`  
  Secondes d'attente au plus, avant une NetworkError ; 0 : sans limite.
- `accept()` → `Connection`  
  Attend qu'un programme se connecte.
- `close()`  
  N'attend plus personne. Les connexions déjà ouvertes continuent.
<!-- fin -->

### UdpSocket

<!-- type: UdpSocket -->
Ce que donne openUdp : il envoie et reçoit de petits messages, sans connexion. Certains peuvent se perdre.

- `port: int`  
  Le sien, que les autres programmes doivent connaître.
- `timeout: double`  
  Secondes d'attente au plus, avant une NetworkError ; 0 : sans limite.
- `send(host: string, port: int, text: string)`  
  Envoie un message, sans savoir s'il arrivera.
- `receive()` → `UdpMessage`  
  Attend le prochain message.
- `close()`  
  Ne reçoit plus rien, et libère son port.
<!-- fin -->

### UdpMessage

<!-- type: UdpMessage -->
Un message UDP reçu, et l'adresse à laquelle répondre.

- `text: string`  
  Ce qu'il dit.
- `host: string`  
  L'adresse de celui qui l'envoie.
- `port: int`  
  Et son port.
<!-- fin -->

### NetworkError

<!-- type: NetworkError -->
Une panne du réseau : adresse inconnue, connexion refusée, délai dépassé... « message » en donne la raison.

- `message: string`  
  Une panne du réseau : adresse inconnue, connexion refusée, délai dépassé... « message » en donne la raison.
<!-- fin -->

Pour en savoir plus : [Deux programmes qui se parlent](decisions.md#deux-programmes-qui-se-parlent) et [Messages UDP](decisions.md#messages-udp).

## window

Une fenêtre, le clavier, la souris, des boutons. Une fenêtre se dessine comme toute surface : voir [drawing](#drawing).

<!-- à lire -->
```gallop
let w = Window("Compteur", 320, 160);
var n = 0;
while (w.isOpen()) {
    w.clear(Color.White);
    w.text(30, 40, "${n}", 40, Color.DarkBlue);
    if (w.button(150, 45, "Encore") || w.wasPressed(Key.Space)) { n++; }
    w.show();
}
```

### Window

<!-- type: Window -->
Une fenêtre où dessiner. L'utilisateur peut l'agrandir : le dessin s'agrandit avec elle, sans changer de coordonnées.

- `Window(title: string, width: int, height: int)` → `Window`  
  Ouvre une fenêtre à ce nom, où dessiner sur cette largeur et cette hauteur.
- `title: string`  
  Ce qu'affiche sa barre.
- `isFullScreen: bool`  
  Elle occupe tout l'écran.
- `elapsed: double`  
  Secondes depuis l'image d'avant, 0.1 au plus.
- `mouseX: int`  
  Où est la souris, à partir du bord gauche du dessin.
- `mouseY: int`  
  Et à partir du haut.
- `wheel: double`  
  Crans de la molette depuis l'image d'avant, négatifs vers le bas.
- `typed: string`  
  Texte tapé depuis l'image d'avant, accents compris.
- `isOpen()` → `bool`  
  Faux dès que l'utilisateur la ferme, ou après close().
- `close()`  
  La ferme, comme le ferait l'utilisateur.
- `show()`  
  Montre ce qui vient d'être dessiné, et attend le moment de l'image suivante : il y en a 60 par seconde.
- `waitForInput(seconds: double)`  
  Après show() : dort tant que l'utilisateur ne touche à rien, au plus `seconds`. Pour une application qui ne bouge pas toute seule.
- `isDown(key: Key)` → `bool`  
  La touche est-elle enfoncée ?
- `wasPressed(key: Key)` → `bool`  
  Une touche vient-elle d'être enfoncée ? Vrai pendant une seule image, même si on la garde enfoncée.
- `wasTyped(key: Key)` → `bool`  
  Comme wasPressed, et encore vrai de temps en temps si la touche reste enfoncée : pour avancer dans une liste.
- `isMouseDown()` → `bool`  
  Le bouton gauche de la souris est-il enfoncé ?
- `isMouseDown(button: MouseButton)` → `bool`  
  De même, pour ce bouton.
- `wasClicked()` → `bool`  
  Le bouton gauche vient-il d'être enfoncé ?
- `wasClicked(button: MouseButton)` → `bool`  
  De même, pour ce bouton.
- `wasReleased()` → `bool`  
  Le bouton gauche vient-il d'être relâché ?
- `wasReleased(button: MouseButton)` → `bool`  
  De même, pour ce bouton.
- `button(x: double, y: double, label: string)` → `bool`  
  Dessine un bouton à la taille de son texte ; vrai quand on vient de cliquer dessus.
- `button(x: double, y: double, width: double, height: double, label: string)` → `bool`  
  Un bouton de cette taille. Un texte trop large s'y écrit plus petit.
- `field(x: double, y: double, width: double, value: string)` → `string`  
  Dessine un champ de texte ; donne son nouveau contenu : nom = w.field(20, 60, 200, nom);
- `focusField(x: double, y: double)`  
  Choisit le champ dessiné à cette place, comme le ferait un clic, avec le curseur à la fin de son texte.
- `isTyping()` → `bool`  
  Un champ reçoit-il ce que l'on tape ? Une touche ne devrait alors rien commander d'autre.
- `chooseFile()` → `string?`  
  Demande à l'utilisateur un fichier qui existe ; null s'il y renonce.
- `chooseFile(endings: string[])` → `string?`  
  De même, parmi ceux qui finissent ainsi : w.chooseFile(["json", "csv"]).
- `chooseNewFile(name: string)` → `string?`  
  Demande où enregistrer un fichier ; null si l'utilisateur y renonce. `name` : le nom proposé, ou un chemin entier. Le système demande avant d'en remplacer un.
- `chooseFolder()` → `string?`  
  Demande un dossier ; null si l'utilisateur y renonce.
<!-- fin -->

### Key

<!-- type: Key -->
Une touche du clavier. Une lettre est celle que montre la touche : Key.Z est bien « Z » sur un clavier français.

Ses cas : `A`, `B`, `C`, `D`, `E`, `F`, `G`, `H`, `I`, `J`, `K`, `L`, `M`, `N`, `O`, `P`, `Q`, `R`, `S`, `T`, `U`, `V`, `W`, `X`, `Y`, `Z`, `Digit0`, `Digit1`, `Digit2`, `Digit3`, `Digit4`, `Digit5`, `Digit6`, `Digit7`, `Digit8`, `Digit9`, `Left`, `Right`, `Up`, `Down`, `Space`, `Enter`, `Escape`, `Tab`, `Backspace`, `Delete`, `Insert`, `Home`, `End`, `PageUp`, `PageDown`, `Shift`, `Control`, `Alt`, `F1`, `F2`, `F3`, `F4`, `F5`, `F6`, `F7`, `F8`, `F9`, `F10`, `F11`, `F12`.
<!-- fin -->

### MouseButton

<!-- type: MouseButton -->
Un bouton de la souris.

Ses cas : `Left`, `Middle`, `Right`.
<!-- fin -->

Pour en savoir plus : [Fenêtres et dessin](decisions.md#fenêtres-et-dessin). Le paquet [elements](https://gallop-packages.darklash.fr/elements) apporte des onglets, des listes et des graphiques.

## drawing

Des formes, des couleurs, du texte, des images, dans une fenêtre ou directement dans un fichier.

```gallop
let c = Canvas(200, 100);
c.clear(Color.White);
c.rect(20, 20, 60, 60, Color.Gold);
c.circle(140, 50, 30, rgb(120, 190, 255));
c.save("dessin.png");
println(loadImage("dessin.png").width);
```

```text
200
```

<!-- méthodes: loadImage rgb -->
- `loadImage(path: string)` → `Image`  
  L'image de ce fichier .png, .jpg...
- `loadImage(path: string, width: int, height: int)` → `Image`  
  La même, réduite au besoin pour tenir dans cette largeur et cette hauteur, sans la déformer : bien moins de mémoire pour une photo.
- `rgb(red: int, green: int, blue: int)` → `Color`  
  Une couleur faite de rouge, de vert et de bleu, de 0 à 255.
- `rgb(red: int, green: int, blue: int, alpha: int)` → `Color`  
  Une couleur de rouge, de vert et de bleu, à moitié transparente si `alpha` vaut 128, et invisible s'il vaut 0.
<!-- fin -->

### Canvas

Une fenêtre sait faire tout cela aussi.

<!-- type: Canvas -->
Une surface où dessiner, sans fenêtre. Elle est d'abord transparente. (0, 0) est le coin en haut à gauche.

- `Canvas(width: int, height: int)` → `Canvas`  
  Une surface de cette taille, en pixels.
- `font: string?`  
  Un fichier .ttf ; null : la police habituelle.
- `clear(color: Color)`  
  Remplit tout de cette couleur.
- `point(x: int, y: int, color: Color)`  
  Un seul pixel.
- `setPixels(colors: int[])`  
  Remplace tout le dessin d'un coup. Il faut un nombre par pixel, ligne après ligne, écrit comme ceux de pixels().
- `setPixels(colors: int[], width: int, height: int)`  
  De même avec une image de cette taille, étirée pour tout remplir.
- `realWidth()` → `int`  
  Combien de pixels de l'écran elle occupe en largeur : plus que `width` si l'écran est très fin, ou si l'utilisateur a agrandi la fenêtre.
- `realHeight()` → `int`  
  Et en hauteur. Une image de cette taille donnée à setPixels est la plus nette possible.
- `line(x1: double, y1: double, x2: double, y2: double, thickness: double, color: Color)`  
  Un trait, d'un point à l'autre.
- `rect(x: double, y: double, width: double, height: double, color: Color)`  
  Un rectangle plein, dont (x, y) est le coin en haut à gauche.
- `rect(x: double, y: double, width: double, height: double, thickness: double, color: Color)`  
  Le tour d'un rectangle.
- `roundRect(x: double, y: double, width: double, height: double, radius: double, color: Color)`  
  Un rectangle plein, aux coins ronds.
- `circle(x: double, y: double, radius: double, color: Color)`  
  Un cercle plein, dont (x, y) est le centre.
- `circle(x: double, y: double, radius: double, thickness: double, color: Color)`  
  Le tour d'un cercle.
- `ellipse(x: double, y: double, radiusX: double, radiusY: double, color: Color)`  
  Une ellipse pleine, dont (x, y) est le centre.
- `polygon(points: double[], color: Color)`  
  La forme pleine qui passe par ces points : [x1, y1, x2, y2, x3, y3...].
- `polygon(points: double[], thickness: double, color: Color)`  
  Le tour de cette forme.
- `text(x: double, y: double, text: string, size: double, color: Color)`  
  Un texte, dont (x, y) est le coin en haut à gauche. Il peut avoir plusieurs lignes.
- `textWidth(text: string, size: double)` → `double`  
  La largeur qu'aurait ce texte, pour le centrer par exemple.
- `textHeight(size: double)` → `double`  
  La hauteur d'une ligne de texte, pour la centrer par exemple.
- `image(image: Image, x: double, y: double)`  
  Une image, dont (x, y) est le coin en haut à gauche.
- `image(image: Image, x: double, y: double, width: double, height: double)`  
  Une image à cette taille, dont (x, y) est le coin en haut à gauche.
- `image(image: Image, x: double, y: double, width: double, height: double, angle: double)`  
  Une image à cette taille, tournée autour de son centre de cet angle, en degrés, dans le sens d'une montre.
<!-- fin -->

### Image

Un `Canvas` et une fenêtre sont aussi des images.

<!-- type: Image -->
Une image lue par loadImage, ou faite par un programme.

- `width: int`  
  Sa largeur, en pixels.
- `height: int`  
  Sa hauteur.
- `isSmooth: bool`  
  Adoucie quand on l'agrandit ; false : ses pixels restent des carrés bien nets.
- `colorAt(x: int, y: int)` → `Color`  
  La couleur de ce pixel. En dehors de l'image, une couleur invisible.
- `pixels()` → `int[]`  
  Tous ses pixels, ligne après ligne, un nombre chacun : 0xFFE62937, l'opacité, puis le rouge, le vert et le bleu. Bien plus rapide que colorAt.
- `part(x: int, y: int, width: int, height: int)` → `Image`  
  Un morceau de cette image, dans une nouvelle : une case d'une planche de personnages.
- `save(path: string)`  
  Écrit l'image dans un fichier .png.
<!-- fin -->

### Color

<!-- type: Color -->
Une couleur : Color.Red, ou rgb(120, 190, 255).

Ses cas : `Black`, `White`, `Gray`, `LightGray`, `DarkGray`, `Red`, `DarkRed`, `Orange`, `Gold`, `Yellow`, `Beige`, `Brown`, `Green`, `LightGreen`, `DarkGreen`, `Cyan`, `LightBlue`, `Blue`, `DarkBlue`, `Purple`, `Magenta`, `Pink`, `Rgb(red: int, green: int, blue: int, alpha: int)`.

- `red()` → `int`  
  Sa part de rouge, de 0 à 255.
- `green()` → `int`  
  Sa part de vert, de 0 à 255.
- `blue()` → `int`  
  Sa part de bleu, de 0 à 255.
- `alpha()` → `int`  
  Son opacité, de 0 à 255 : 0 pour une couleur invisible.
<!-- fin -->

### MediaError

<!-- type: MediaError -->
Une fenêtre qui ne s'ouvre pas, une image ou un son illisible... « message » en donne la raison.

- `message: string`  
  Une fenêtre qui ne s'ouvre pas, une image ou un son illisible... « message » en donne la raison.
<!-- fin -->

Pour en savoir plus : [Dessiner](decisions.md#dessiner) et [Images](decisions.md#images).

## sound

Jouer des sons.

<!-- à lire -->
```gallop
let pas = loadSound("pas.wav");
pas.volume = 0.5;
pas.play();
pas.wait();
```

<!-- méthodes: loadSound -->
- `loadSound(path: string)` → `Sound`  
  Le son de ce fichier .wav.
<!-- fin -->

### Sound

<!-- type: Sound -->
Un son lu par loadSound.

- `volume: double`  
  Pour les prochains play() et loop() : 0 pour le silence, 1 pour le son tel quel.
- `play()`  
  Le fait entendre, sans attendre la fin. Le même son peut se superposer à lui-même.
- `loop()`  
  Le répète jusqu'à stop().
- `stop()`  
  Le fait taire.
- `isPlaying()` → `bool`  
  L'entend-on encore ?
- `wait()`  
  Attend que play() ait fini, dans un programme qui n'a pas de fenêtre.
<!-- fin -->

Pour en savoir plus : [Sons](decisions.md#sons).

## test

Vérifier son programme. Les tests s'écrivent à côté du code, et `gallop test` les lance ; `gallop run` et `gallop build` les ignorent.

<!-- à lire -->
```gallop
method(int) triple(n: int) { return 3 * n; }

test "triple un nombre" {
    check(triple(4) == 12);
    check(triple(0) == 0);
}
```

<!-- méthodes: check -->
- `check(condition: bool)`  
  Dans un test, l'arrête si cette condition est fausse.
<!-- fin -->

Pour en savoir plus : [Tests](decisions.md#tests).

## Ce qui s'ajoute

Ces bibliothèques-là s'ajoutent à un [projet](decisions.md#projets-et-paquets), par exemple avec `gallop add csv`, puis s'importent : `import csv;`.

| Paquet | Pour |
|---|---|
| [charts](https://gallop-packages.darklash.fr/charts) | courbes, barres, points et camemberts, dans une fenêtre ou une image |
| [commands](https://gallop-packages.darklash.fr/commands) | les commandes d'un programme, son aide et ses refus |
| [csv](https://gallop-packages.darklash.fr/csv) | lire et écrire les tableaux des tableurs et des banques |
| [documents](https://gallop-packages.darklash.fr/documents) | enregistrer le travail de quelqu'un sans jamais le perdre |
| [elements](https://gallop-packages.darklash.fr/elements) | boutons, onglets, champs, listes et graphiques pour les fenêtres |
| [french](https://gallop-packages.darklash.fr/french) | nombres, montants, pluriels et dates en français |
| [markdown](https://gallop-packages.darklash.fr/markdown) | faire une page web d'un texte écrit comme sur GitHub |
| [maths](https://gallop-packages.darklash.fr/maths) | matrices, nombres complexes, Fourier, équations et statistiques |
| [native](https://gallop-packages.darklash.fr/native) | Vulkan, OpenGL et SDL3 entiers, tels que le C les donne ; Linux et Windows |
| [paths](https://gallop-packages.darklash.fr/paths) | nom, dossier et extension d'un fichier, et dossiers de l'utilisateur |
| [sqlite](https://gallop-packages.darklash.fr/sqlite) | garder beaucoup de données dans un fichier, et l'interroger ; Linux seulement |
| [terminal](https://gallop-packages.darklash.fr/terminal) | couleurs, questions et tableaux dans un terminal |
| [toml](https://gallop-packages.darklash.fr/toml) | des réglages faits pour être écrits à la main |
| [website](https://gallop-packages.darklash.fr/website) | un site ou un petit service : adresses, pages, formulaires |
| [zip](https://gallop-packages.darklash.fr/zip) | faire, lire et ouvrir des archives ZIP |

`gallop search`, ou [gallop-packages.darklash.fr](https://gallop-packages.darklash.fr), montre ceux du moment. Une bibliothèque écrite en C, installée sur l'ordinateur, [s'appelle directement](decisions.md#appeler-du-c).
