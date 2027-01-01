# Référence de Gallop

Cette page décrit tout ce que fait Gallop aujourd'hui, partie par partie : c'est elle qui fait foi. Pour apprendre le langage, mieux vaut commencer par [le guide](guide.md) ; pour
retrouver une méthode, par [la bibliothèque standard](library.md) ; pour savoir ce que vaut Gallop, par [ses forces et ses faiblesses](strengths.md).

La [spécification 0.1](specification-0.1.md), le texte de départ, laissait volontairement des points ouverts : voici [comment ils ont été
tranchés](#depuis-la-spécification).

Les exemples de cette page sont compilés à chaque vérification de Gallop, et une ligne marquée `// erreur : ...` doit être refusée avec ce message.

## En un coup d'œil

Les choix du langage, sur une ligne chacun, confirmés par son auteur du 22 au 30 décembre 2026. Le détail est dans les chapitres qui suivent.

| Sujet | Décision |
|---|---|
| Taille de `int` | 64 bits signés |
| `10.5` sans type indiqué | `double`, sauf là où un `float` est attendu |
| `printf` | n'ajoute pas de retour à la ligne, comme en C ; `println` en ajoute un |
| `null` | interdit par défaut ; `T?` autorise `null` et oblige à le tester, pour tous les types |
| Valeur si `null` | `ages["Max"] ?? 0` ; la partie de droite n'est calculée que si besoin |
| Sortir si c'est `null` | `let texte = readFile(chemin) ?? return null;`, et de même `?? throw ...`, `?? continue`, `?? break`, `?? exit(1)` |
| Dire quelque chose avant de sortir | `let n = texte.toInt() ?? { println("Pas un nombre."); continue; };` ; ce bloc s'en va, ou donne une valeur avec `give` |
| Accès si non `null` | `ami?.nom` est un `string?` ; `ami?.salue();` ne fait rien si `ami` est `null` |
| Suite d'un accès | `?.` s'écrit une seule fois : `ami?.nom.length`, `ami?.photos[0].nom` ; si `ami` est `null`, tout le reste est sauté |
| Changer à travers `?.` | `ami?.age = 3;`, `ami?.age += 1;` : rien si `ami` est `null` |
| Comparer une valeur qui peut être `null` | `mot == "PNG"` : faux si `mot` est `null` ; deux `null` sont égaux ; `<` et `>` restent refusés |
| Après `if (mot == "PNG")` | `mot` n'est plus `null` dans ce bloc, ni après `if (mot != "PNG") { return; }` |
| Remplir si `null` | `cache ??= calcule();`, pour une variable, un champ, un élément ou une clé absente |
| Tester un champ, ou le résultat d'un appel | `if (let limite = c.limite) { ... }` : `limite` est un `int`, connu dans ce bloc ; aussi avec `while` et `&&` |
| Copier en changeant quelques champs | `let suivante = o with { jour: demain };`, pour une struct ou un objet ; `o` ne change pas |
| Ajouter une méthode à un type existant | `method(string) DateTime.nomDuMois() { ... }`, puis `now().nomDuMois()` ; elle ne voit pas ce qui est `private` |
| Chercher dans un texte | comme dans un tableau : `code.all(c => c >= '0')`, `any`, `find`, et `filter`, qui renvoie un texte |
| Créer un objet | accolades, ou constructeur si la classe en déclare un |
| Méthodes de struct | peuvent modifier la struct, sans rien annoncer ; refusées alors sur une valeur `let` |
| Méthodes d'enum | après les cas, sans rien pour les séparer |
| Tableaux | `int[]`, extensibles, partagés comme un objet ; `.copy()` pour une copie |
| Tableau de taille fixe | `int[3]`, copié comme une struct ; `let` interdit donc aussi d'en changer les éléments |
| Remplir un tableau | `[0; 16]` : « 0, seize fois » ; aussi pour un `int[]`, avec une taille calculée |
| Grille | `int[3][4]` : 3 lignes de 4 colonnes, dans l'ordre des indices |
| Constante globale | `let TAILLE = 16;` en dehors des méthodes, comme une variable `let` |
| Ce qu'elle peut contenir | une valeur connue d'avance ; elle sert donc aussi de taille (`int[TAILLE]`) et de motif |
| Parcours d'un tableau | `for (let x in t)` |
| Numéroter les éléments | `for (let i, x in t)`, indice puis élément ; aussi pour un texte |
| Compter | `for (let i in 1..10)` va jusqu'à 10 ; `for (let i in 0..<10)` s'arrête avant 10 |
| Garder une suite | `let cases = 0..9;`, de type `int..` ; elle se donne à une méthode : `method f(permis: int..)` ; `cases.contains(12)`, `cases.map(i => i * 2)` |
| Compter autrement que de 1 en 1 | `for (let i in 0..100 by 5)`, `for (let i in 10..1 by -1)` ; `by` reste un nom ailleurs |
| Suite dans un `match` | `0..9 => ...;`, `'a'..'z' => ...;` ; deux cas qui se recouvrent sont refusés |
| Comparer deux struct | `a == b`, sans rien écrire : tous les champs doivent être égaux ; `t.contains(a)` aussi |
| Comparer deux tableaux `int[]` | `a == b` compare leur contenu : mêmes éléments, dans le même ordre |
| Comparer deux dictionnaires | `==` aussi : mêmes clés, avec les mêmes valeurs ; l'ordre ne compte pas |
| Struct qui contient un tableau ou un dictionnaire | se compare aussi, avec leur contenu ; elle ne peut toujours pas servir de clé |
| Struct que `==` ne compare pas | celle qui contient une fonction ; l'erreur nomme le champ |
| Savoir si deux noms désignent le même tableau | pas pour le moment |
| Comparer d'autres valeurs composées | `==` aussi entre enums qui transportent des données, et entre tableaux de taille fixe |
| Afficher une struct | comme on l'écrit dans le code : `Joueur { nom: "Zoé", score: 3 }`, dans `println` comme dans `"${j}"` |
| Choisir son texte | `method(string) toString() { ... }`, dans une struct, un enum ou une classe |
| Afficher d'autres valeurs composées | aussi : `[1, 2, 3]`, `["Zoé": 12]`, `Rond(2.0)` |
| Afficher un objet | si sa classe écrit `toString()` ; sinon c'est refusé, et l'erreur nomme le champ |
| Tri | `t.sort()` et `t.sortBy(x => critère)` modifient le tableau lui-même ; `t.sortDown()` et `t.sortDownBy(...)` trient à l'envers |
| Retirer au milieu | `t.removeAt(position)` |
| Le dernier élément | `t.last()`, sans le retirer, et `texte.last()`, son dernier caractère ; s'il n'y en a pas, le programme s'arrête, comme avec `pop()` |
| Ajouter tout un tableau | `t.pushAll(autre)` à la fin, `t.insertAll(1, autre)` au milieu ; aussi `t.pushAll(1..5)`, et `lettres.pushAll("abc")` |
| Réunir deux tableaux | `a + b` en fait un nouveau, sans changer ni `a` ni `b` |
| `a += b` entre tableaux | refusé : le message montre `a.pushAll(b)`, qui change le tableau, et `a = a + b`, qui en fait un nouveau |
| Un tableau de tableaux | `[[1, 2], [3]].flatten()` donne `[1, 2, 3]` |
| Réunir deux dictionnaires | `ages.setAll(autres)` ; une clé déjà là prend la nouvelle valeur |
| Fonctions de calcul | directement par leur nom : `sqrt(2)`, `max(0, vie - 3)`, `cos(PI / 4)` ; une méthode du programme qui porte le même nom passe devant |
| Arrondir | `round(3.7)`, `floor(3.7)` et `ceil(3.2)` donnent un `int` |
| Puissance | `pow(2, 10)` ; deux `int` donnent un `int` |
| Un nombre trop grand | un calcul qui sort des `int` [arrête le programme](#un-nombre-trop-grand), avec les deux nombres dans le message |
| Le dépasser exprès | `h = wrap(h * 31 + n);` : après le plus grand `int` vient le plus petit |
| Calculer sur un tableau | `t.sum()`, `t.min()`, `t.max()` ; les deux derniers donnent `null` si le tableau est vide |
| Nombre entier au hasard | `random(1..6)`, avec une suite écrite comme dans un `for` |
| Nombre à virgule au hasard | `random()`, de 0 compris à 1 non compris |
| Hasard et tableaux | `t.shuffle()` mélange le tableau lui-même ; `t.pick()` en donne un élément, et arrête le programme s'il est vide |
| Rejouer les mêmes tirages | `seedRandom(42)` ; sans lui, ils changent à chaque lancement |
| Faire une pause | `sleep(0.5)`, en secondes |
| Mesurer une durée | `clock()`, des secondes qui ne reculent jamais ; seule la différence entre deux appels a un sens |
| Date et heure | `now()` donne une struct `DateTime` : `year`, `month`, `day`, `hour`, `minute`, `second`, `weekday` |
| Afficher une date | `2026-12-23 20:05:41` |
| Créer une date | `date(2026, 12, 25)`, ou `date(2026, 12, 31, 20, 30, 0)` avec l'heure ; une date impossible arrête le programme |
| Lire une date dans un texte | `"2026-12-25".toDate()`, `null` si le texte ne convient pas |
| Comparer des dates | `a < b`, la plus ancienne est la plus petite ; `sort()` et `sortBy()` les classent aussi |
| Temps entre deux dates | `now().daysUntil(noel)` en jours, `secondsUntil` en secondes ; négatif si la date est passée |
| Décaler une date | `t.addDays(10)`, `addMonths`, `addYears`, `addHours`, `addMinutes`, `addSeconds` donnent une nouvelle date |
| Aligner un texte | `nom.alignLeft(10)`, `alignRight`, `alignCenter` : complété jusqu'à 10 caractères |
| Aligner un nombre | directement : `score.alignRight(5)` ; aussi un `char` ou un `bool` |
| Texte plus long que la place | il reste entier, et la ligne est décalée |
| Compléter avec autre chose que des espaces | `nom.alignLeft(12, '.')`, `minute.alignRight(2, '0')` |
| Remplacer un texte | `phrase.replace(",", ";")`, partout où il apparaît |
| Remplacer une seule fois | `ligne.replaceFirst("=", " : ")`, la première |
| Plusieurs remplacements | ils s'enchaînent : `s.replace("<", "&lt;").replace(">", "&gt;")` |
| Majuscules et minuscules | `nom.toUpper()`, `nom.toLower()`, accents compris ; aussi sur un `char` |
| Texte sur plusieurs lignes | entre `"""`, seuls au début et à la fin ; les `"` sont libres à l'intérieur |
| Décalage de ce texte | celui des `"""` de fin est retiré de chaque ligne ; le reste est gardé |
| Fin de ce texte | sans retour à la ligne ; une ligne vide avant la fin en ajoute un |
| `${nom}` et `\n` dans ce texte | comme dans un texte ordinaire |
| Montrer une erreur | dans un cadre, avec la ligne du programme ; de même quand `gallop run` ou `gallop test` s'arrête en route |
| Ce que dit une erreur | une phrase qui dit « tu », puis à part la solution, et la raison quand la règle surprend : [des exemples](#messages-derreur) |
| Écrire un test | `test "calcule une aire" { ... }`, à côté du code ; `gallop run` et `gallop build` ne le lancent pas |
| Vérifier un résultat | `check(aire(3, 4) == 12);`, pour toute condition ; les deux valeurs comparées s'affichent en cas d'échec |
| Après une vérification fausse | ce test s'arrête, les autres continuent |
| Tests lancés | `gallop test jeu.gp` lance ceux de `jeu.gp` et des fichiers qu'il importe |
| Fonction écrite sur place | `x => valeur`, ou `(x: int) => { ... return ...; }` |
| Type d'une fonction | `(int) => bool` ; sans valeur renvoyée : `(string) => void` |
| `var` utilisée par une fonction | partagée : la fonction voit et peut faire les changements |
| Méthode comme valeur | par son nom sans parenthèses : `numbers.filter(isEven)` |
| Longueur et indices d'un texte | en caractères : `"Épona".length` vaut 5 |
| Un caractère | type `char`, écrit `'a'` |
| Texte vers nombre | `toInt()` et `toDouble()` renvoient `int?` et `double?`, `null` en cas d'échec |
| Saisie | `readLine()` renvoie une `string?`, `null` à la fin de l'entrée |
| Lire un nombre exact d'octets | `readInput(42)` renvoie une `string?`, `null` si l'entrée se termine avant |
| Gallop dans un éditeur de texte | `gallop lsp`, écrit en Gallop, lui répond ; il convient à tous ceux qui connaissent le protocole LSP |
| Extension VS Code | couleurs, erreurs pendant la frappe, survol, définition, plan, complétion, boutons ▶ Lancer, Déboguer et ▶ Tester |
| Suivre un programme pas à pas | dans VS Code : un clic dans la marge, puis « Déboguer » ; les valeurs se montrent [écrites en Gallop](#déboguer) |
| Lire et écrire un fichier | `readFile(chemin)`, `readLines(chemin)`, `writeFile(chemin, texte)`, `appendFile(chemin, texte)` |
| Lire et écrire des octets | `readBytes("photo.png")` donne un `int[]?`, des nombres de 0 à 255 ; `writeBytes(chemin, tableau)` et `appendBytes` les écrivent |
| Un nombre qui n'est pas un octet | arrête le programme avec un message, avant de toucher au fichier |
| Un nombre sur plusieurs octets | `octets.intAt(16, 4)`, le plus fort d'abord, ou `littleIntAt` ; pour écrire, `pushInt(n, 4)` et `pushLittleInt(n, 4)` |
| Un nombre à virgule en octets | `octets.pushDouble(1.5, 8)` et `octets.doubleAt(0, 8)`, sur 4 ou 8 octets ; aussi `pushLittleDouble` et `littleDoubleAt` |
| Autour des octets | `"é".toBytes()`, `octets.toText()`, `readBytes(chemin, 0, 12)`, `fileSize(chemin)`, `httpGet(url).bytes()` |
| Lire un nombre dans une autre base | `"ff".toInt(16)`, `"1010".toInt(2)` |
| Fichier illisible | `null` à la lecture, `false` à l'écriture |
| Arguments du programme | `method main(args: string[])`, facultatif |
| Contenu d'un dossier | `listFolder("photos")`, un `string[]?` de noms dans l'ordre ; `folderExists`, `createFolder` |
| Déplacer, copier un fichier | `moveFile(ancien, nouveau)`, `copyFile(ancien, nouveau)`, sans jamais écraser un autre fichier ; `replaceFile(ancien, nouveau)` prend sa place |
| Un dossier entier | `copyFolder(ancien, nouveau)`, `moveFolder(ancien, nouveau)`, `deleteWholeFolder(chemin)` ; `deleteFolder` n'efface toujours qu'un dossier vide |
| Tous les fichiers d'un dossier | `listAllFiles("photos")`, un `string[]?` de chemins, sous-dossiers compris |
| Jeter sans perdre | `moveToTrash("vieux.txt")` : à la corbeille, d'où l'on peut le reprendre |
| Dossier provisoire | `createTempFolder()` ; il s'efface tout seul à la fin du programme |
| Emporter un fichier dans l'exécutable | `readFile(inside("style.css"))!`, `loadImage(inside("images/logo.png"))` ; le chemin part du dossier de ce fichier `.gp` |
| Ouvrir avec le programme habituel | `open("notes.pdf")`, `open("photos")`, `open("https://example.com")` ; `false` si rien n'a pu l'ouvrir |
| Le vrai chemin d'un fichier | `fullPath("../photos")`, un `string?` : depuis la racine, sans `..` ni lien |
| Rendre un fichier exécutable | `makeExecutable("mon-jeu")`, `false` en cas d'échec |
| Arrêter le programme | `exit(2)`, de n'importe où ; les destructeurs ne se lancent pas |
| Utiliser un autre fichier | `import lexer;`, ou `import outils.texte;` pour `outils/texte.gp` |
| Deux imports déclarent le même nom | le nom court est refusé ; `cartes.Point` ou `dessin.Point` précise lequel |
| Projet | un dossier avec un `gallop.toml`, que crée `gallop new mon-jeu` ; `gallop run`, `test` et `build` s'y passent de fichier |
| Bibliothèque standard | rien à importer : `sqrt(2)`, `readFile(chemin)` ; `math`, `files`... sont les noms des chapitres de [sa page](library.md) |
| Utiliser le code de quelqu'un d'autre | `gallop add elements`, puis `import elements;` ; `gallop search bouton` cherche dans le [registre](#le-registre) |
| D'où viennent les paquets | du [registre](#le-registre), par leur nom ; ou d'un dépôt git, dont une version est l'étiquette `v1.2.0`, ou d'un dossier : `gallop add https://github.com/zoe/couleurs`, `gallop add ../outils`. Hors du registre, gallop [prévient](#ailleurs-que-dans-le-registre) |
| Publier un paquet | `gallop publish 1.2.0` lance les tests, pose l'étiquette git et, après `gallop login`, envoie cette version au registre |
| Ce qu'un fichier rend utilisable | tout, sauf ce que `private` précède |
| Membre `private` d'un type | utilisable dans ce type seulement, même par le reste du même fichier |
| Créer une valeur qui a des champs `private` | ils ne s'écrivent pas non plus entre les accolades |
| Champ `static` | `static let MAX = 4;` ne change pas, `static var total: int = 0;` peut changer |
| Valeur de départ d'un `static var` | fixée d'avance ; rien ne s'exécute avant `main` |
| Ce que gardent les champs `static` à la fin | il disparaît après `main`, et les destructeurs se lancent |
| Nommer un membre `static` | `Joueur.total` ; dans les méthodes de `Joueur`, `total` suffit |
| Annoncer une interface | `class Chien implements Animal, Nageur { ... }` |
| Qui peut l'implémenter | les classes seulement : la valeur désigne l'objet lui-même |
| Corps de méthode dans une interface | permis : les classes reçoivent alors la méthode toute faite |
| Remplacer une méthode reçue | `override method(string) salut() { ... }`, obligatoire |
| Deux interfaces donnent un corps à la même méthode | erreur : la classe doit écrire le sien |
| Appeler la version de l'interface que l'on remplace | non, pas pour le moment ; `super` désigne la classe parente |
| Méthode `private` d'une interface | permise avec un corps, pour aider les autres |
| Retrouver la classe d'un objet | `if (animal is Chien(c)) { c.rapporte(); }`, ou par `match` |
| Hériter d'une classe | `class Chien extends Animal { ... }` ; une seule classe parente, et `extends` avant `implements` |
| Classes dont on peut hériter | toutes, sans rien écrire de plus |
| Remplacer une méthode de la classe parente | `override method cri() { ... }`, obligatoire là aussi |
| Appeler la classe parente | `super(nom);` pour son constructeur, `super.cri()` pour sa version d'une méthode |
| Classe dont on ne crée pas d'objet | `abstract class Forme { abstract method(double) aire(); }` : celles qui en héritent écrivent `aire` |
| `private` et héritage | caché aussi aux classes qui héritent ; `protected` leur ouvre un membre, à elles seules |
| Code lancé quand un objet disparaît | `destructor() { ... }`, dans une classe |
| Plusieurs objets disparaissent ensemble | le dernier créé d'abord |
| Objet que son destructeur range quelque part | arrêt du programme, avec un message |
| Destructeurs quand le programme s'arrête sur une erreur | ils ne se lancent pas |
| Type générique | `class Pile<T> { ... }`, de même pour une struct, un enum et une interface ; T est choisi plus tard |
| Méthode générique | `method(T?) premier<T>(t: T[])` : T s'annonce après le nom |
| Choisir les types | `Pile<int> { }`, seulement s'ils ne se devinent pas : `Paire { a: 1, b: "x" }` suffit |
| Ce que l'on peut faire d'un `T` | tout ce que sait faire le vrai type ; rien à annoncer, et l'erreur montre l'appel en cause |
| Déclarer une erreur | `exception SoldeInsuffisant { manque: int; }`, comme une struct |
| La lancer | `throw SoldeInsuffisant { manque: 5 };` |
| L'attraper | `try { ... } catch (e: SoldeInsuffisant) { ... } catch (e) { ... } finally { ... }` : un bloc par type, et `catch (e)` pour toutes les autres |
| Annoncer les erreurs qu'une méthode peut lancer | non, rien à écrire |
| Erreur que rien n'attrape | arrêt du programme, avec son contenu et la ligne du `throw` |
| Fautes du programme (division par zéro, indice hors limites, `!` sur `null`) | elles ne s'attrapent pas : arrêt, comme avant |
| Appeler du C | `extern "zlib.h" { method(string) zlibVersion(); }` : le nom du fichier, puis ce que l'on en utilise |
| Bibliothèque déjà installée | `extern "libz.so.1" { method(uint32) crc32(...); }` : son nom à elle, et la taille des nombres qu'elle renvoie |
| Si elle manque sur l'ordinateur | arrêt dès le départ, avec son nom |
| La même sous Windows | `extern "libSDL3.so.0" or "SDL3.dll" { ... }` : un seul bloc, avec le nom qu'elle a sous chaque système |
| Fonction dont on n'a que l'adresse | `extern find { method glClear(mask: uint32); }` : la méthode `find` du programme reçoit son nom, et renvoie son adresse |
| Bibliothèque à ajouter | dans le fichier aussi : `extern "zlib.h" link "z" { ... }` |
| Objet que le C donne par son adresse | un type par objet : `class SDL_Window;`, que le programme rend lui-même au C |
| Constante du C | `let Z_BEST_SPEED: int;` ; pour une bibliothèque nommée, `let Z_BEST_SPEED = 1;` à côté du bloc |
| Son propre code C | `extern "pont.c" { ... }`, un fichier à côté du `.gp` |
| Struct du C | `struct SDL_FRect { x: float; y: float; }`, qui se crée, se lit et se passe comme les autres |
| Donner une fonction au C | permis ; une erreur lancée dedans ne peut pas traverser le C |
| Imports en chaîne | non : chaque fichier importe lui-même ce qu'il utilise |
| Même nom dans deux fichiers | erreur, seulement si ce nom est utilisé |
| `enum` | chaque cas peut transporter des données : `Circle(radius: double)` |
| Nom d'un cas | `Direction.North` ; dans un `match`, `North` suffit |
| `match` | `North => ...;`, un seul cas exécuté, sans `break` |
| Un seul cas | `let vide = f is Vide;`, `if (f is Rond(r) && r > 10) { ... }` : après `is`, un cas de `match`, avec ses noms |
| Un cas parmi plusieurs | `if (c is ' ' or '\t') { ... }`, `f is Rond or Carre` : la valeur n'est écrite qu'une fois |
| Dictionnaires | `int[string]`, écrits `["Zoé": 12]`, partagés comme un tableau |
| Struct comme clé | `visites[Point { x: 1, y: 2 }] = 5;`, si tous ses champs peuvent eux-mêmes servir de clé |
| Objet comme clé | `let points: int[Joueur] = []; points[zoe] = 3;` : deux joueurs du même nom sont deux clés, comme le dit `==` |
| Clé absente | `ages["Max"]` est un `int?`, donc `null` |
| Compter | `(coups[monstre] ?? 0) += 1;` : la valeur de départ est écrite, jamais devinée |
| Parcours d'un dictionnaire | `for (let name, age in ages)`, clé puis valeur |
| `match` comme valeur | permis : `let text = match (d) { ... };` |
| Un cas sur plusieurs lignes | `Liste(points) => { ...; give texte; }` : `give` donne la valeur du cas |
| `if` comme valeur | `let text = if (n > 1) "points" else "point";`, sans accolades |
| Calculer sur les bits | `a & b`, `a \| b`, `a ^ b`, `~a`, `a << 2`, `a >> 2` ; `&`, `\|` et `^` valent aussi entre deux `bool` |
| Priorité de ces calculs | avant les comparaisons : `n & 1 == 0` se lit `(n & 1) == 0` |
| Décaler un nombre négatif | `>>` garde le signe, `>>>` met des 0 |
| Autour des bits | `\|=`, `&=`, `^=`, `<<=`, `>>=`, `n.toHex(6)`, `n.toBinary(8)`, `n.countBits()`, `n.lowestBit()` |
| Lire une page web | `httpGet(url)` donne une `Response` : `status`, `body` et `headers` ; https compris |
| Panne du réseau | l'exception `NetworkError`, dont `message` donne la raison |
| Deux programmes qui se parlent | `listen(7000)` et `accept()` d'un côté, `connect("localhost", 7000)` de l'autre ; puis `readLine()` et `write()` |
| Un serveur web | `serve(8080, r => Response { body: "Bonjour ${r.path}" });` |
| Autour du web | `httpPost`, `httpRequest`, `download(url, "photo.png")`, et `openUdp` pour de petits messages |
| Lire du JSON | `fromJson<Joueur>(texte)`, ou `parseJson(texte)` quand on ne connaît pas sa forme : `doc["nom"].text()` |
| JSON qui ne convient pas | l'exception `JsonError`, dont `message` dit où et pourquoi |
| Écrire du JSON | `toJson(joueur)`, et `toJson(joueur, 4)` sur plusieurs lignes |
| Champ qui a un autre nom en JSON | `prenom: string as "first-name";` |
| Classes et enums en JSON | les classes sans `constructor`, comme une struct ; un enum : `"Nord"`, ou `{"Rond": {"rayon": 2}}` |
| Ouvrir une fenêtre | `let w = Window("Balle", 800, 600);`, puis une boucle à soi : `while (w.isOpen()) { w.clear(Color.White); ... w.show(); }` |
| Clavier et souris | des questions directes : `w.isDown(Key.Right)`, `w.wasPressed(Key.Space)`, `w.wasClicked()`, `w.mouseX`, `w.typed` |
| Couleurs | `Color.Red`, ou `rgb(120, 190, 255)` ; un quatrième nombre pour la transparence |
| Images et sons | `loadImage("chat.png")` et `w.image(chat, 100, 50)` ; `loadImage("photo.jpg", 400, 300)` la réduit ; `loadSound("pan.wav")` et `pan.play()` |
| Boutons et champs | `if (w.button(20, 20, "Valider")) { ... }` et `nom = w.field(20, 60, 200, nom);` |
| Dessiner sans fenêtre | `Canvas(400, 300)`, avec les mêmes méthodes, puis `save("dessin.png")` |
| Faire deux choses à la fois | `let t = start(() => compte(f));` lance une tâche, et `t.wait()` donne ce qu'elle renvoie |
| Ce qu'une tâche peut changer | sa propre copie ; `total++` sur une variable extérieure est refusé, avec une explication |
| Tâches qui se parlent | `Channel<string>()`, puis `send`, `receive`, `close`, et `for (let l in canal)` |
| Tout un tableau à la fois | `photos.parallelMap(p => reduis(p))`, avec tous les processeurs, dans le même ordre |
| Suivre une tâche | `t.isDone()` répond tout de suite, et `t.wait(2)` attend au plus 2 secondes |
| Arrêter une tâche | `t.cancel()` : à sa prochaine attente, ou quand elle regarde `isCancelled()` ; jamais au milieu d'un calcul |
| Plusieurs visiteurs sur un serveur web | sans rien changer au programme ; sa fonction reste appelée pour une demande à la fois |

Tout le reste est **provisoire** : ce que fait le compilateur aujourd'hui, pas une règle
définitive du langage.

## L'écriture

```gallop
// Un commentaire va jusqu'à la fin de la ligne.
/* Celui-ci peut en occuper plusieurs. */
let million = 1_000_000;            // les « _ » ne servent qu'à lire
let rouge = 0xFF0000;               // en base 16 ; 0b1010 est en base 2
let masse = 1.5e-3;                 // un double : 0.0015
let lettre = 'é';                   // un char
let texte = "à la ligne\n${million} \u{1F40E}";
let nombres = [
    1,
    2,                              // la dernière virgule est permise dans toute liste
];
```

- Un programme est un texte en UTF-8. Espaces et retours à la ligne n'y comptent pas, sauf à l'intérieur d'un texte. Une instruction finit par `;`, un bloc s'ouvre par `{` et se
  ferme par `}`.
- Un nom est fait de lettres, accents compris, de chiffres et de `_`, sans commencer par un chiffre. Les majuscules comptent : `age` et `Age` sont deux noms.
- L'ordre des déclarations ne compte pas : une méthode peut en appeler une autre, écrite plus bas. Une méthode ne se déclare pas dans une autre ; pour cela, il y a les
  [fonctions](#fonctions).
- Un nombre à virgule a un chiffre de chaque côté du point : `0.5`, et non `.5` ni `5.`. Un 0 devant un entier ne change rien : `010` vaut 10.
- Dans un texte ou un `char`, `\n` va à la ligne, `\t` est une tabulation, `\r` un retour au début de la ligne, `\0` le caractère numéro 0, et `\u{1F40E}` celui qui a ce numéro
  Unicode. `\\`, `\"`, `\'` et `\$` donnent le signe lui-même. Tout autre `\` est refusé.
- `${...}` contient n'importe quel calcul, même un autre texte entre guillemets. Un long texte s'écrit [entre `"""`](#texte-sur-plusieurs-lignes).
- Un commentaire `/* ... */` n'en contient pas un autre : le premier `*/` le termine.

### Les mots réservés

Ces mots ne peuvent pas servir de nom :

`abstract` `bool` `break` `catch` `char` `class` `constructor` `continue` `destructor` `double` `else` `enum` `exception` `extends` `false` `finally` `float` `for` `if` `implements`
`import` `in` `int` `interface` `let` `match` `method` `null` `override` `private` `protected` `public` `return` `static` `string` `struct` `super` `this` `throw` `true` `try` `var`
`void` `weak` `while`

D'autres n'ont un sens qu'à une place précise, et restent des noms ordinaires partout ailleurs : `as`, `by`, `check`, `extern`, `give`, `is`, `link`, `or`, `test` et `with`.

### Les noms déjà pris

Les méthodes et les types que Gallop fournit ont des noms ordinaires. Trois règles disent quand un programme peut les donner à autre chose :

- **`println`, `printf`, `eprintln`, `eprintf`, `readLine` et `random`** ne se redéfinissent pas, même dans un type.
- **Ceux des fichiers, du système et du temps** ne vont ni à une méthode écrite en dehors d'un type, ni à une constante. Dans un type, ils conviennent : `porte.open()`, `chat.sleep()`. Ce
  sont `readFile`, `readLines`, `readBytes`, `readInput`, `writeFile`, `writeBytes`, `appendFile`, `appendBytes`, `fileExists`, `fileSize`, `deleteFile`, `moveFile`, `copyFile`, `replaceFile`,
  `makeExecutable`, `fullPath`, `inside`, `listFolder`, `listAllFiles`, `folderExists`, `createFolder`, `createTempFolder`, `deleteFolder`, `deleteWholeFolder`, `copyFolder`, `moveFolder`,
  `moveToTrash`, `getEnv`, `runProgram`, `open`, `exit`, `sleep`, `clock`, `now` et `seedRandom`.
- **Tous les autres sont libres** : les [fonctions de calcul](#calcul), `PI`, `date`, `fileDate`, `setFileDate`, `isTerminal`, `isExecutable`, `isLink`, `sha256`, `randomKey`, et les méthodes et les types du réseau,
  du JSON, des fenêtres, des sons et des tâches. Un programme qui donne l'un de ces noms à une méthode, une constante ou un type se sert alors du sien.

Une variable, un paramètre ou un champ peut porter tous ces noms, même `println`.

### L'ordre des calculs

Du premier calculé au dernier. Les parenthèses passent avant tout, et à égalité on va de gauche à droite.

| Écriture | Ce que c'est |
|---|---|
| `a.b` `a?.b` `a[i]` `f(x)` `a!` `a with { ... }` | ce qui suit une valeur |
| `!a` `-a` `~a` | ce qui la précède |
| `*` `/` `%` | multiplier, diviser, reste |
| `+` `-` | ajouter, retirer |
| `<<` `>>` `>>>` | [décaler des bits](#calcul-sur-les-bits) |
| `&`, puis `^`, puis `\|` | combiner des bits |
| `a..b` `a..<b` | une [suite](#garder-une-suite) |
| `??` | [remplacer un `null`](#se-passer-du-test) |
| `<` `<=` `>` `>=` | comparer |
| `==` `!=` `is` | être égal, [reconnaître un cas](#un-seul-cas) |
| `&&` | et |
| `\|\|` | ou |
| `if (c) a else b` `x => ...` | prennent tout ce qui les suit |

- Après `is` vient un motif, et non un calcul : `n is 1..MAX` convient, mais pas `n is 1..MAX + 1`.
- `a ?? b..c` est refusé, car on pourrait s'y tromper : on écrit `(a ?? b)..c`.
- `=`, `+=`, `++` et les autres ne sont pas des calculs, mais des instructions : ils ne donnent pas de valeur.

## Créer un objet

Sans constructeur, une classe se crée comme une struct :

```gallop
class Item {
    let name: string;
    var price: int = 10;
}

method(Item) makeItem() {
    return Item { name: "Selle" };
}
```

Avec un constructeur, elle se crée par un appel. Les accolades sont alors refusées, car elles
contourneraient les vérifications du constructeur :

```gallop
class Player {
    let name: string;
    var health: int;

    constructor(name: string, level: int) {
        this.name = name;
        health = 100 + level * 10;
    }
}

method(Player) makePlayer() {
    return Player("Épona", 5);
}
```

- Une classe peut avoir plusieurs constructeurs, choisis comme des surcharges.
- Ordre : les arguments, les valeurs par défaut des champs, puis le corps du constructeur.
- Tout champ sans valeur par défaut doit en recevoir une sur tous les chemins. Seul un
  `var` de type `T?` peut être omis : il vaut `null`.
- Avant cela, lire le champ est refusé, tout comme utiliser `this` ou appeler une méthode de
  l'objet : aucun code ne peut voir un objet incomplet.
- Un champ `let` est affecté une seule fois, jamais dans une boucle.
- Une struct n'a pas de constructeur.

### Copier en changeant quelques champs

```gallop
struct Depense { jour: DateTime; quoi: string; centimes: int; }

method(Depense) leMoisSuivant(d: Depense) {
    return d with { jour: d.jour.addMonths(1) };    // tout le reste est le même
}
```

- `valeur with { champ: ... }` fait une copie, puis y range les nouvelles valeurs. L'original ne change pas : on peut donc changer un champ `let`, et
  copier une valeur `let`. `o with { }` est une simple copie.
- Pour un objet, c'est un nouvel objet, de la même classe que l'original : un `Chien` rangé dans une variable `Animal` donne un `Chien`. Ce que ses champs
  désignent (tableaux, autres objets) reste partagé, comme avec `copy()`.
- `with` porte sur ce qui le précède, comme un point : `-p.a with { x: 1 }` se lit `-((p.a) with { x: 1 })`. C'est un nom ordinaire partout ailleurs.
- Les valeurs sont calculées de gauche à droite, après l'original.
- Un champ que l'on ne pourrait pas écrire d'ici est refusé : `private`, `protected`, ou `let` dans une classe qui a un constructeur, seul à décider de sa
  valeur.
- Un objet dont la classe, ou une classe qui en hérite, a un destructeur ne se copie pas : ce destructeur servirait deux fois. Un canal, une fenêtre ou une
  tâche non plus.
- Pour une interface, il faut d'abord [retrouver la classe](#retrouver-la-classe) : ses champs ne sont pas connus.

## Membres `private`

```gallop
class Compte {
    let nom: string;
    private var solde: int = 0;

    method depose(n: int) { if (accepte(n)) { solde += n; } }
    method vers(autre: Compte, n: int) {
        solde -= n;
        autre.solde += n;       // permis : un autre Compte, mais dans une méthode de Compte
    }
    private method(bool) accepte(n: int) { return n > 0; }
}

let c = Compte { nom: "Zoé" };
c.depose(50);
c.solde = 1000;                 // erreur : « solde » est « private »
```

- `private` se place en premier, devant un champ, une méthode ou un constructeur, dans une classe, une struct ou un enum. Un cas
  d'enum ne peut pas l'être : `match` doit pouvoir les traiter tous.
- Un tel membre s'utilise dans les méthodes, les constructeurs et les valeurs de départ de son type, fonctions `x => ...`
  comprises. Partout ailleurs il est refusé, en lecture comme en écriture. Pour laisser lire un champ, il faut une
  méthode qui le renvoie.
- Entre accolades, un champ `private` ne se donne que depuis son type. Il lui faut donc une valeur de départ, un type
  `T?` (il vaut alors `null`) ou, dans une classe, un constructeur. Sinon la déclaration est refusée.
- Quand une méthode a des surcharges, celles qui sont cachées ne comptent pas : hors du type, `c.f(1)` choisit parmi les autres.
- Un constructeur `private` sert à une méthode du type, par exemple pour faire une copie modifiée.
- Devant une déclaration entière, `private` la cache aux [autres fichiers](#plusieurs-fichiers), pas au reste du sien.
- `private` ne change rien au programme produit. `gallop tree` l'affiche.
- `public` s'écrit aux mêmes endroits, y compris devant une déclaration entière, et dit seulement ce qui vaut déjà sans lui. Un seul de ces mots suffit :
  `public private` est refusé, de même que `public` devant un cas d'enum, un test ou un `import`.

## Membres `static`

```gallop
class Joueur {
    static let MAX = 4;                         // une constante du type
    private static var total: int = 0;          // un seul compteur, commun à tous les joueurs
    static var dernier: Joueur? = null;
    let nom: string;

    constructor(nom: string) { this.nom = nom; total++; dernier = this; }
    static method(bool) complet() { return total == MAX; }
}

method inscrit(nom: string) {
    if (!Joueur.complet()) { Joueur(nom); }     // sans objet : le nom du type suffit
}
```

- `static` se place après `private`, devant un champ ou une méthode, dans une classe, une struct ou un enum (après les cas).
  Une interface n'en a pas. C'est un mot-clé, qui ne peut plus servir de nom.
- Ailleurs que dans le type, on écrit `Joueur.total`. Dans le type, `total` et `Joueur.total` conviennent ; une variable
  ou un paramètre du même nom passe avant. `objet.total` est refusé : le membre n'appartient pas à cet objet.
- Une méthode `static` n'a pas de `this`, ni les champs d'un objet. Elle a des surcharges comme les autres, et son nom sert de
  valeur : `noms.map(Joueur.cree)`. Elle ne répond pas à une demande d'interface.
- Un même nom ne peut pas être `static` et ne pas l'être dans le même type, ni désigner à la fois un cas d'enum et un membre
  `static`.
- `static let` suit les règles des [constantes](#constantes) : type facultatif, utilisable comme taille
  (`int[Joueur.MAX]`) et comme motif.
- `static var` écrit toujours son type. Sa valeur de départ suit les mêmes règles, mais peut aussi être `null`, un tableau
  `int[]` ou un dictionnaire, vides ou non. Elle ne contient ni objet ni struct : on part de `null`, avec un type `T?`, qui
  peut se passer de valeur. Rien ne s'exécute donc avant `main`, et l'ordre des fichiers ne compte pas.
- `static weak var suivi: Joueur?;` ne garde pas l'objet en vie.
- Comme pour un champ, tester un `static var` ne suffit pas à savoir qu'il n'est pas `null` : une méthode peut le changer
  entre-temps. Il faut le copier : `let j = Joueur.dernier; if (j != null) { ... }`.
- Après `main`, les champs qui peuvent garder des objets se vident un par un, le dernier déclaré d'abord : ceux du fichier
  principal, puis ceux des fichiers qu'il importe. Les [destructeurs](#destructeurs) peuvent encore s'en servir : un champ vidé
  a repris sa valeur de départ, et les nombres et les textes sont restés tels quels.
- Un destructeur peut ranger un nouvel objet dans un champ déjà vidé. On recommence alors, 1 000 fois au plus ; ensuite le
  programme s'arrête avec un message.

## Interfaces

```gallop
interface Animal {
    method(string) cri();
    method avance(pas: int);
}

class Chien implements Animal {             // plusieurs : implements Animal, Nageur
    var place: int = 0;
    method(string) cri() { return "Ouaf"; }
    method avance(pas: int) { place += pas; }
    method(string) rapporte() { return "la balle"; }
}

class Chat implements Animal {
    method(string) cri() { return "Miaou"; }
    method avance(pas: int) {}
}

method(string) joue(a: Animal) {            // accepte un Chien, un Chat, et les classes à venir
    a.avance(2);
    return match (a) {
        Chien(c) => c.rapporte();           // c est un Chien, le même objet
        Chat => "rien";
        else => a.cri();
    };
}

let animaux: Animal[] = [Chien { }, Chat { }];
```

- Une interface ne contient que des méthodes : ni champ, ni constructeur, ni destructeur. Elle ne peut pas en prolonger une autre.
- Une méthode sans corps se termine par `;`, et la classe doit l'écrire. [Avec un corps](#corps-dans-une-interface), la classe la
  reçoit.
- La classe doit avoir chacune des méthodes demandées, avec exactement les mêmes types de paramètres et de résultat. L'ordre et les noms des
  paramètres sont libres. Celles qui manquent sont toutes citées dans un seul message.
- Un `Chien` s'utilise là où un `Animal` est attendu, et un `Chien?` là où un `Animal?` l'est. Rien n'est copié. Entre deux
  surcharges, celle qui demande un `Chien` l'emporte.
- Un `Chien[]` ne devient pas un `Animal[]` : on pourrait y ranger un `Chat`. Il faut créer la liste avec le bon type.
- `[Chien { }, Chat { }]` seul est refusé : le compilateur ne devine pas l'interface voulue, mais propose le type à écrire.
- Sur un `Animal`, seules les méthodes de l'interface sont utilisables. `match` retrouve la classe de l'objet, ou une autre
  interface qu'il implémente : `Nageur(n) => n.nage();`. `else` est obligatoire, car une autre classe peut toujours s'ajouter.
  Une classe qui n'implémente pas l'interface examinée est refusée comme motif.
- `==` dit s'il s'agit du même objet, y compris entre un `Animal` et un `Chien`.
- `weak var maître: Animal?;` est permis.
- Appeler une méthode à travers une interface passe par une petite fonction qui choisit selon la classe de l'objet. Appelée sur
  un `Chien`, la même méthode l'est directement.

### Corps dans une interface

```gallop
interface Personne {
    method(string) nom();                   // à écrire dans chaque classe
    method(string) salut() {                // reçue par chaque classe
        return cadre("Je suis ${nom()}");
    }
    private method(string) cadre(texte: string) { return "* ${texte} *"; }
}

class Zoé implements Personne {
    method(string) nom() { return "Zoé"; }
}

class Robot implements Personne {
    method(string) nom() { return "R2"; }
    override method(string) salut() { return "Bip"; }
}

println(Zoé { }.salut());       // * Je suis Zoé *
println(Robot { }.salut());     // Bip
```

- Dans ce corps, `this` est du type de l'interface. Il n'a donc pas de champs, et ses méthodes sont celles de la classe de
  l'objet : si `Robot` remplace `salut`, tout corps qui appelle `salut()` obtient la version de `Robot`. `match (this)` retrouve la classe.
- `override` se place devant `method`. L'oublier est une erreur, et l'écrire pour rien aussi : sur une méthode que l'interface
  demande sans la donner, ou dont le nom ou les paramètres ne correspondent à rien. Une faute de frappe se voit donc toujours.
- Une surcharge, avec d'autres paramètres, ne remplace rien : elle s'ajoute, sans `override`.
- Si une interface demande une méthode et qu'une autre en donne le corps, ce corps convient aux deux. Si toutes deux en
  donnent un, la classe doit écrire le sien.
- Une méthode `private` a toujours un corps. Seule l'interface peut l'appeler ; les classes ne la reçoivent pas, et
  peuvent avoir une méthode du même nom sans rapport avec elle.
- Une classe ne peut pas avoir un champ du même nom qu'une méthode reçue.

## Héritage

```gallop
abstract class Animal {                     // abstract : Animal("Rex") serait refusé
    let nom: string;
    protected var faim: int = 5;            // pour Animal et les classes qui en héritent

    constructor(nom: string) { this.nom = nom; }

    abstract method(string) cri();          // chaque animal doit écrire le sien
    method mange() { faim = 0; }
    method(string) salut() { return "${nom} : ${cri()}"; }
}

class Chien extends Animal {
    var balles: int;

    constructor(nom: string, balles: int) {
        super(nom);                         // le constructeur d'Animal
        this.balles = balles;
    }

    override method(string) cri() { return "Ouaf"; }
    override method mange() {
        super.mange();                      // ce que fait Animal, puis le reste
        println("${nom} dort");
    }
}

class Chiot extends Chien {                 // reçoit le constructeur de Chien : Chiot("Pixel", 1)
    override method(string) cri() { return "Wif"; }
}

let animaux: Animal[] = [Chien("Rex", 2), Chiot("Pixel", 1)];
for (let a in animaux) { println(a.salut()); }      // Rex : Ouaf, puis Pixel : Wif
```

- Une classe hérite d'une seule autre, et peut aussi implémenter des interfaces : `class Chien extends Animal implements Nageur`. Elle
  a les champs et les méthodes de sa classe parente, et répond à ses interfaces. Une struct, un enum et une exception n'héritent pas.
- `extends`, `super`, `abstract` et `protected` sont des mots-clés, qui ne peuvent pas servir de nom.
- Un `Chiot` s'utilise là où un `Chien` ou un `Animal` est attendu ; les règles des [interfaces](#interfaces) valent ici aussi : même
  objet, `==` entre les deux, `Chien[]` qui ne devient pas un `Animal[]`. Entre deux surcharges, la classe la plus proche l'emporte,
  et une classe passe devant l'interface qu'elle annonce.
- La classe peut être générique, comme sa parente : `class Coffre extends Pile<string>`, `class File<T> extends Pile<T>`.

### Remplacer une méthode

- `override` est obligatoire, et refusé s'il ne remplace rien. La méthode garde les mêmes paramètres, exactement le même résultat, et
  la même visibilité. Avec d'autres paramètres, c'est une surcharge, qui s'ajoute.
- La version choisie est toujours celle de la classe de l'objet, même depuis une méthode de la classe parente : `salut` ci-dessus.
  Seul `super.cri()` choisit celle de la classe parente ; il s'écrit dans une classe, et ne se garde pas dans une variable.
- Une méthode générique, `static` ou `private` ne se remplace pas. Une classe peut donner à une méthode le nom d'une méthode
  `private` de sa parente : les deux sont sans rapport, et chaque classe appelle la sienne.
- Un champ ne se remplace pas : son nom est pris dans toutes les classes qui héritent, même s'il est `private`.

### Constructeurs

- Si la classe parente a des constructeurs, celui de la classe appelle l'un d'eux par `super(...)`, une fois, directement dans
  son corps et pas dans un `if`. Ses propres champs peuvent recevoir leur valeur avant ou après. Ceux de la parente et `this`
  entier ne s'utilisent qu'après.
- Si la classe parente n'en a pas, il n'y a pas de `super(...)` : le constructeur, ou les accolades, donnent aussi leur valeur aux
  champs de la parente.
- Une classe qui n'écrit pas de constructeur reçoit ceux de sa parente, comme `Chiot`. Ses propres champs doivent alors avoir une
  valeur par défaut. Un constructeur `private` ne se reçoit pas ; un constructeur
  `protected` ne sert que dans la classe et dans celles qui en héritent.
- Pendant le constructeur d'`Animal`, un `Chiot` n'est encore qu'un `Animal` : une méthode que `Chiot` remplace s'exécute dans la
  version d'`Animal`, car les champs de `Chiot` n'ont pas encore de valeur. L'objet devient un `Chien`, puis un `Chiot`, à mesure que les
  constructeurs avancent.
- Le constructeur d'une classe `abstract` ne peut donc pas se servir de `this` entier, ni appeler ses méthodes, tant qu'une méthode n'a pas de corps.
- Si un constructeur lance une erreur, les parts déjà terminées sont défaites : le destructeur d'`Animal` se lance, pas celui de `Chien`.

### Classes abstract

- `abstract method` n'a pas de corps et ne s'écrit que dans une classe `abstract`. Une classe ordinaire qui en hérite doit écrire toutes celles qui
  manquent ; l'erreur les cite ensemble. Une classe `abstract` peut en laisser.
- Une classe `abstract` qui implémente une interface sans en écrire toutes les méthodes les annonce : `abstract method(string) cri();`.
- Elle peut avoir des champs, des constructeurs et des méthodes ordinaires. `super.cri()` est refusé si `cri` n'a pas de corps.

### Ce que voient les classes

| | dans la classe | dans celles qui en héritent | ailleurs |
|---|---|---|---|
| rien | oui | oui | oui |
| `protected` | oui | oui | non |
| `private` | oui | non | non |

- `protected` se place devant un champ, une méthode, un constructeur ou un membre `static` d'une classe. Il ouvre aussi le membre
  d'un autre objet : `autre.faim`.
- Un membre `static` appartient à la classe qui l'écrit. Dans les classes qui en héritent, `total` suffit ; ailleurs, c'est
  `Animal.total`, et `Chien.total` est refusé.

### Retrouver la classe

- `if (a is Chien(c)) { ... }` retrouve la classe d'un objet, comme pour une interface, et l'appelle `c` : voir [Un seul cas](#un-seul-cas). `match` en
  essaie plusieurs : `Chien(c) => c.balles;`. Un `Chiot` est aussi un `Chien` : l'ordre
  des cas compte, et `Chiot` après `Chien` est refusé, car il ne servirait jamais.
- Dans un `match`, `else` est obligatoire, même si toutes les classes sont citées : une autre peut toujours s'ajouter.
- Un cas qui ne peut pas arriver est refusé, comme `Chien` pour une valeur `Chat`.

### Destructeurs et classe parente

- Le destructeur de `Chien` se lance d'abord, puis celui d'`Animal`, puis les champs disparaissent, le dernier d'abord. Rien ne s'écrit pour cela.

### Coût

- Une méthode que personne ne remplace s'appelle directement, comme avant. Une méthode remplacée passe par une petite fonction qui
  choisit selon la classe de l'objet, comme pour une interface. Par `super`, l'appel est toujours direct.
- Un programme sans `extends` ne paie rien : il n'a rien de plus à choisir ni à vérifier.

## Types génériques

```gallop
class Pile<T> {                             // T : un type choisi plus tard
    private var elements: T[] = [];
    method empile(x: T) { elements.push(x); }
    method(T?) depile() { return if (elements.length > 0) elements.pop() else null; }
}

struct Paire<A, B> { a: A; b: B; }

enum Resultat<T> { Ok(valeur: T), Erreur(raison: string) }

method(T?) premier<T>(t: T[]) { return if (t.length > 0) t[0] else null; }

let p = Pile<int> { };                      // rien ne permet de deviner T
let q: Pile<string> = Pile { };             // ici, si
let r = Paire { a: 1, b: "x" };             // une Paire<int, string>
println(premier([4, 5])!);                  // 4

method(Resultat<int>) lis(s: string) {
    let n = s.toInt();
    return if (n != null) Resultat.Ok(n) else Resultat.Erreur("pas un nombre");
}
```

- Une classe, une struct, un enum, une interface et une méthode peuvent être génériques. Une méthode de classe générique peut
  ajouter ses propres types : `method(Pile<U>) change<U>(f: (T) => U)`. Pas une méthode d'interface, ni `main`, ni `toString`.
- Les types se devinent d'après les données, puis d'après le type attendu. Celui-ci l'emporte : `let p: Paire<double, string> =
  Paire { a: 1, b: "x" };` convient, de même que `let j: Joueur? = cherche("Zoé");` avec `method(T?) cherche<T>(nom: string)`. Si cela ne suffit pas, l'erreur montre
  ce qu'il faut écrire.
- Une méthode peut recevoir ses premiers types seulement ; les autres se devinent. Avec `method(R[]) lis<R, V>(sql: string, valeur: V)`, `lis<Score>(sql, 10)` suffit : rien
  dans `(sql, 10)` ne dit ce qu'est `R`, mais `V` se voit. `lis<Score, int>(sql, 10)` reste permis. Ceux d'un type s'écrivent tous : `Paire<int, string> { }`.
- `Pile<int>` et `Pile<string>` sont deux types sans rapport. Dans la classe, `Pile { }` et `Pile<T> { }` ne se valent pas : le premier
  se devine, comme ailleurs.
- `T` peut être tout type : `Pile<int?>`, `Pile<Pile<int>>`, `Pile<(int) => bool>`. Une clé `V[K]` ou un `weak var x: T?` demandent un
  type qui convient, et l'erreur dit où il a été choisi.
- Le corps est vérifié une première fois sans connaître `T`, ce qui trouve déjà un nom inconnu ; puis pour chaque type dont le
  programme se sert. `a > b` est donc permis dans `method(T) max2<T>(a: T, b: T)`, et refusé si on l'appelle avec deux textes :

```text
╭─ Erreur ── g.gp:3:44
│
│  method(T) max2<T>(a: T, b: T) { return if (a > b) a else b; }
│                                             ^^^^^
│  « > » ne s'applique pas à un « string » et un « string ».
│
├─ g.gp:7:13 ── Avec T = string, demandé ici
│  println(max2("a", "b"));
│          ^^^^^^^^^^^^^^
╰─
```

- Une méthode n'est vérifiée et traduite que pour les types avec lesquels on l'appelle. Une `Pile<Joueur>` peut donc exister même si
  la méthode `total()` additionne des nombres.
- Si une méthode ordinaire et une méthode générique conviennent toutes deux, l'ordinaire l'emporte : `affiche(x: int)` passe
  devant `affiche<T>(x: T)`.
- Dans un `match`, `Fixe<int>(f) => ...;` reconnaît cette seule version. Un cas inutile pour un `T` mais utile pour un autre est
  permis.
- `static let` est permis, et partagé par toutes les versions : `Pile<int>.MAX` et `Pile.MAX` désignent la même constante. `static var`
  est refusé, car on ne saurait pas s'il change pour toutes.
- Un type qui en demande toujours un plus grand, comme `class G<T> { var suivant: G<T[]>?; }`, est refusé.
- `f(a < b, c > (d))` se lit comme l'appel de `a<b, c>(d)`. Pour comparer, il faut des parenthèses : `f((a < b), c > (d))`. L'erreur le dit.
- Le compilateur produit une version de chaque type et de chaque méthode par choix de types. Rien n'est emballé ni testé à
  l'exécution : une `Pile<int>` va aussi vite qu'une classe écrite pour des `int`.

## Méthodes de struct

```gallop
struct Position {
    x: int;
    y: int;

    method(string) texte() { return "${x}, ${y}"; }
    method avance(dx: int) { x += dx; }
}

var p = Position { x: 1, y: 2 };
p.avance(3);
println(p.texte());     // 4, 2

let fixe = p;           // une copie
println(fixe.texte());
fixe.avance(1);         // erreur : « avance » modifie la struct, mais « fixe » est déclaré avec « let »
```

- Le compilateur trouve lui-même les méthodes qui modifient la struct : celles qui affectent un de ses champs, ou
  qui appellent sur elle une méthode qui le fait. `gallop types` les signale (« modifie la struct »).
- Une telle méthode s'appelle là où l'on pourrait écrire `p.x = 1;` : sur une `var`, un champ `var` d'un objet ou un
  élément de tableau. Une valeur `let`, un paramètre, une copie (`d["a"]!`) ou le résultat d'un appel sont refusés :
  la modification serait interdite ou perdue.
- Une méthode qui ne fait que lire s'appelle sur n'importe quelle struct. Elle travaille sur une copie, faite au moment
  de l'appel.
- Ajouter un élément à un champ tableau, ou une clé à un champ dictionnaire, ne modifie pas la struct : ils sont
  partagés.
- `let f = p.texte;` garde une copie de `p`. Une méthode qui modifie la struct ne se désigne pas ainsi ; il faut
  écrire `x => p.avance(x)`.
- De même, dans une méthode qui modifie la struct, une fonction `x => ...` ne peut pas garder `this` : elle n'en aurait
  qu'une copie. `noms.filter(n => n == this.nom)` reste permis, car la condition est évaluée sur place.
- Pendant `t[i].avance(1)`, la méthode modifie une copie de l'élément, rangée à la position `i` quand elle se termine :
  elle peut ainsi agrandir le tableau sans risque.
- `this = ...;` est refusé : une méthode change les champs un par un.

## Méthodes ajoutées à un type

Un type qui existe déjà peut recevoir de nouvelles méthodes, même s'il vient du langage ou d'un paquet. Son nom s'écrit devant celui de la méthode :

```gallop
let MOIS = ["janvier", "février", "mars", "avril", "mai", "juin", "juillet", "août", "septembre", "octobre", "novembre", "décembre"];

method(string) DateTime.nomDuMois() { return MOIS[month - 1]; }
method(bool) string.estNombre() { return length > 0 && all(c => c >= '0' && c <= '9'); }
method(T?) T[].dernier<T>() { return if (length > 0) this[length - 1] else null; }

method exemple() {
    println("${now().nomDuMois()} ${now().year}");
    println("2026".estNombre());
    println([3, 5, 8].dernier() ?? 0);
}
```

- Dans son corps, on écrit comme dans le type : `month`, `addDays(1)`, `this`. Mais elle n'en fait pas partie, et ne voit donc pas ce qu'il a de `private`
  ou de `protected`.
- Elle s'ajoute à n'importe quel type : `int`, `string`, `int[]`, `int[string]`, une struct, une classe, une interface, un enum, une exception, un type
  générique (`Pile<T>.haut<T>()`) ou un seul de ses usages (`Pile<int>.total()`). Pas à une fonction, ni à `T?` : sur une valeur qui peut être `null`, c'est
  l'appel qui s'écrit `d?.nomDuMois()`.
- Seuls le fichier qui la déclare et ceux qui l'importent directement la connaissent. `private` la garde pour son fichier.
- Un membre du type passe toujours devant. Ajouter une méthode qui porte le nom d'un membre que l'on voit est donc refusé. Si deux fichiers importés
  ajoutent la même, l'appel est refusé, et l'erreur les nomme.
- Ajoutée à `Animal`, elle s'appelle aussi sur un `Chien`. Si les deux en ont une, le type **écrit** dans le programme décide, et non l'objet : ce n'est pas un
  [remplacement](#remplacer-une-méthode). De même, elle ne remplit pas ce que demande une interface.
- Sur une struct, elle peut modifier les champs, avec [les mêmes règles](#méthodes-de-struct) que les autres.
- `toString` ne s'ajoute pas : `println` ne la trouverait pas.
- Une méthode d'un type, ajoutée ou non, peut porter le nom d'une méthode du langage : `porte.open()`, `chat.sleep()`. Dans ce type, `open(chemin)` reste celle du langage si la
  sienne n'attend pas le même nombre de valeurs. Les autres [noms déjà pris](#les-noms-déjà-pris) sont dans la même liste.

Exemples : [agenda.gp](../examples/agenda.gp) et [mots.gp](../examples/mots.gp).

## Tableaux

```gallop
method(int) total(values: int[]) {
    var sum = 0;
    for (let value in values) {
        sum += value;
    }
    return sum;
}

method(int) arrayDemo() {
    let scores = [10, 20];      // int[]
    let empty: string[] = [];   // un tableau vide a besoin d'un type
    empty.push("a");
    scores.push(30);
    scores[0] = 15;
    let last = scores.pop();    // 30
    return total(scores) + last + empty.length;
}
```

- `let` fixe la variable, pas le contenu : `scores.push(30)` reste permis, comme pour un objet.
- `copy`, `slice` et `filter` font une copie superficielle : les objets contenus restent partagés.
- Un indice hors limites ou un `pop()` sur un tableau vide arrête le programme avec sa position.
- Dans `t[i] = f()`, l'indice est vérifié après l'appel de `f`, qui a pu modifier le tableau.
- Un littéral prend le type commun de ses éléments : `[1, 2.5]` est un `double[]`. Il s'adapte au
  type attendu : `let v: float[] = [1, 2.5];`.
- Ce type se cherche dans tout le contenu des tableaux et des dictionnaires écrits sur place, quel que soit l'ordre :
  `[[null], [1]]` est un `int?[][]`, `[[1, null], [2.5]]` un `double?[][]`. Un tableau déjà rangé dans une variable garde son
  type : si `v` est un `int[]`, `[v, [null]]` est refusé.
- `[null]` et `[[null], []]` ne disent pas ce qu'ils contiennent : il faut écrire le type, `let t: int?[] = [null];`.
- À côté d'une valeur `float`, les décimaux écrits en toutes lettres sont des `float` : si `x` en est un,
  `[1.5, x]` est un `float[]`, quels que soient le nombre et l'ordre des éléments.
- Une variable `Player[]` ne se convertit pas en `Player?[]` : le tableau est partagé, et on pourrait
  alors y ranger un `null` à l'insu de son propriétaire.
- `Player?[]` est un tableau dont les éléments peuvent être `null` ; `Player[]?` est un tableau qui
  peut lui-même être `null`.
- `for (let x in t)` relit la longueur à chaque tour : le corps peut modifier le tableau. `for (let i, x in t)` donne
  aussi l'indice, qui commence à 0.
- La variable d'un parcours ne se change pas : `x` est une copie de l'élément, et la changer ne changerait pas le tableau. Pour modifier les struct d'un tableau, on passe par leur place :
  `for (let i, p in points) { points[i].x += 1; }`. Un objet, lui, est partagé : `for (let j in joueurs) { j.score += 1; }` convient.
- `a == b` [compare le contenu](#comparer) des deux tableaux, même si `a` et `b` désignent deux tableaux différents.
- Un élément struct se modifie sur place : `points[0].x = 1.0;`.

### Opérations

```gallop
class Runner {
    let name: string;
    var score: int;
}

method(string) podium(runners: Runner[]) {
    let ranked = runners.filter(r => r.score > 0);  // un nouveau tableau
    ranked.sortDownBy(r => r.score);                // du plus grand au plus petit
    return ranked.map(r => r.name).join(", ");
}
```

| Opération | Résultat |
|---|---|
| `t[i]`, `t.length` | élément à la position `i`, nombre d'éléments |
| `t.push(x)`, `t.pop()` | ajoute à la fin, retire et renvoie le dernier |
| `t.last()` | le dernier, sans le retirer ; arrête le programme si le tableau est vide |
| `t.insert(i, x)`, `t.removeAt(i)` | ajoute à la position `i`, retire et renvoie l'élément `i` |
| `t.pushAll(autre)`, `t.insertAll(i, autre)` | ajoute tout un tableau, à la fin ou à la position `i` : voir [Réunir des tableaux](#réunir-des-tableaux) |
| `a + b`, `t.flatten()` | un nouveau tableau, où se suivent les éléments de plusieurs |
| `t.clear()` | retire tout |
| `t.sort()`, `t.sortBy(x => critère)`, `t.reverse()` | modifient `t`, ne renvoient rien |
| `t.sortDown()`, `t.sortDownBy(x => critère)` | de même, du plus grand au plus petit |
| `t.shuffle()`, `t.pick()` | mélange `t`, donne un élément [au hasard](#hasard) sans le retirer |
| `t.sum()`, `t.min()`, `t.max()` | total, plus petit et plus grand d'un tableau de [nombres](#calcul) ; `null` pour `min` et `max` si `t` est vide |
| `t.indexOf(x)`, `t.lastIndexOf(x)`, `t.contains(x)` | `int?`, la première et la dernière position, `null` si `x` est absent ; `bool` |
| `t.find(x => condition)` | le premier qui convient, ou `null` |
| `t.filter(x => condition)` | un nouveau tableau de ceux qui conviennent |
| `t.map(x => valeur)` | un nouveau tableau des valeurs calculées |
| `t.any(x => condition)`, `t.all(x => condition)` | `bool` ; sur un tableau vide, `false` et `true` |
| `t.slice(debut, fin)` | une copie de `debut` inclus à `fin` exclu ; sans `fin`, jusqu'au bout |
| `t.join(separateur)` | un `string[]` assemblé en un texte |
| `t.parallelMap(x => valeur)` | comme `map`, [avec tous les processeurs](#tout-un-tableau-à-la-fois) |
| `t.copy()` | une copie |

- `x => ...` est une [fonction](#fonctions). Une fonction rangée dans une variable ou une méthode
  désignée par son nom conviennent aussi : `t.filter(isEven)`.
- `sort` classe les nombres, les `char`, les `string` et les [dates](#calculer-avec-des-dates) ; `sortBy` attend un critère de l'un de ces types.
- Le tri est stable : à critère égal, l'ordre de départ est conservé. Pour trier par nom puis par score,
  on trie donc d'abord par nom, puis par score.
- `sortDown` et `sortDownBy` trient à l'envers, en gardant eux aussi l'ordre de départ à critère égal : `t.sortBy(...)` puis `t.reverse()` le retournerait. Un critère peut
  alors être un texte ou une date, qu'un `-` devant ne sait pas inverser : `notes.sortDownBy(n => n.date)`. Un réel qui n'est pas un nombre (`nan`) va toujours à la fin.
- Le critère est calculé une seule fois par élément.
- Les `string` se classent par code Unicode : les majuscules avant les minuscules, et les lettres
  accentuées après `z`. Le classement d'un dictionnaire français reste à faire. `<` et `>` ne comparent pas deux textes.
- `nan` est classé en dernier.
- `indexOf`, `lastIndexOf` et `contains` [comparent comme `==`](#comparer) : le contenu des `string`, des struct et des tableaux, l'identité
  des objets. Pour des valeurs facultatives (`int?[]`), il faut `find` ou `any`.
- `any`, `all` et `find` s'arrêtent dès que la réponse est connue.
- Un critère de tri qui ajoute ou retire des éléments arrête le programme.
- `slice` hors du tableau arrête le programme, comme un indice : il ne raccourcit pas la demande en silence. `substring` fait de même pour un texte.

### Réunir des tableaux

```gallop
let courses = ["pain", "lait"];
let oublis = ["sel", "riz"];
courses.pushAll(oublis);            // courses change : pain, lait, sel, riz
courses.insertAll(1, ["œufs"]);     // glissé après le pain

let menu = ["eau"] + courses;       // un nouveau tableau ; courses ne change pas

let notes = [15];
notes.pushAll(1..5);                // une suite, comme dans un for
let toutes = [[12, 8], [17]].flatten();     // [12, 8, 17]
```

- `pushAll` change le tableau lui-même : tous ceux qui le partagent voient l'ajout. `a + b` ne touche à rien. C'est pourquoi `a += b` est refusé : rien ne
  dirait lequel des deux on veut.
- Dans une boucle, `pushAll` est le bon choix : `t = t + [x]` recopie tout le tableau à chaque tour.
- Un tableau s'ajoute à lui-même sans souci : `t.pushAll(t)` le double.
- Pour ajouter une seule valeur, c'est toujours `push`. `t + x` est refusé ; `t + [x]` convient.
- Les éléments s'adaptent au type voulu, un par un, puisqu'ils sont recopiés : un `Chien[]` s'ajoute à un `Animal[]`, et un `int[]` à un `double[]`. Un objet n'est pas
  copié pour autant : les deux tableaux le partagent.
- Un tableau de taille fixe s'ajoute aussi, mais ne grandit pas : `a + b` donne toujours un tableau extensible.
- `flatten` retire un seul niveau : un `int[][][]` donne un `int[][]`. Il va bien avec `map` : `classes.map(c => c.eleves).flatten()`.
- Un `char[]` accepte un texte : `lettres.pushAll("abc")` ajoute ses trois caractères.
- `a + b` n'accepte pas une suite : `t + (1..5)` est refusé, `t.pushAll(1..5)` convient.

### Remplir un tableau

<!-- avec: let noms = ["Zoé"]; -->
```gallop
let zeros = [0; 16];            // int[], extensible comme un autre
let vues = [false; noms.length];
let lignes = [[0; 3]; 5];       // 5 tableaux distincts
```

- La taille est calculée une fois, avant les valeurs. Négative, elle arrête le programme.
- La valeur est recalculée pour chaque case : `[Player { }; 4]` crée quatre objets.

## Tableaux de taille fixe

```gallop
struct Matrix {
    values: float[16] = [0; 16];
    method set(row: int, column: int, x: float) { values[row * 4 + column] = x; }
}

var a: int[3] = [3, 1, 2];
let b = a;              // une copie
a[0] = 9;
a.sort();
println(a[2] + b[0]);   // 9 + 3

var grid: int[3][4] = [[0; 4]; 3];
grid[2][3] = 7;         // dernière case ; grid.length vaut 3, grid[0].length vaut 4
```

- Les éléments sont rangés sur place, dans la variable, la struct ou l'objet, sans allocation. Un `int[3]` se copie donc
  comme une struct : à l'affectation, au passage en paramètre, au renvoi.
- `a[0] = 1;`, `a.sort()`, `a.sortDown()`, `a.sortBy(...)` et `a.reverse()` s'écrivent là où l'on pourrait changer un champ de
  struct : sur une `var`, un champ `var` ou un élément de tableau. Ils sont refusés sur une valeur `let`, un paramètre ou le
  résultat d'un appel. Dans une struct, ils font de la méthode une méthode qui modifie la struct.
- La taille est un nombre ou une [constante](#constantes), et vaut au moins 1. Un littéral doit donner exactement ce
  nombre de valeurs.
- Un indice connu d'avance, comme `a[2]` ou `a[TAILLE - 1]`, est vérifié à la compilation, les autres à l'exécution.
- `[1, 2, 3]` et `[0; 3]` restent des `int[]` quand rien n'attend un tableau fixe : `let t = [0; 3];` est extensible.
- Un `int[3]` ne se convertit pas en `int[]`, ni l'inverse ; `a.copy()` donne un `int[]`.
- `push`, `pop`, `insert`, `removeAt`, `clear`, `pushAll` et `insertAll` n'existent pas. `map` garde la taille (`int[3]` donne un `string[3]`) ;
  `filter`, `slice` et `copy` donnent un tableau extensible.
- `for (let x in a)` parcourt le tableau tel qu'il était au départ, même si le corps le modifie.
- `a == b` compare les éléments un à un, si [ce type se compare](#comparer). `a == [1, 2, 3]` convient aussi.
- Au plus 16 384 valeurs sur place (une grille de 128 × 128), dans un tableau ou dans une struct entière : les copies
  passent par la pile, dont la place est comptée. Au-delà, il faut un `int[]`.

## Constantes

```gallop
let ROWS = 6;
let COLUMNS = ROWS * 2;
let DAYS = ["lundi", "mardi", "mercredi"];      // un string[3]
let PRICES: double[2] = [1, 2.5];
private let QUIT = 'q';             // cachée aux autres fichiers

struct World {
    cells: bool[ROWS][COLUMNS] = [[false; COLUMNS]; ROWS];
}

method play(key: char) {
    match (key) {
        QUIT => println("Au revoir");
        else => println(DAYS[0]);
    }
}
```

- Un `let` écrit en dehors des méthodes, avec ou sans type. `var` y est refusé : ce qui change se range
  dans un type, avec [`static var`](#membres-static).
- Une constante contient un nombre, un texte, un `char`, un `bool`, un cas d'enum sans données, un tableau de taille
  fixe de ces valeurs, ou une [suite](#garder-une-suite). Ni objet, ni struct, ni date.
- Les valeurs d'un tableau constant sont comptées : `let MOIS = ["janvier", "février", "mars"];` est un `string[3]`, `[1.5, 2]` un `double[2]`,
  `[[1, 2], [3, 4]]` un `int[2][2]`. Partout ailleurs, `[1, 2]` reste un `int[]`, que l'on peut modifier ; `MOIS.copy()` en donne un. Écrire la taille,
  `let MOIS: string[12] = [...]`, reste possible, et la vérifie. Un tableau constant n'est jamais vide.
- Des lignes de longueurs différentes restent des tableaux ordinaires : `let ESCALIER = [[1], [2, 3], []];` est un `int[][3]`. La constante ne
  change quand même jamais : `ESCALIER[1].push(4)` est refusé, et `let ligne = ESCALIER[1];` en donne une copie, que l'on peut modifier. Si le programme ne
  fait que la lire, rien n'est copié : cela va aussi vite qu'avec une grille.
- Sa valeur est calculée par le compilateur, avec les mêmes résultats que pendant l'exécution. Elle peut utiliser les
  opérateurs, `if (c) a else b`, l'interpolation, les conversions, `.length`, `[indice]` et d'autres constantes ; pas de
  méthode, même intégrée, donc pas non plus le texte d'un cas d'enum qui écrit `toString`. Une division par zéro ou un
  indice incorrect est ainsi une erreur de compilation.
- L'ordre des déclarations ne compte pas, même entre fichiers. Une constante qui dépend d'elle-même est refusée.
- Un type a aussi les siennes : [`static let`](#membres-static).
- Entre crochets, dans un type, on écrit un nombre ou un nom de constante (`ROWS`, `World.ROWS`), pas un calcul :
  `let SIZE = ROWS * 2;` puis `int[SIZE]`. Dans `[0; ROWS * 2]`, un calcul convient.
- Comme motif, elle vaut sa valeur : si `QUIT` et `'q'` sont dans le même `match`, le second est refusé. Le nom d'un cas
  d'enum passe avant celui d'une constante. Une suite, elle, ne sert pas de motif : on écrit ses bornes, `MIN..MAX`, qui peuvent être des constantes.
- Une variable, un paramètre ou un champ du même nom passe avant elle. Un type ou une méthode du même fichier ne peut pas
  porter son nom ; entre deux fichiers, la règle est celle de [tous les noms](#plusieurs-fichiers).
- Rien n'oblige à l'écrire en majuscules.

## Dictionnaires

`int[string]` se lit « des `int`, rangés par `string` ».

```gallop
method(int[string]) countWords(text: string) {
    let counts: int[string] = [];       // vide : le type est nécessaire
    for (let word in text.split(' ')) {
        (counts[word] ?? 0) += 1;       // part de 0 la première fois
    }
    return counts;
}

method mapDemo() {
    let ages = ["Zoé": 12, "Luc": 9];   // int[string]
    ages["Max"] = 30;
    let age = ages["Max"];              // int?
    if (age != null) {
        println("Max a ${age} ans");
    }
    ages.remove("Luc");
    for (let name, value in ages) {
        println("${name} : ${value}");
    }
}
```

| Opération | Résultat |
|---|---|
| `d[k]` | la valeur, ou `null` si la clé est absente |
| `d[k] = v` | ajoute ou remplace |
| `d[k] ??= v` | ajoute la clé si elle est absente ; sinon, ne fait rien, sans même calculer `v` |
| `d.get(k, defaut)` | la valeur, ou `defaut` si la clé est absente |
| `d.contains(k)` | `bool` |
| `d.remove(k)` | `bool` : la clé était-elle présente ? |
| `d.setAll(autre)` | ajoute toutes les clés d'un autre dictionnaire ; une clé déjà là garde sa place et prend la nouvelle valeur |
| `d.length`, `d.copy()`, `d.clear()` | comme pour un tableau |
| `d.keys()`, `d.values()` | de nouveaux tableaux |

- Une clé est de type `string`, `int`, `char`, `bool` ou enum sans données. Une [suite](#garder-une-suite) convient aussi. Pas de décimaux : `0.1 + 0.2`
  ne retrouverait pas `0.3`.
- Une struct est aussi une clé si tous ses champs sont de ces types, ou d'autres struct qui conviennent : `int[Point]`.
  Pas de champ `T?`, enum avec données ou tableau de taille fixe. Deux clés égales au sens de `==` sont la même. Le
  dictionnaire garde une copie : modifier la struct ensuite ne change pas la clé.
- Un objet est une clé lui aussi, seul ou dans une struct : `int[Joueur]`, `int[Animal]` pour une interface. C'est l'objet lui-même qui compte, comme avec
  `==`, et non ce qu'il contient : changer le nom d'un joueur ne fait pas perdre ses points, et un autre joueur du même nom a les siens.
  - Le dictionnaire garde l'objet en vie. Si l'objet garde aussi le dictionnaire, c'est un [cycle](#mémoire).
  - Une [tâche](#une-tâche-travaille-sur-une-copie) reçoit des copies, objets compris : chaque copie se retrouve dans le dictionnaire copié, mais ce n'est plus la
    même clé que dans le dictionnaire de départ.
  - Le JSON n'a que des textes pour clés : `toJson` refuse un tel dictionnaire.
- `a == b` [compare le contenu](#comparer) de deux dictionnaires, sans regarder l'ordre d'ajout.
- Le parcours suit l'ordre d'ajout. Remplacer une valeur garde sa place ; supprimer puis rajouter une clé
  la met à la fin. `for (let k in d)` parcourt seulement les clés.
- Le corps d'un `for` peut modifier le dictionnaire : une entrée supprimée n'est plus visitée, une entrée
  ajoutée le sera.
- `(d[k] ?? 0) += 1` compte : si la clé est absente, on part de 0. Toutes les affectations de ce genre s'écrivent ainsi, `(d[k] ?? "") += mot`, `(d[k] ?? 1) *= 2`, `(d[k] ?? 0)++`.
  C'est `d[k] = (d[k] ?? 0) + 1`, où `d` et `k` ne sont écrits, et calculés, qu'une fois. Une variable ou un champ `int?` conviennent aussi : `(partie.record ?? 0) += 10;`.
- `d[k] += 1` tout court est refusé, car la clé peut être absente, et le message donne l'écriture qui convient : Gallop ne choisit pas la valeur de départ à votre place.
- `d[k]!` arrête le programme si la clé est absente. Pour une struct, il donne une copie : il faut la
  modifier puis la réaffecter.
- Le défaut de `get` est toujours évalué, même si la clé est présente ; celui de `d[k] ?? defaut`, seulement si elle
  est absente.
- Pour réunir deux dictionnaires dans un nouveau : `let tout = a.copy();`, puis `tout.setAll(b);`.
- Pour grouper des valeurs : `groupes[clé] ??= [];`, puis `groupes[clé]?.push(x);`.
- Dans un littéral, deux clés constantes identiques sont refusées. Entre deux struct égales, la dernière l'emporte.
- Si les valeurs sont déjà facultatives (`int?[string]`), `d[k]` ne distingue pas une clé absente d'une
  valeur `null` ; `contains` le fait.
- Les crochets s'enchaînent de gauche à droite : `int[][string]` range des `int[]` par nom, et
  `int[string][]` est un tableau de dictionnaires.

## Texte et saisie

```gallop
method(string) digits(text: string) {
    return text.filter(c => c >= '0' && c <= '9');  // « 06 12-34 » donne « 061234 »
}

method askAge() {
    if (let line = readLine("Ton âge : ") && let age = line.trim().toInt()) {
        println("Dans un an : ${age + 1}");
    }
}
```

| Opération | Résultat |
|---|---|
| `s.length`, `s[i]` | nombre de caractères, caractère à l'indice `i` |
| `s.last()` | le dernier caractère ; arrête le programme si le texte est vide |
| `s.substring(debut, fin)` | de `debut` inclus à `fin` exclu ; sans `fin`, jusqu'au bout |
| `s.indexOf(x)`, `s.lastIndexOf(x)` | `int?`, la première et la dernière position de `x`, `null` s'il est absent |
| `s.contains(x)`, `s.startsWith(x)`, `s.endsWith(x)` | `bool` |
| `s.any(c => condition)`, `s.all(c => condition)` | `bool` ; sur un texte vide, `false` et `true` |
| `s.find(c => condition)` | `char?`, le premier caractère qui convient |
| `s.filter(c => condition)` | un texte, fait des caractères qui conviennent |
| `s.split(x)` | `string[]` ; le séparateur ne peut pas être vide |
| `s.replace(x, y)`, `s.replaceFirst(x, y)` | le texte avec `y` [à la place](#remplacer-du-texte) de `x`, partout ou la première fois |
| `s.toUpper()`, `s.toLower()` | le texte en [majuscules ou en minuscules](#majuscules-et-minuscules) |
| `s.trim()` | sans espaces, tabulations ni fins de ligne aux extrémités |
| `s.alignLeft(n)`, `s.alignRight(n)`, `s.alignCenter(n)` | le texte [complété](#aligner-du-texte) par des espaces jusqu'à `n` caractères |
| `s.toInt()`, `s.toDouble()` | `int?`, `double?` ; tout le texte doit être un nombre, sans espace ni `_`, avec un point et non une virgule ; un signe et `1e3` conviennent |
| `s.toInt(16)` | de même, en base 16, ou dans toute base de 2 à 36 : voir [Calcul sur les bits](#calcul-sur-les-bits) |
| `s.toBytes()` | `int[]`, ses octets en UTF-8 : voir [Lire et écrire des octets](#lire-et-écrire-des-octets) |
| `s.toDate()` | [`DateTime?`](#calculer-avec-des-dates) ; tout le texte doit être une date comme `2026-12-25` |

- Là où `x` est un texte à chercher, un `char` convient aussi : `s.split(',')`.
- Une chaîne n'est pas modifiable : `s[0] = 'x'` est refusé. `s += 'x'` construit une nouvelle valeur.
- Un « caractère » est un code Unicode. Certains emojis composés en comptent donc plusieurs.
- Lire un indice au hasard dans un long texte accentué demande de le parcourir. Un texte sans accent est toujours rapide. Un texte lu dans l'ordre aussi, et même huit
  à la fois : le programme retient où il en est dans chacun.
- Un texte ne peut pas dépasser [4 Go](#mémoire).
- `int(c)` donne le code d'un caractère et `char(n)` l'inverse. Les `char` se comparent par leur code.
- Une chaîne est toujours de l'UTF-8 valide. Un octet invalide lu par `readLine`, dans un fichier ou dans un
  argument, devient `�`.
- `readLine` retire la fin de ligne. Le message affiché avant la saisie est facultatif.
- `readInput(n)` lit exactement `n` octets, fins de ligne comprises, là où un autre programme annonce la taille de son message :
  [messages.gp](../examples/messages.gp). Le compte est en octets, car c'est ainsi que ces programmes l'annoncent : `é` en occupe deux.
  Si l'entrée se termine avant, le résultat est `null`, et ce qui restait est perdu. `readInput(0)` donne `""` sans rien attendre ; un nombre
  négatif arrête le programme.

### Texte sur plusieurs lignes

```gallop
method menu(name: string) {
    println("""
        Bonjour ${name}, que veux-tu faire ?
          1. Jouer
          2. Lire "Les règles"

        Tape un numéro.
        """);
}

// Bonjour Zoé, que veux-tu faire ?
//   1. Jouer
//   2. Lire "Les règles"
//
// Tape un numéro.
```

- Le texte commence à la ligne qui suit les `"""` de début. Ceux de fin sont seuls au début d'une ligne ; le code peut
  continuer après eux, comme ici avec `);`.
- Le décalage à retirer est celui des `"""` de fin. Une ligne moins décalée qu'eux est une erreur, sauf si elle est vide. Les
  mélanges de tabulations et d'espaces aussi, quand ils ne correspondent pas.
- Les espaces à la fin d'une ligne sont gardés.
- Les échappements sont ceux d'un texte ordinaire. Pour écrire `"""` dans le texte : `\"""`. Une ligne ne finit pas par un `\` seul.
- Dans `${...}`, le code peut lui aussi occuper plusieurs lignes, sans règle de décalage. Une valeur de plusieurs lignes s'insère telle
  quelle : ses lignes ne sont pas décalées.
- Une fin de ligne vaut toujours `\n`, même si le fichier vient de Windows.
- C'est une `string` comme une autre : elle peut être une constante, un argument, un motif de `match` ou une clé.

### Aligner du texte

```gallop
struct Player {
    name: string;
    score: int;
}

method show(players: Player[]) {
    println("SCORES".alignCenter(18));
    for (let p in players) {
        println("${p.name.alignLeft(12, '.')}${p.score.alignRight(6)}");
    }
}

//       SCORES
// Zoé.........    12
// Maximilien..  1340
```

- Ces méthodes donnent un nouveau texte, sans changer l'ancien : `name.alignLeft(10);` tout seul est une erreur.
- Un `int`, un `float`, un `double`, un `char` ou un `bool` s'aligne directement. Pour une autre valeur, passer par un texte :
  `"${point}".alignLeft(20)`.
- Un nombre négatif se met entre parenthèses : `(-5).alignRight(4)`. Une variable n'en a pas besoin.
- Le second argument, facultatif, est le `char` qui complète. Des zéros se placent avant le signe : `(-5).alignRight(4, '0')`
  donne `00-5`.
- Un texte aussi long ou plus long que la largeur reste entier. Une largeur nulle ou négative ne change donc rien.
- S'il reste un espace de trop pour centrer, il va à droite.
- La largeur se compte en caractères. Un emoji ou un idéogramme, que le terminal affiche sur deux colonnes, décale la suite.
- `alignRight` aligne la fin des nombres, pas leur virgule : `2.5` et `10.25` ne sont pas l'un sous l'autre.

### Remplacer du texte

```gallop
method letter(name: string) {
    let model = "Bonjour {nom}, votre place est la ___. À bientôt {nom} !";
    println(model.replace("{nom}", name).replaceFirst("___", "12"));
}

// Bonjour Zoé, votre place est la 12. À bientôt Zoé !
```

- Le texte cherché vient d'abord, le nouveau ensuite. Un nouveau texte vide efface : `s.replace(" ", "")`.
- Si le texte cherché n'apparaît pas, le résultat est le texte d'origine. Majuscules et minuscules sont différentes.
- La recherche va de gauche à droite, et ce qui vient d'être écrit n'est pas relu : `"aaa".replace("aa", "b")` donne `ba`, et
  `"a".replace("a", "aa")` donne `aa`.
- Ces méthodes donnent un nouveau texte, sans changer l'ancien : `s = s.replace("a", "b");`. Écrire `s.replace("a", "b");` tout
  seul est une erreur.
- Chercher un texte vide arrête le programme, comme pour `split`.
- Quand des remplacements s'enchaînent, chacun voit le résultat du précédent : échanger deux lettres demande de passer par une
  troisième.

### Majuscules et minuscules

```gallop
let nom = "Épona";
println(nom.toUpper());                 // ÉPONA
println(nom.toLower());                 // épona
println('é'.toUpper());                 // É, un char

let answer = readLine("Encore ? ") ?? "";
if (answer.toLower() == "oui") { println("C'est reparti !"); }
```

- Ces méthodes donnent un nouveau texte, sans changer l'ancien : `nom = nom.toUpper();`. Écrire `nom.toUpper();` tout seul est
  une erreur.
- Toutes les écritures qui ont des majuscules sont comprises : `œ` donne `Œ`, `я` donne `Я`. Le reste ne change pas.
- Un caractère en donne toujours un seul : `ß` reste donc `ß`, et la longueur du texte ne change jamais.
- `sort()` place toujours les majuscules avant les minuscules. Pour les mêler : `noms.sortBy(n => n.toLower());`.

## Fichiers et arguments

```gallop
method(int) main(args: string[]) {      // gallop run copy.gp notes.txt
    if (args.length == 0) { return 1; }
    let lines = readLines(args[0]);
    if (lines == null) {
        eprintln("Impossible de lire ${args[0]}");
        return 1;
    }
    let long = lines.filter(line => line.length > 80);
    if (!writeFile("long.txt", long.join("\n"))) {
        eprintln("Impossible d'écrire long.txt");
        return 1;
    }
    return 0;
}
```

| Opération | Résultat |
|---|---|
| `readFile(chemin)` | `string?`, tout le contenu |
| `readLines(chemin)` | `string[]?`, une `string` par ligne, sans les fins de ligne |
| `writeFile(chemin, texte)` | `bool` ; crée le fichier, ou **remplace** tout son contenu |
| `appendFile(chemin, texte)` | `bool` ; ajoute à la fin, crée le fichier au besoin |
| `fileExists(chemin)` | `bool` ; `false` pour un dossier |
| `fileSize(chemin)` | `int?`, sa taille en octets ; `null` pour un dossier |
| `fileDate(chemin)` | `DateTime?`, quand il a changé pour la dernière fois, à l'heure de l'ordinateur ; `null` s'il n'existe pas. Un dossier convient aussi |
| `setFileDate(chemin, date)` | `bool` ; change cette date, pour un fichier ou un dossier, sans toucher à son contenu |
| `deleteFile(chemin)` | `bool` ; efface un fichier, jamais un dossier |
| `moveFile(ancien, nouveau)` | `bool` ; déplace ou renomme un fichier, sans jamais en **écraser** un autre |
| `copyFile(ancien, nouveau)` | `bool` ; copie un fichier, avec sa date, sans jamais en écraser un autre |
| `replaceFile(ancien, nouveau)` | `bool` ; comme `moveFile`, mais **prend la place** de l'autre fichier, d'un seul coup |
| `fullPath(chemin)` | `string?`, le chemin depuis la racine, sans `..` ni lien ; `null` si rien n'existe à cet endroit |
| `listFolder(chemin)` | `string[]?`, les noms de ce que contient le dossier, dans l'ordre de `sort()` |
| `folderExists(chemin)` | `bool` ; `false` pour un fichier |
| `createFolder(chemin)` | `bool` ; crée le dossier et ceux qui manquent au-dessus ; vrai aussi s'il existe déjà |
| `deleteFolder(chemin)` | `bool` ; efface un dossier, seulement s'il est **vide** |
| `deleteWholeFolder(chemin)` | `bool` ; efface un dossier et **tout ce qu'il contient**, sans retour possible |
| `copyFolder(ancien, nouveau)` | `bool` ; copie un dossier et tout ce qu'il contient, sans jamais rien écraser |
| `moveFolder(ancien, nouveau)` | `bool` ; déplace ou renomme un dossier, sans jamais rien écraser |
| `listAllFiles(chemin)` | `string[]?`, les chemins de tous les fichiers du dossier et de ses sous-dossiers, dans l'ordre de `sort()` |
| `moveToTrash(chemin)` | `bool` ; met un fichier ou un dossier à la corbeille du bureau |
| `makeExecutable(chemin)` | `bool` ; permet de lancer ce fichier comme un programme, à tous ceux qui peuvent le lire ; `false` pour un dossier |
| `isExecutable(chemin)` | `bool` ; ce fichier peut-il se lancer comme un programme ? |
| `isLink(chemin)` | `bool` ; ce chemin est-il un lien vers un autre, même si celui-ci n'existe plus ? |
| `createTempFolder()` | `string?`, le chemin d'un dossier neuf et vide, dans `TMPDIR` ou `/tmp`, et sous Windows dans le dossier provisoire de l'utilisateur ; il s'efface à la fin du programme |
| `inside(fichier)` | `string`, un chemin vers ce fichier, que le programme [emporte](#emporter-des-fichiers) dans son exécutable |

- Un chemin relatif part du dossier où le programme est lancé, pas de celui où il se trouve.
- La raison d'un échec n'est pas donnée. Ignorer le résultat de `writeFile` est permis : l'échec passe
  alors inaperçu.
- `writeFile` et `appendFile` n'ajoutent pas de fin de ligne, comme `printf`.
- `readLines` accepte les fins de ligne de Windows. Un fichier vide donne un tableau vide.
- La marque invisible que certains logiciels Windows placent au début d'un fichier est retirée.
- Toutes ces fonctions lisent et écrivent du texte en UTF-8. Relire puis réécrire ainsi une image ou un vieux fichier Latin-1 l'abîmerait,
  car ses octets invalides deviennent `�` : il faut [readBytes et writeBytes](#lire-et-écrire-des-octets).
- **Un gros fichier ne remplit pas la mémoire** quand la boucle le lit directement : `for (let l in readLines(chemin)!)`, ou avec `?? []` ou `?? return`. Au-delà de 256 Ko,
  il est lu au fur et à mesure, et seul le morceau en cours est gardé. La boucle voit pourtant le fichier tel qu'il était à son début : si le programme va y écrire,
  l'effacer ou lancer un autre programme, ce qui reste est lu juste avant. Seule une bibliothèque en C qui le réécrirait, ou un autre logiciel, peut le changer sous ses yeux.
- `readFile`, et `let lignes = readLines(chemin)`, gardent tout le fichier, puisque le programme peut s'en servir plus tard.
- `listFolder` donne des noms, pas des chemins : écrire `"${dossier}/${nom}"` pour ouvrir l'un d'eux. Les fichiers cachés y sont,
  et ce que contiennent les sous-dossiers n'y est pas.
- `copyFile` recopie chaque octet, donc aussi une image ou un programme, avec les mêmes droits et la même date. `moveFile` les garde aussi,
  et passe d'un disque à l'autre.
- `fullPath` donne le même texte pour deux chemins du même fichier. En parcourant des dossiers, c'est ce qui évite de tourner sans fin dans un lien qui revient en arrière.
- `setFileDate` compte à l'heure de l'ordinateur, comme `fileDate`, et à la seconde près. Au printemps, une heure n'existe pas : 2 h 30 devient alors 3 h 30. Une archive qui rend leur
  date aux fichiers qu'elle contient s'en sert : c'est la bibliothèque `zip` qui en a montré le besoin, comme celui d'`isExecutable`.
- `isLink` regarde le chemin lui-même ; toutes les autres méthodes regardent ce que désigne le lien.
- `isTerminal`, `isExecutable`, `isLink`, `fileDate` et `setFileDate` sont arrivés tard, et un programme peut avoir déjà une méthode de ce nom. La sienne passe alors devant, comme pour les
  [fonctions de calcul](#calcul).
- `writeFile` sur un fichier qui existe commence par le vider : une panne à ce moment perd tout. Pour ce qui compte, écrire à côté, puis remplacer.
  L'ancien contenu ou le nouveau est alors toujours là, même si l'ordinateur s'éteint :

  <!-- avec: let texte = ""; -->
  ```gallop
  let ok = writeFile("scores.neuf", texte) && replaceFile("scores.neuf", "scores.json");
  ```

  Les deux fichiers doivent être sur le même disque.
- `moveFile`, `copyFile` et `replaceFile` refusent les dossiers ; `moveFolder` et `copyFolder` refusent les fichiers. La destination est le nom complet de ce qui sera créé, pas celui du dossier où le mettre.
- Un nom de fichier qui n'est pas du texte UTF-8 est abîmé dans la liste : le programme ne peut pas ouvrir ce fichier.
- `args` contient ce qui suit le fichier `.gp`, sans le nom du programme. Les options de `gallop run` se
  placent donc avant le fichier : `gallop run --leak-check x.gp notes.txt`. Un `--` juste après le fichier ne sert à rien, et n'est pas donné au programme ; pour lui
  en donner un, il en faut deux.

### Dossiers entiers

```gallop
method(int) main() {
    let essai = createTempFolder() ?? return 1;
    if (!copyFolder("photos", "${essai}/photos")) { return 1; }
    for (let chemin in listAllFiles("${essai}/photos") ?? []) { println("${chemin} : ${fileSize(chemin) ?? 0} octets"); }
    return 0;                           // le dossier provisoire s'efface ici, avec la copie
}
```

- **Un lien n'est jamais suivi.** `deleteWholeFolder` efface le lien, pas ce qu'il désigne ; `copyFolder` recrée le lien ; `listAllFiles` n'entre pas dans le
  dossier qu'il désigne, et ne peut donc pas tourner en rond. Un lien vers un fichier, lui, est dans la liste.
- **`deleteWholeFolder` refuse** la racine, le dossier personnel, ceux qui le contiennent, un chemin vide et ceux qui finissent par `.` ou `..` : un chemin mal
  construit ne doit pas pouvoir tout emporter. Il refuse aussi un fichier, et un lien. Si quelque chose ne peut pas être effacé, il efface le reste et renvoie `false` : c'est le cas
  d'un sous-dossier que l'on n'a pas le droit d'ouvrir, sauf s'il est vide.
- **`copyFolder` garde** les droits et les dates. Si un seul fichier ne peut pas être copié, il renvoie `false`, et il ne reste rien de la copie. Copier un dossier dans
  lui-même est refusé, de même qu'un tube ou un appareil.
- **`moveFolder` change de disque** au besoin : il copie, et n'efface l'original qu'une fois la copie complète.
- **`listAllFiles` donne des chemins**, qui commencent par celui que l'on a donné : `listAllFiles("photos")` contient `photos/été/plage.jpg`. Les fichiers cachés y sont,
  les dossiers eux-mêmes n'y sont pas, et un sous-dossier interdit est sauté.
- **`moveToTrash`** se sert, [sous Windows](#pour-windows), de sa corbeille. Sous Linux, c'est la règle commune à ses bureaux : le fichier garde le souvenir de l'endroit d'où il vient, et le bureau sait l'y remettre. Sur un autre
  disque, il va dans la corbeille de ce disque-là (`.Trash-1000` à sa racine), que certains bureaux ne montrent que pour une clé ou un disque externe. Rien n'est jamais recopié.
- **Le dossier de `createTempFolder`** s'efface avec tout ce qu'il contient, que le programme finisse normalement, par `exit`, par une erreur que rien n'attrape ou par un arrêt
  avec message. S'il est interrompu de l'extérieur, par Ctrl-C ou par le système, le dossier reste. Pour garder ce dossier, le déplacer. Un programme qui en
  crée beaucoup peut les effacer lui-même plus tôt. Seul l'utilisateur du programme peut le lire.

### Emporter des fichiers

<!-- extrait -->
```gallop
let style = readFile(inside("style.css"))!;
let logo = loadImage(inside("images/logo.png"));
let niveau = readBytes(inside("niveaux/1.bin"))!;
```

Une image à côté du programme se perd dès que l'on envoie l'exécutable à quelqu'un. Avec `inside`, le compilateur la prend et la range dedans : `gallop build` donne toujours un seul
fichier, pour Linux comme pour Windows.

- **Le chemin part du dossier du fichier `.gp` qui l'écrit**, comme celui d'un `extern "calcul.c"`. Un paquet peut donc emporter ses propres fichiers. Il s'écrit entre guillemets, sans
  `${...}`, puisque le fichier est pris quand on construit le programme. Il doit rester dans le dossier du projet.
- **Un fichier qui manque est une erreur**, signalée avant de construire le programme, et dans l'éditeur. C'est pourquoi `!` ne risque rien derrière `readFile(inside(...))`.
- **`readFile`, `readLines` et `readBytes`** lisent le fichier directement dans l'exécutable, qui est déjà en mémoire.
- **Tout le reste reçoit un vrai chemin** : `loadImage`, `loadSound`, une police, `copyFile`, `open`, `runProgram`, une bibliothèque en C. Au premier `inside`, le programme sort le
  fichier dans un dossier provisoire, qui s'efface à la fin comme celui de `createTempFolder`. S'il ne peut pas, faute de place, il s'arrête avec un message.
- **C'est un modèle, pas un endroit où écrire** : un fichier effacé ou dont la taille a changé est remis comme il était. Pour des réglages que l'on modifie, le copier d'abord :
  `copyFile(inside("reglages.toml"), chemin)`.
- Un fichier demandé à plusieurs endroits n'est rangé qu'une fois. En tout, un programme peut emporter jusqu'à un gigaoctet ; le compilateur recopie par morceaux, et une longue
  musique ne remplit pas sa mémoire.

### Lire et écrire des octets

```gallop
method(int) main() {
    let png = readBytes("docs/budget.png");
    if (png == null) { return 1; }
    println("${png.intAt(16, 4)} × ${png.intAt(20, 4)}");       // 1000 × 700

    let o = "GP".toBytes();             // [71, 80]
    o.push(1);
    o.pushInt(640, 2);                  // 2, 128
    return if (writeBytes("essai.bin", o)) 0 else 1;
}
```

Un octet est un `int` de 0 à 255, dans un tableau ordinaire : tout ce qui marche sur un `int[]` marche ici.

| Opération | Résultat |
|---|---|
| `readBytes(chemin)` | `int[]?`, tous les octets du fichier, sans rien y changer |
| `readBytes(chemin, début, nombre)` | un morceau ; moins d'octets si le fichier s'arrête avant, aucun s'il s'arrête avant le début |
| `writeBytes(chemin, octets)` | `bool` ; crée le fichier, ou **remplace** tout son contenu |
| `appendBytes(chemin, octets)` | `bool` ; ajoute à la fin, crée le fichier au besoin |
| `texte.toBytes()` | `int[]`, ce texte en UTF-8 : `"é".toBytes()` donne `[195, 169]` |
| `octets.toText()` | `string?`, le texte qu'ils forment ; `null` si ce n'est pas de l'UTF-8 |
| `octets.intAt(place, n)` | le nombre rangé là sur `n` octets, le plus fort d'abord : PNG, réseau |
| `octets.littleIntAt(place, n)` | de même, le plus faible d'abord : WAV, ZIP, BMP |
| `octets.pushInt(nombre, n)`, `pushLittleInt` | ajoute ce nombre à la fin, sur `n` octets |
| `octets.doubleAt(place, n)`, `littleDoubleAt` | le nombre à virgule rangé là, sur 4 ou 8 octets |
| `octets.pushDouble(nombre, n)`, `pushLittleDouble` | ajoute ce nombre à virgule à la fin, sur 4 ou 8 octets |

- Un nombre qui n'est pas un octet, comme 300 ou -1, arrête le programme en disant lequel et à quelle place. `writeBytes` le fait avant d'avoir touché
  au fichier. Pour ne garder que les 8 bits du bas : `octets.map(n => n & 0xFF)`.
- Un nombre occupe de 1 à 8 octets. `intAt` arrête le programme si le tableau finit avant, et `pushInt` si le nombre ne tient pas : 65536 sur 2 octets.
- `pushInt` accepte un nombre négatif, mais `intAt` ne sait pas qu'il l'était : -2 sur 2 octets se relit 65534. Pour un nombre qui a un signe, il faut l'étendre,
  de `64 - 8 * n` bits : `octets.intAt(0, 2) << 48 >> 48`. Sur 8 octets, le signe revient tout seul.
- Un nombre à virgule se range comme le fait le processeur, au format IEEE 754, que les autres programmes connaissent. Sur 8 octets, rien n'est perdu. Sur 4, il est
  arrondi : 0,1 se relit 0.10000000149011612. Un nombre trop grand pour 4 octets, comme `1e300`, arrête le programme.
- `readBytes` garde la marque invisible de Windows, que `readFile` retire.
- **En mémoire, ces tableaux prennent la taille du fichier** : 10 Mo pour une photo de 10 Mo. Un `int[]` ordinaire garde 8 octets par nombre, mais le compilateur reconnaît
  ceux qui ne contiennent que des octets, et [les range serrés](#vitesse). S'il n'en est pas sûr, par exemple parce que le programme y range un nombre qui pourrait dépasser 255,
  le tableau reste ordinaire et prend 8 fois la taille du fichier. Le programme fait la même chose dans les deux cas.
- `for (let o in readBytes(chemin)!)` lit un gros fichier [au fur et à mesure](#fichiers-et-arguments), comme avec `readLines`. Pour avancer soi-même par morceaux :

  <!-- avec: let chemin = ""; -->
  ```gallop
  for (let place in 0..<(fileSize(chemin) ?? 0) by 65536) { let morceau = readBytes(chemin, place, 65536)!; }
  ```

Deux exemples : [nature.gp](../examples/nature.gp) dit ce qu'est un fichier d'après ses premiers octets, et [melodie.gp](../examples/melodie.gp) écrit un petit air
dans un fichier son.

## Exceptions

```gallop
exception SoldeInsuffisant { manque: int; }
exception CompteFerme { nom: string; }

class Compte {
    let nom: string;
    var solde: int = 0;
    var ferme: bool = false;

    method retirer(somme: int) {
        if (ferme) { throw CompteFerme { nom: nom }; }
        if (somme > solde) { throw SoldeInsuffisant { manque: somme - solde }; }
        solde -= somme;
    }
}

method payer(compte: Compte, prix: int) {
    try {
        compte.retirer(prix);
        println("payé");
    } catch (e: SoldeInsuffisant) {
        println("il manque ${e.manque}");
    } catch (e) {
        println("impossible : ${e}");       // impossible : CompteFerme { nom: "Zoé" }
    } finally {
        println("au revoir");
    }
}
```

- `throw` arrête la méthode, puis celle qui l'a appelée, et ainsi de suite jusqu'au premier `try` dont un `catch` convient. Le programme
  reprend après ce `try`. Rien n'est perdu en route : les variables disparaissent comme avec `return`, et leurs destructeurs se lancent.
- Une exception est une struct que l'on peut lancer : champs, valeurs par défaut, méthodes, `toString`, `private`, `==`, types génériques.
  On peut donc aussi la ranger dans une variable et la lancer plus tard. Seule une exception se lance, et seule une exception s'attrape.
- Les `catch` se lisent dans l'ordre, et un seul s'exécute. `catch (e)` doit être le dernier. On ne sait pas quel type il a attrapé : `e` peut
  s'afficher, se garder et se relancer, mais ses champs ne se lisent pas.
- `throw e;` relance l'erreur attrapée, qui garde la ligne où elle a été lancée d'abord. Une erreur lancée dans un `catch` n'est pas
  attrapée par les `catch` voisins.
- `finally` s'exécute toujours, que le `try` se termine, lance une erreur, ou en sorte par `return`, `break` ou `continue`. La valeur d'un
  `return` est calculée avant. Une erreur lancée dans un `finally` remplace celle qui était en cours ; `return` y est interdit, et `break`
  et `continue` ne peuvent pas en sortir, car ils la feraient oublier sans que cela se voie.
- `try` demande au moins un `catch` ou un `finally`, et des accolades. `throw` ne donne pas de valeur, mais peut suivre `??` : `readFile(chemin) ?? throw Absent { }`.
- Gallop suit les chemins : après `if (t == null) { throw Vide { }; }`, `t` n'est plus `null`, et une méthode qui finit par `throw` n'a pas besoin
  de `return`. Dans un `catch`, une variable affectée par le `try` a pu l'être ou non : si elle peut être `null`, il faut la tester de nouveau.
- Un objet dont le constructeur lance une erreur n'a jamais existé : ses champs sont relâchés, mais son destructeur ne se lance pas.
- Une méthode qui modifie une struct ou un tableau puis lance une erreur ne revient pas en arrière : ce qui est fait reste fait. Seul `sortBy`
  laisse le tableau tel qu'il était.
- Une erreur ne sort pas d'un destructeur, car il se lance parfois à cause d'une autre erreur : s'il ne l'attrape pas lui-même, le programme
  s'arrête.
- Une erreur que rien n'attrape arrête le programme avec le code 101. `gallop test` la montre sous le nom du test, et passe au suivant :

```text
╭─ Erreur ── compte.gp:6:26
│
│  if (n > solde) { throw SoldeInsuffisant { manque: n - solde }; }
│                   ^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^
│  Personne n'attrape cette erreur : SoldeInsuffisant { manque: 5 }
│
╰─ Solution : attrape-la avec
   « try { ... } catch (e: SoldeInsuffisant) { ... } ».
```

- Pour une erreur attendue tout de suite par l'appelant, comme un texte qui n'est pas un nombre, renvoyer `null` reste plus simple :
  c'est ce que font `toInt`, `readFile` et les autres méthodes pour les textes, les fichiers et le système. Celles qui ont une raison à donner lancent une exception, dont `message` la dit :
  [`NetworkError`](#réseau) pour le réseau, [`JsonError`](#json) pour le JSON, [`MediaError`](#ce-quil-faut-sur-lordinateur) pour les fenêtres, les images et les sons. Attendre une tâche que l'on
  a [arrêtée](#arrêter-une-tâche) lance une `TaskCancelled`.
- Le compilateur cherche d'où une erreur peut sortir, et le programme n'en cherche une qu'après ces appels-là. Un programme sans `throw`
  n'a rien à vérifier.
- `exception`, `throw`, `try`, `catch` et `finally` ne peuvent plus servir de nom.

## Appeler du C

Il y a deux façons de se servir d'une bibliothèque écrite en C :

| | `extern "libz.so.1" { ... }` | `extern "zlib.h" link "z" { ... }` |
|---|---|---|
| ce que l'on nomme | la [bibliothèque elle-même](#nommer-la-bibliothèque), déjà installée | son fichier `.h` |
| pour construire le programme | rien de plus | un [compilateur C](#quand-il-faut-un-compilateur-c), et les fichiers de développement |
| la taille des nombres | à écrire : `uint32` | connue du compilateur C |
| les constantes | à recopier, à côté du bloc | annoncées dans le bloc |

La première convient à une bibliothèque que l'on trouve partout. Ce qui suit vaut pour les deux, sauf là où c'est dit.

<!-- extrait -->
```gallop
extern "zlib.h" link "z" {
    let Z_BEST_SPEED: int;
    method(string) zlibVersion();
    method(int) crc32(debut: int, texte: string, taille: int);
}

method main() {
    println("zlib ${zlibVersion()} : ${crc32(0, "abc", 3)}");
}
```

Un bloc `extern` nomme un fichier `.h`, puis annonce ce que le programme en utilise. Le reste du programme s'en sert comme de n'importe quelle
méthode. `link "z"` ajoute la bibliothèque, comme `-lz` ; il en faut parfois plusieurs : `link "a", "b"`.

- Le fichier est cherché à côté du `.gp`, puis parmi ceux du système.
- `extern "pont.c" { ... }` ajoute au programme un fichier C que l'on écrit soi-même. Ses fonctions peuvent être `static`, et il choisit ses
  propres `#include`.
- Un membre se nomme comme en C. `private` devant lui le cache aux autres fichiers. `extern` et `link` restent des noms utilisables ailleurs.
- Une macro s'annonce comme une fonction. Le même nom peut s'annoncer plusieurs fois avec des types différents.
- Le compilateur C vérifie les annonces : un nom qui n'existe pas, un mauvais nombre d'arguments ou un type qui ne va pas donnent une erreur à la
  ligne de l'annonce. Cela se voit avec `gallop build` ou `gallop run` ; `gallop check` et l'éditeur ne lisent pas le C.

### Nommer la bibliothèque

```gallop
let Z_BEST_SPEED = 1;                  // la bibliothèque ne contient pas ses constantes

extern "libz.so.1" {
    method(string) zlibVersion();
    method(uint32) crc32(debut: int, texte: string, taille: int);
    method(int32) compress2(vers: uint8[], place: int64[], octets: uint8[], taille: int, niveau: int);
}
```

Le nom est celui du fichier, sans dossier : `ls /usr/lib/x86_64-linux-gnu` les montre sur Ubuntu et Debian. Il faut écrire son numéro, comme `.so.1` : sans lui, le fichier
n'existe souvent que sur les ordinateurs où l'on programme. Exemple complet : [compresse.gp](../examples/compresse.gp).

**La taille des nombres.** Une bibliothèque installée ne dit pas si `crc32` renvoie un nombre de 32 ou de 64 bits, et se tromper donnerait un résultat faux sans prévenir. Elle s'écrit
donc, d'après la documentation de la bibliothèque :

| En C | Dans le bloc |
|---|---|
| `int`, `int32_t`, un `enum` | `int32` |
| `unsigned int`, `uint32_t` | `uint32` |
| `long`, `size_t`, `int64_t` | `int64` ; un `long` est un `int32` [sous Windows](#une-bibliothèque-sous-windows) |
| `short`, `unsigned short` | `int16`, `uint16` |
| `signed char`, `unsigned char` | `int8`, `uint8` |

- Ces mots n'existent que dans le bloc d'une bibliothèque. Pour le reste du programme, ce sont des `int` comme les autres.
- Un caractère du C n'est qu'un nombre : il s'annonce `uint8`, ou `uint32` pour un `wchar_t`, et `char(n)` en fait un caractère de Gallop.
- La taille est exigée pour ce que la bibliothèque renvoie ou range en mémoire : résultats, champs, tableaux, variables. `int` y est refusé, avec une explication. Pour un simple
  paramètre, `int` suffit. Un `unsigned long` s'écrit `int64` : au-delà de 9 223 372 036 854 775 807, il paraît négatif.
- Un nombre qui n'entre pas dans la taille annoncée arrête le programme, au lieu d'être coupé : `Pour « crc32 », 300 n'entre pas dans un « uint8 ».`.
- `uint8[]` est un tableau d'octets : la bibliothèque en reçoit une copie à la bonne taille, et ce qu'elle y change revient dans le tableau après l'appel.

**Les vérifications.** `gallop check` et l'éditeur lisent la liste des noms de la bibliothèque : un nom qui n'y est pas est une erreur. Les types, eux, ne sont vérifiés par personne : une
bibliothèque ne contient que des noms. Si elle n'est pas installée sur l'ordinateur où l'on construit, un avertissement le dit, et le programme se construit quand même.

**Au départ du programme.** Les bibliothèques dont il se sert sont chargées avant la première ligne de `main`. S'il en manque une, ou l'une des fonctions qu'il appelle, le programme s'arrête aussitôt :
`La bibliothèque « libz.so.1 » n'est pas installée sur cet ordinateur.` Ce qui est annoncé mais jamais appelé n'est pas demandé : un bloc peut décrire toute une bibliothèque sans rien coûter au
programme, qui démarre même si elle est absente et ne lui sert à rien. De même, un paquet peut annoncer des fonctions que la version installée ici n'a pas encore.

**Quand elle plante.** Une adresse qui ne sert plus, un nombre faux, et la fonction d'une bibliothèque touche à une mémoire interdite. Le programme s'arrête alors comme pour ses propres fautes, avec
la ligne de l'appel, et ce qu'il avait déjà affiché reste :

```
╭─ Erreur ── essai.gp:14:13
│
│  println(strlen(8));
│          ^^^^^^^^^
│  « strlen » a touché à une mémoire interdite.
│
╰─ Pourquoi : c'est une fonction d'une bibliothèque. Elle a sans doute reçu une
   mauvaise valeur, ou une adresse qui ne sert plus.
```

Il en va de même si elle s'arrête d'elle-même, comme `abort`, ou divise par zéro. Pour le savoir, le programme retient avant chaque appel l'endroit où il est : une écriture en mémoire, trop peu pour se
mesurer, avec 200 millions d'appels à `abs`.

**Les struct** contiennent tous les champs de la bibliothèque, dans son ordre, avec leur taille : personne d'autre ne sait comment elle est rangée. Un `char nom[32]` y est un
`uint8[32]`. Une struct annoncée pour une bibliothèque ne peut pas être donnée à une fonction annoncée avec un `.h`, ni l'inverse.

**Limites.**

- Une bibliothèque ne contient ni les constantes, ni les macros de son `.h`. Une variable se lit (`let optind: int32;`), mais ne se change pas.
- Les noms déjà pris par Gallop, comme `printf` ou `round`, ne peuvent pas être annoncés.
- Le programme dépend alors de la bibliothèque C du système, `libc.so.6`. Il ne se lance donc pas sur Alpine Linux, qui en a une autre.

### Une bibliothèque sous Windows

Une même bibliothèque ne porte pas le même nom sous Linux et sous Windows. Le bloc donne les deux, et le reste du programme ne change pas :

<!-- extrait -->
```gallop
extern "libSDL3.so.0" or "SDL3.dll" {
    method(bool) SDL_Init(flags: uint32);
    method(string) SDL_GetError();
}
```

- `gallop build` prend le premier nom, et `gallop build --windows` le second. Leur ordre est libre.
- Un seul nom suffit à un programme qui n'est que pour un système : `extern "user32.dll" { ... }` se sert de Windows lui-même. Le construire pour l'autre est refusé, et le message dit quel nom ajouter.
- **Où mettre la DLL.** À côté du fichier `.gp` ou de `gallop.toml` pour `gallop run`, et à côté du `.exe` quand on le donne à quelqu'un : c'est là que Windows la cherche d'abord, avant ses propres dossiers.
  Un paquet peut aussi apporter la sienne, à côté de son `gallop.toml` : qui s'en sert n'a rien à recopier pour `gallop run`. Celle du projet passe avant.
  Les siennes, comme `kernel32.dll`, `user32.dll` ou `msvcrt.dll`, sont déjà là. Il faut une DLL de 64 bits.
- **Les vérifications.** Les noms sont lus dans la DLL si elle est là, sinon dans la bibliothèque de Linux. Comme les deux peuvent différer un peu, un nom qui manque dans celle de l'autre système ne donne
  alors qu'un avertissement.
- **Un `long` du C a 64 bits sous Linux, et 32 sous Windows** ; un `wchar_t`, 32 et 16. Une fonction qui en renvoie un, ou qui en range dans un tableau ou une struct, ne peut donc pas être annoncée
  dans un bloc pour les deux systèmes ; un simple paramètre, si.
- Une DLL absente arrête le programme dès le départ : `Je ne trouve pas « SDL3.dll ». Solution : mets ce fichier dans le même dossier que le programme.` Une DLL [qui plante](#nommer-la-bibliothèque) est
  nommée comme sous Linux.
- Un programme pour Windows ne peut pas nommer de fichier `.h` ou `.c`, car il lui faudrait un compilateur C pour Windows. On en fait d'abord une DLL.

Windows a ses propres règles pour passer des nombres et des struct à une fonction. Des programmes tirés au hasard les vérifient : chacun appelle, dans les deux sens, les fonctions d'une DLL faite par un
compilateur C, avec toutes sortes de nombres, de tableaux et de struct, et doit trouver exactement ce que le C a reçu.

### Une fonction dont on n'a que l'adresse

Certaines fonctions ne sont dans aucune bibliothèque. Les cartes graphiques en ont ainsi des centaines : leur pilote en donne l'adresse à qui la demande par son nom. Dans un tel bloc, une méthode du programme
prend la place de la bibliothèque :

<!-- extrait -->
```gallop
extern "libvulkan.so.1" {
    method(int64) vkGetInstanceProcAddr(instance: int64, name: string);
}

class Vulkan { static var instance: int = 0; }

method(int) find(name: string) { return vkGetInstanceProcAddr(Vulkan.instance, name); }

extern find {
    method vkCmdDrawMeshTasksEXT(commands: int64, x: uint32, y: uint32, z: uint32);
}
```

`vkCmdDrawMeshTasksEXT(commands, 8, 1, 1);` s'appelle ensuite comme n'importe quelle méthode.

- `find` est une méthode ordinaire, au nom que l'on veut : elle reçoit le nom d'une fonction et renvoie son adresse, un `int`. Elle peut venir d'un autre fichier, `extern outils.find { ... }`, ou être
  elle-même une fonction du C : `extern glXGetProcAddress { ... }`.
- Elle n'est appelée qu'une fois par fonction, au premier appel de celle-ci, pour tout le programme. Ce qui n'est jamais appelé n'est jamais cherché.
- Ensuite, un tel appel ne coûte pas plus cher que celui d'une bibliothèque : 3 milliardièmes de seconde pour l'un comme pour l'autre, sur 100 millions d'appels à `labs`.
- Si elle renvoie 0, le programme s'arrête à la ligne de l'appel : `« find » ne trouve pas « vkCmdDrawMeshTasksEXT ».` Elle peut aussi lancer une erreur à elle, qui s'attrape comme les autres.
- La taille des nombres s'écrit, comme pour [une bibliothèque](#nommer-la-bibliothèque), et ses struct peuvent servir ici aussi. Personne ne vérifie les noms avant que le programme ne tourne.

### Ce qui passe entre Gallop et le C

| Gallop | C |
|---|---|
| `int` | tout type entier ; un nombre trop grand pour lui est coupé, comme en C |
| `double`, `float`, `bool` | tout type de nombre |
| `char` | le numéro du caractère, dans un type entier |
| `string` | `const char *`, terminé par un octet nul |
| `int[]`, `double[]`, `float[]`, `bool[]`, `char[]` | l'adresse des éléments : `int64_t *`, `double *`, `float *`, `bool *`, `uint32_t *` |
| `class X;` | `X *`, une adresse que Gallop garde sans savoir ce qu'elle contient |
| une struct du C | la struct elle-même |
| `X?`, pour une struct du C | son adresse, ou `NULL` |
| `X[]`, pour une struct du C | l'adresse du premier élément |
| `X?[]`, pour une `class X;` | `X **` : le C y range des objets |
| une fonction | l'adresse d'une fonction |

- **Textes.** Le C reçoit le texte pendant l'appel seulement : il ne doit ni le garder, ni le modifier. Un texte que le C renvoie est copié, puis laissé
  tel quel. S'il fallait le libérer, une petite fonction dans un `.c` s'en charge.
- **`null`.** Une fonction qui peut renvoyer `NULL` s'annonce avec un `?` : `method(FILE?) fopen(...)`. Sans lui, un `NULL` arrête le programme avec un message
  qui nomme la fonction.
- **Tableaux.** Le C peut changer les éléments, mais pas la longueur, qu'il faut lui donner : `somme(t, t.length)`. Le tableau ne doit pas grandir pendant l'appel.
- Les dictionnaires, les enums, les classes et les struct de Gallop ne passent pas. L'erreur le dit dès `gallop check`.

### Objets

<!-- extrait -->
```gallop
extern "stdio.h" {
    class FILE;
    method(FILE?) fopen(chemin: string, mode: string);
    method(int) fclose(f: FILE);
}

class Journal {
    private let fichier: FILE;
    constructor(chemin: string) { fichier = fopen(chemin, "a")!; }
    destructor() { fclose(fichier); }
}
```

Gallop ne libère jamais un objet du C : c'est au programme d'appeler la bonne fonction, une seule fois. Le plus sûr est de le ranger dans une classe, et
de le rendre dans son `destructor`. Un tel objet se compare avec `==` (même adresse), mais ne s'affiche pas et ne se crée pas avec des accolades.

Beaucoup de bibliothèques ne renvoient pas l'objet : elles le rangent dans une case qu'on leur donne. C'est un tableau d'un élément, vide au départ :

```gallop
extern "libsqlite3.so.0" {
    class sqlite3;
    method(int32) sqlite3_open(chemin: string, vers: sqlite3?[]);
    method(int32) sqlite3_close(base: sqlite3);
}

method main() {
    let vers: sqlite3?[] = [null];
    if (sqlite3_open("scores.db", vers) == 0) { println("ouverte"); }
    sqlite3_close(vers[0]!);
}
```

Pour se servir vraiment d'une base SQLite, il y a le paquet [sqlite](https://gallop-packages.darklash.fr/sqlite), écrit de cette façon.

Le nom doit être celui d'un type C utilisable seul. Pour `struct tm`, un `typedef struct tm Tm;` dans un `.c` suffit.

### Struct

<!-- extrait -->
```gallop
extern "SDL3/SDL.h" link "SDL3" {
    struct SDL_FRect { x: float; y: float; w: float; h: float; }
}
```

- L'ordre des champs est libre, et ceux qui ne servent pas peuvent manquer : ils valent alors zéro.
- Les champs peuvent être des nombres, des `bool`, des `char`, des textes (`char *` ou `char nom[32]`), des objets du C, d'autres struct du C, et des tableaux
  de taille fixe de tout cela. Un texte trop long pour un `char nom[32]` est raccourci, sans couper une lettre.
- Le C travaille sur une copie. Avec `X[]`, ce qu'il change revient dans le tableau après l'appel ; avec `X` et `X?`, non.

### Constantes

Une constante du C est lue à chaque utilisation. Elle sert de motif dans un `match` (`ENOENT => ...;`), pour les `int` et les `char`. Elle ne peut pas servir
de taille de tableau, ni dans une constante du programme : Gallop ne connaît pas sa valeur d'avance.

### Donner une fonction au C

<!-- extrait -->
```gallop
extern "pont.c" {
    method chaque(n: int, f: (int) => void);     // static void chaque(int n, void (*f)(int64_t)) { ... }
}

method main() {
    chaque(3, i => println("tour ${i}"));
}
```

- Le C ne garde que l'adresse de la fonction. Elle ne peut donc utiliser ni les variables qui l'entourent, ni `this` : on écrit sur place une fonction qui
  n'en utilise pas, ou le nom d'une méthode. Pour garder une valeur entre deux appels, il y a les `static var`.
- Côté C, un `int` est un `int64_t`, un `char` un `uint32_t`, et un texte un `const char *`. Si la bibliothèque attend une autre forme, comme `qsort`, quelques lignes
  dans un `.c` font le lien. Avec le nom d'une bibliothèque, aucun `.c` : les tailles s'écrivent aussi dans le type de la fonction, `(int32, Point?) => int32`.
- Une exception qui sortirait de la fonction arrête le programme. Il faut l'attraper à l'intérieur.
- Le C ne doit pas appeler la fonction depuis un autre thread.

## Réseau

```gallop
method main() {
    try {
        let r = httpGet("https://exemple.fr/meteo.txt");
        println(if (r.status == 200) r.body else "Le site répond ${r.status}");
    } catch (e: NetworkError) {
        println("Panne : ${e.message}");       // Panne : adresse inconnue : exemple.fr
    }
}
```

Toute panne du réseau lance une `NetworkError`, dont `message` donne la raison. Ces noms sont toujours disponibles, sans `import`. Un programme qui
appelle ainsi une de ses propres méthodes, ou un de ses types, garde les siens.

### Demander une page

| Méthode | Ce qu'elle fait |
|---|---|
| `httpGet(url)` | la page à cette adresse |
| `httpPost(url, texte)` | envoie ce texte |
| `httpRequest("PUT", url, texte, ["Accept": "text/plain"])` | de même, en choisissant la méthode et les en-têtes ; un `int[]` au lieu du texte envoie des octets, comme ceux d'une image |
| `download(url, "photo.png")` | range ce qui s'y trouve dans un fichier, même une image |
| `urlEncode("thé & café")` | `th%C3%A9%20%26%20caf%C3%A9`, un mot à mettre dans une adresse |

Les trois premières donnent une `Response` : `status` (200 si tout va bien), `body` (le texte) et `headers`, un dictionnaire dont les clés sont en minuscules :
`r.headers["content-type"] ?? "?"`.

- **Une page absente n'est pas une panne** : le site a répondu, et `status` vaut 404. `download`, qui ne rend rien, lance alors une `NetworkError`.
- **https** passe par OpenSSL, présent sur presque tous les Linux ; il n'est chargé que si une adresse https sert vraiment. Sous Windows, c'est Windows qui s'en charge. Le certificat du site
  est toujours vérifié.
- Les redirections sont suivies, dix au plus. Les en-têtes `Authorization` et `Cookie` ne suivent pas chez un autre site.
- Un site muet pendant 30 secondes est une panne.
- `body` est un texte : ce qui n'en est pas y devient `�`. Pour une image, `r.bytes()` donne les octets reçus, tels quels, dans un `int[]`. `download` les range
  directement dans un fichier, sans passer par la mémoire, et seulement si tout est arrivé.
- `httpPost` annonce du JSON si le texte commence par `{` ou `[`, sinon du texte : `httpPost(url, toJson(joueur))` suffit donc. Un en-tête `Content-Type` en
  décide autrement.

Exemple : [page.gp](../examples/page.gp).

### Deux programmes qui se parlent

```gallop
let serveur = listen(7000);             // chez Zoé
let ami = serveur.accept();             // attend que quelqu'un se connecte
println(ami.readLine() ?? "parti");
ami.write("Bien reçu !\n");

let c = connect("localhost", 7000);     // chez Max
c.write("Bonjour\n");
println(c.readLine() ?? "parti");       // Bien reçu !
```

| Membre d'une connexion | Ce qu'il fait |
|---|---|
| `readLine()` | la prochaine ligne, sans sa fin ; `null` si l'autre a fermé la connexion |
| `readInput(n)` | exactement `n` octets ; `null` si l'autre s'arrête avant |
| `readAll()` | tout, jusqu'à ce que l'autre ferme |
| `write(texte)` | envoie ce texte, sans ajouter de fin de ligne |
| `host`, `port` | l'adresse et le port de l'autre |
| `timeout` | les secondes d'attente avant une `NetworkError` ; 0, sa valeur de départ : sans limite |
| `close()` | ferme tout de suite, même si une autre tâche y lit : `readLine()` lui donne alors `null`, jamais le début d'une ligne ; sinon, la connexion se ferme quand plus rien ne l'utilise |

- `listen(0)` choisit un port libre, que donne `serveur.port`. Un serveur a aussi `timeout` et `close()`.
- `listen(7000)` accepte tous les ordinateurs qui peuvent joindre celui-ci ; `listen("localhost", 7000)`, seulement les programmes de celui-ci.
- Rien n'est chiffré : ces connexions ne conviennent pas à un secret sur Internet.

Exemple : [discussion.gp](../examples/discussion.gp).

### Un serveur web

```gallop
serve(8080, r => Response { body: "Bonjour ${r.path}" });
```

`serve` appelle la fonction pour chaque demande, sans jamais s'arrêter. Elle reçoit une `Request` :

| Champ | Pour `/chats?couleur=noir` |
|---|---|
| `verb` | `GET`, ou `POST` pour un formulaire (`method` est un mot-clé) |
| `path` | `/chats` |
| `query` | `["couleur": "noir"]` |
| `form()` | les réponses d'un formulaire, dans un dictionnaire aussi |
| `body`, `headers` | le texte reçu et les en-têtes, dont les noms sont en minuscules |
| `bytes()` | ce qui est arrivé, octet par octet : une image, une archive |
| `host` | l'adresse du visiteur |

- Tout ce que la `Response` ne dit pas a une valeur : `status` vaut 200, et le type de la page se devine. Un texte qui commence par `<` est
  du HTML, par `{` ou `[` du JSON, et le reste du texte simple. `headers: ["Content-Type": "text/css"]` en décide autrement.
- `Response { file: "images/logo.png" }` envoie un fichier, ou répond 404 s'il n'existe pas. Un chemin qui contient `..` est refusé avant d'arriver au
  programme : `file: "public" + r.path` ne peut donc pas sortir du dossier `public`, sauf par un lien qui s'y trouverait.
- Une erreur lancée par la fonction ne coupe pas le serveur : le visiteur reçoit une page 500, et le message s'affiche dans la sortie d'erreur.
- Plusieurs visiteurs envoient leur demande et reçoivent leur réponse à la fois : un visiteur lent, ou un gros fichier, ne fait attendre personne. La
  fonction, elle, n'est appelée que pour une demande à la fois : elle peut compter les visites dans une variable, mais une réponse longue à préparer fait
  attendre les suivantes.
- Lancé dans une [tâche](#tâches), un serveur s'arrête avec `cancel()`, et son port est libre aussitôt.
- `serve(8080, ...)` répond à tout le réseau, `serve("localhost", 8080, ...)` seulement à cet ordinateur. Il ne parle pas https.
- Un texte reçu de plus de 64 Mo est refusé.

Exemple : [livre.gp](../examples/livre.gp), un livre d'or.

Pour un site de plusieurs pages, avec des adresses comme `/joueurs/12`, des formulaires et des protections, voir la bibliothèque [website](https://gallop-packages.darklash.fr/website).

### Messages UDP

```gallop
let prise = openUdp(7000);              // openUdp() : sur un port libre, pour parler le premier
let m = prise.receive();
println("${m.host} dit : ${m.text}");
prise.send(m.host, m.port, "Bien reçu");
```

De petits messages, sans connexion : chacun arrive entier, ou se perd sans que rien ne le dise. Un message contient au plus 65 507 octets. `timeout`
et `close()` marchent comme pour une connexion.

### Limites

Un serveur envoie une image avec `file`, donc à partir d'un fichier : une `Response` n'a pas de place pour des octets préparés en mémoire.
Pas de proxy, ni de nom de site accentué (il faut écrire sa forme `xn--...`), ni de connexion chiffrée en dehors de http, ni de websocket.

## JSON

```gallop
struct Joueur { nom: string; age: int; ville: string?; }

method main() {
    try {
        let joueurs = fromJson<Joueur[]>(readFile("joueurs.json") ?? "[]");
        joueurs.push(Joueur { nom: "Zoé", age: 12, ville: null });
        writeFile("joueurs.json", toJson(joueurs, 4));
    } catch (e: JsonError) {
        println(e.message);         // ligne 3 : « [0].age » devrait être un int, pas "douze"
    }
}
```

| Méthode | Ce qu'elle fait |
|---|---|
| `fromJson<Joueur>(texte)` | lit ce texte, quand on sait ce qu'il contient |
| `parseJson(texte)` | le lit quand on ne le sait pas ; donne un `Json` |
| `toJson(joueur)` | `{"nom":"Zoé","age":12,"ville":null}`, sur une seule ligne |
| `toJson(joueur, 4)` | sur plusieurs lignes, chaque niveau décalé de 4 espaces |
| `fromJson<Joueur>(doc["joueur"])` | passe d'un `Json` à un vrai type |

Un texte qui ne convient pas lance une `JsonError`, dont `message` dit où et pourquoi. Ces noms sont toujours disponibles, sans `import`. Un programme
qui déclare une méthode ou un type de ce nom garde le sien.

### Dans ses propres types

| En Gallop | En JSON |
|---|---|
| struct, classe | `{"nom": "Zoé", "age": 12}` |
| tableau, `int[3]` | `[1, 2, 3]` |
| dictionnaire | `{"Zoé": 12}` ; une clé `int`, `char`, `bool` ou d'un enum simple s'y écrit entre guillemets : `{"3": "trois"}` |
| `string`, `char` | `"Zoé"`, `"Z"` |
| `null` | `null` |
| enum | `"Nord"`, ou avec des données `{"Rond": {"rayon": 2}}` |
| `DateTime` | `"2026-12-25T20:05:41"` |

- **Un champ absent** garde sa valeur de départ, ou vaut `null` s'il est d'un type `T?`. Sinon, c'est une erreur. Un `null` écrit dans le texte n'est accepté
  que par un type `T?`, même si le champ a une valeur de départ.
- **Un champ de trop** est ignoré : une struct ne déclare que ce qui l'intéresse. S'il est écrit deux fois, le dernier compte.
- **`prenom: string as "first-name";`** donne un autre nom au champ dans le JSON (`let prenom: ...` dans une classe). `as` se place juste après le type, avant la valeur de départ. La donnée
  d'un cas d'enum peut en avoir un aussi.
- Un champ `private`, `protected` ou `weak` n'est ni écrit ni lu ; un champ `static` non plus. Si tous les champs d'un type sont `private` ou `protected`, `toJson` le refuse, car il ne resterait rien ; un objet
  qui n'a que des champs `weak` s'écrit `{}`, comme un objet sans champ.
- Une classe se lit comme une struct, sauf si elle a un `constructor` ou si elle est `abstract`. Une interface ne se lit pas non plus : le texte ne dit pas
  quelle classe créer. Toutes s'écrivent, avec les champs de la vraie classe de l'objet : un `Chien` rangé dans un `Animal[]` garde les siens.
- Un `int` accepte `12.0` et `1e3`, mais ni `12.5` ni un nombre trop grand. Un `double` entier s'écrit sans décimale : `2`.
- Une date se lit aussi sans l'heure, avec une espace à la place du `T`, ou avec un décalage (`Z`, `+02:00`) : elle est alors ramenée à l'heure de l'ordinateur.
- Une fonction, un objet du C ou un type dont tous les champs sont cachés ne s'écrivent pas : le compilateur le refuse, et dit quel champ est en cause.
- `toJson` lance une `JsonError` pour un nombre infini ou `nan`, que le JSON ne connaît pas, et au-delà de 1 000 niveaux : un objet qui se contient lui-même
  ne boucle donc pas sans fin.

### Sans connaître sa forme

<!-- avec: let url = ""; -->
```gallop
let doc = parseJson(httpGet(url).body);
println(doc["joueurs"][0]["nom"].text() ?? "inconnu");
for (let j in doc["joueurs"].items()) { println(j["age"].toInt() ?? 0); }
```

| Membre d'un `Json` | Ce qu'il donne |
|---|---|
| `doc["nom"]`, `doc[0]` | un champ, un élément ; un `Json` nul s'il n'existe pas |
| `text()`, `toInt()`, `toDouble()`, `toBool()` | sa valeur, ou `null` si ce n'est pas ce type |
| `items()`, `fields()` | ses éléments dans un tableau, ses champs dans un dictionnaire ; vides s'il n'en a pas |
| `isNull()` | `true` pour `null`, et pour ce qui n'existe pas |

- Demander ce qui n'existe pas n'est pas une faute : `doc["a"][3]["b"]` donne un `Json` nul, et le `??` de la fin suffit.
- `println(doc["nom"])` affiche du JSON, donc `"Zoé"` avec ses guillemets ; `text()` donne le texte lui-même.
- C'est un enum, `Null, Bool, Int, Double, Text, List, Object` : `match` le parcourt, et `Json.Object(["nom": Json.Text("Max")])` en construit un.
- Un champ de type `Json`, dans une struct, accepte n'importe quoi. Absent, il est nul.

Exemples : [scores.gp](../examples/scores.gp), qui garde des scores dans un fichier, et [meteo.gp](../examples/meteo.gp), qui interroge un site.

## Fenêtres et dessin

```gallop
method main() {
    let w = Window("Balle", 800, 600);
    var x = 0.0;
    while (w.isOpen()) {
        if (w.isDown(Key.Right)) { x += 200 * w.elapsed; }      // 200 pixels par seconde
        if (w.wasPressed(Key.Escape)) { w.close(); }
        w.clear(Color.White);
        w.circle(x, 300, 20, Color.Red);
        w.text(10, 10, "x = ${round(x)}", 24, Color.Black);
        w.show();
    }
}
```

Le programme garde sa propre boucle : il dessine une image entière, puis `show()` la montre et attend la suivante, 60 fois par seconde. C'est aussi
`show()` qui lit le clavier et la souris : ce qu'ils donnent ne change pas entre deux appels. Ces noms sont toujours disponibles, sans
`import`. Un programme qui déclare lui-même une `Window` ou une `Color` garde les siennes.

Exemples : [briques.gp](../examples/briques.gp), un casse-briques, et [peinture.gp](../examples/peinture.gp), un petit logiciel de dessin.

### Dessiner

| Méthode | Ce qu'elle dessine |
|---|---|
| `clear(couleur)` | remplit tout |
| `rect(x, y, largeur, hauteur, couleur)` | un rectangle, dont `(x, y)` est le coin en haut à gauche |
| `roundRect(x, y, largeur, hauteur, rayon, couleur)` | de même, avec des coins ronds |
| `circle(x, y, rayon, couleur)` | un cercle, dont `(x, y)` est le centre |
| `ellipse(x, y, rayonX, rayonY, couleur)` | une ellipse, de même |
| `line(x1, y1, x2, y2, épaisseur, couleur)` | un trait, aux bouts ronds s'il est penché |
| `polygon([x1, y1, x2, y2, x3, y3], couleur)` | la forme qui passe par ces points |
| `point(x, y, couleur)` | un seul pixel |
| `text(x, y, texte, taille, couleur)` | un texte, d'une ou de plusieurs lignes ; `textWidth(texte, taille)` en donne la largeur, et `textHeight(taille)` la hauteur d'une ligne |
| `image(image, x, y)` | une image ; voir plus bas |

- `(0, 0)` est en haut à gauche, et `y` augmente vers le bas.
- **Une épaisseur avant la couleur** ne dessine que le tour : `rect(20, 20, 100, 60, 4, Color.Blue)`, `circle(x, y, 30, 5, Color.Red)`, et de même pour
  `polygon`. Le tour d'un rectangle ou d'un cercle reste à l'intérieur de ses bords ; celui d'un polygone est à cheval dessus.
- Les bords sont adoucis. Ce qui dépasse de la fenêtre est ignoré.
- **Couleurs** : `Black`, `White`, `Gray`, `LightGray`, `DarkGray`, `Red`, `DarkRed`, `Orange`, `Gold`, `Yellow`, `Beige`, `Brown`, `Green`, `LightGreen`,
  `DarkGreen`, `Cyan`, `LightBlue`, `Blue`, `DarkBlue`, `Purple`, `Magenta` et `Pink`, après `Color.`. `rgb(120, 190, 255)` fait les autres, et
  `rgb(0, 0, 0, 128)` une couleur à moitié transparente. Un nombre hors de 0 à 255 est ramené au plus proche.
- La police est celle du système, DejaVu Sans si elle est là. `w.font = "titre.ttf"` en choisit une autre. Un signe que la police n'a pas est cherché
  dans quelques autres.

### Clavier et souris

| Question | Réponse |
|---|---|
| `w.isDown(Key.Right)` | la touche est enfoncée en ce moment |
| `w.wasPressed(Key.Space)` | elle vient de s'enfoncer ; vrai pour une seule image |
| `w.wasTyped(Key.Down)` | de même, puis encore vrai de temps en temps si on la garde enfoncée : pour avancer dans une liste |
| `w.typed` | le texte tapé depuis l'image d'avant, accents compris : `nom += w.typed` |
| `w.mouseX`, `w.mouseY` | la place de la souris ; quand un bouton vient d'être enfoncé ou relâché, l'endroit exact où il l'a été, même si elle a bougé depuis |
| `w.isMouseDown()`, `w.wasClicked()`, `w.wasReleased()` | le bouton gauche ; `w.wasClicked(MouseButton.Right)` pour un autre |
| `w.wheel` | les crans de la molette, positifs vers le haut |
| `w.elapsed` | les secondes passées depuis l'image d'avant, 0.1 au plus |

- Les touches : `Key.A` à `Key.Z`, `Digit0` à `Digit9`, `Left`, `Right`, `Up`, `Down`, `Space`, `Enter`, `Escape`, `Tab`, `Backspace`, `Delete`, `Insert`, `Home`, `End`,
  `PageUp`, `PageDown`, `Shift`, `Control`, `Alt` et `F1` à `F12`. Une lettre est celle que montre la touche : `Key.Z` est bien « Z » sur un clavier français.
- Multiplier une vitesse par `elapsed` donne le même mouvement sur un ordinateur lent. La limite de 0.1 évite un bond après une pause.
- Deux clics à deux endroits, même dans le temps d'une seule image, en prennent deux : `mouseX` et `mouseY` valent toujours pour le bouton que l'on vient de voir.
- L'utilisateur peut agrandir la fenêtre : le dessin s'agrandit avec elle, entre deux bandes noires si les proportions changent. Les coordonnées, `width`
  et `height` restent les mêmes. `w.isFullScreen = true` prend tout l'écran, et `w.title = "..."` change le titre.

Un jeu se redessine 60 fois par seconde. Une application où rien ne bouge tout seul peut dormir entre deux gestes, et ne presque rien demander au
processeur :

<!-- avec: method dessine(w: Window) { } -->
<!-- avec: let w = Window("Essai", 400, 300); -->
```gallop
while (w.isOpen()) {
    dessine(w);
    w.show();
    w.waitForInput(0.4);    // jusqu'au prochain geste, au plus 0,4 seconde
}
```

`waitForInput` revient aussitôt pendant les trois images qui suivent un geste, car un clic change souvent l'image d'après.

### Boutons et champs

<!-- avec: let w = Window("Essai", 400, 300); -->
<!-- avec: var nom = ""; -->
```gallop
if (w.button(20, 20, "Valider")) { println("Bonjour ${nom}"); }
nom = w.field(20, 60, 200, nom);
```

À écrire à chaque image, comme le reste du dessin. `button` est vrai quand un clic vient de s'y terminer ; `button(x, y, largeur, hauteur, texte)` choisit sa
taille, et un texte trop large s'y écrit plus petit. `field` donne le nouveau contenu du champ : un clic le choisit, Tab passe au suivant, Maj+Tab revient au précédent. Deux champs ne peuvent pas être
au même endroit : c'est leur place qui les distingue. `w.focusField(x, y)` choisit celui de cette place, par exemple à l'ouverture d'une boîte de dialogue,
et `w.isTyping()` dit si un champ reçoit ce que l'on tape : une touche ne doit alors rien commander d'autre. Un champ que l'on ne dessine plus ne
reçoit plus rien.

Le texte d'un champ se sélectionne et se corrige comme ailleurs :

| Geste | Effet |
|---|---|
| glisser la souris, Maj+clic, Maj+← → Début Fin | sélectionne |
| double clic, triple clic, Ctrl+A | sélectionne un mot, ou tout |
| Ctrl+C, Ctrl+X, Ctrl+V | copie, coupe, colle |
| Ctrl+← →, Ctrl+Retour arrière, Ctrl+Suppr | avance ou efface d'un mot |

Ce que l'on tape remplace la sélection.

### Choisir un fichier

<!-- avec: let w = Window("Essai", 400, 300); -->
<!-- avec: var dessin = loadImage("dessin.png"); -->
<!-- avec: let feuille = Canvas(400, 300); -->
```gallop
if (w.button(20, 20, "Ouvrir") && let chemin = w.chooseFile(["png", "jpg"])) { dessin = loadImage(chemin); }
if (w.button(120, 20, "Enregistrer") && let chemin = w.chooseNewFile("dessin.png")) { feuille.save(chemin); }
```

| Méthode | Ce qu'elle demande |
|---|---|
| `w.chooseFile()`, `w.chooseFile(["png", "jpg"])` | un fichier qui existe ; ici, seulement de ces genres |
| `w.chooseNewFile("dessin.png")` | où enregistrer, avec ce nom proposé ; le système demande lui-même s'il faut remplacer un fichier |
| `w.chooseFolder()` | un dossier |

- C'est la boîte de dialogue du système, avec ses dossiers habituels. Le programme attend la réponse, et la fenêtre reste dessinée.
- Le résultat est le chemin choisi, ou `null` si l'utilisateur renonce. Si la boîte ne peut pas s'ouvrir, une `MediaError` dit pourquoi.

Pour davantage (onglets, listes qui défilent, cases à cocher, pastilles), voir la bibliothèque [elements](https://gallop-packages.darklash.fr/elements) : `gallop add elements`. Pour des courbes et des
barres avec leurs axes, voir [charts](https://gallop-packages.darklash.fr/charts).

### Images

<!-- avec: let w = Window("Essai", 400, 300); -->
<!-- avec: let planche = loadImage("planche.png"); -->
```gallop
let chat = loadImage("chat.png");
w.image(chat, 100, 50);                 // à sa taille
w.image(chat, 100, 50, 64, 64);         // à cette taille
w.image(chat, 100, 50, 64, 64, 45);     // tournée de 45 degrés autour de son centre, dans le sens d'une montre
let case = planche.part(32, 0, 32, 32); // un morceau, dans une nouvelle image
```

`chat.width` et `chat.height` donnent sa taille, et `chat.colorAt(x, y)` la couleur d'un pixel. `chat.isSmooth = false` garde des pixels carrés quand on l'agrandit,
pour un jeu à l'ancienne. Une image se lit une fois, avant la boucle, et non à chaque tour.

`loadImage("photo.jpg", 400, 300)` la réduit pour qu'elle tienne dans cette place, sans la déformer ni jamais l'agrandir. Une photo de douze millions de pixels
prend alors un demi-Mo de mémoire au lieu de cinquante. Une photo prise debout est redressée d'abord.

**Tous les pixels à la fois.** `chat.pixels()` les donne dans un tableau, ligne après ligne, et `setPixels` les remplace tous. Chacun est un nombre, `0xFFE62937` : son opacité,
puis son rouge, son vert et son bleu, deux chiffres chacun. `FF` au début veut dire opaque ; sans lui, le pixel est invisible.

```gallop
let c = Canvas(256, 100);
c.setPixels((0..<256 * 100).map(i => 0xFF000000 | i % 256));    // du noir au bleu, de gauche à droite
c.save("degrade.png");
```

- C'est pour une image calculée point par point : une fenêtre de 1280 × 720 se remplit en un peu plus d'une milliseconde, et dix fois moins vite avec `point`.
- Il faut exactement un nombre par pixel, `largeur * hauteur`, ou `setPixels` lance une `MediaError` qui donne les deux comptes.
- `w.setPixels(tous, 1920, 1080)` donne une image d'une autre taille, étirée pour tout remplir. Dans une fenêtre agrandie ou sur un écran très fin, `w.realWidth()` et
  `w.realHeight()` disent combien de vrais pixels elle occupe : une image de cette taille-là est la plus nette.

### Dessiner sans fenêtre

```gallop
let c = Canvas(400, 300);               // transparent au départ
c.circle(200, 150, 80, Color.Orange);
c.save("dessin.png");
```

Un `Canvas` a toutes les méthodes de dessin, et marche sans écran. C'est aussi une image : `w.image(c, 0, 0)` le montre dans une fenêtre, ce qui évite de
refaire à chaque tour un décor compliqué. Une fenêtre est elle-même un `Canvas` : `w.save("capture.png")` en garde une copie.

Exemple : [diagramme.gp](../examples/diagramme.gp).

### Sons

`let pan = loadSound("pan.wav");`, puis `pan.play()` sans attendre la fin, `pan.loop()` pour le répéter, `pan.stop()`, `pan.isPlaying()`, et `pan.volume = 0.5` pour les
prochaines fois. Le même son peut se superposer à lui-même. Un programme sans fenêtre attend la fin avec `pan.wait()`. Seuls les fichiers `.wav` se
lisent. Sans haut-parleur, le programme continue en silence, et le dit une fois dans la sortie d'erreur.

### Ce qu'il faut sur l'ordinateur

Une image, un son ou une police illisible lance une `MediaError`, dont `message` donne la raison. De même s'il manque une bibliothèque, avec la commande qui
l'installe :

| Pour | Il faut |
|---|---|
| une fenêtre ou un son | SDL3 |
| lire ou écrire un `.png` | libpng |
| lire un `.jpg` ou un autre format | gdk-pixbuf |
| écrire du texte | une police `.ttf` |

Un ordinateur sous Linux avec un bureau récent a en général tout cela, et [un programme pour Windows](#pour-windows) n'a besoin de rien. Rien n'est demandé pour compiler, ni aux programmes qui ne s'en servent pas.

Tout est dessiné par le processeur, sans la carte graphique. C'est assez pour un jeu en deux dimensions : sur l'ordinateur de l'auteur, un cercle de
20 pixels de rayon prend 6 millionièmes de seconde, et une photo tournée qui remplit une fenêtre de 1280 par 720, 17 millièmes, soit une image entière. Il
n'y a pas de 3D.

## Tâches

<!-- avec: method(int) compte(fichier: string) { return 0; } -->
```gallop
let t = start(() => compte("gros.txt"));    // se met au travail à côté
println("Je continue pendant ce temps...");
println("${t.wait()} mots");                // attend la réponse
```

`start` lance une fonction pendant que le programme continue, sur un autre processeur s'il y en a un de libre. Elle renvoie une `Task<int>`
si la fonction renvoie un `int`, et une `Task` si elle ne renvoie rien. Ces noms sont toujours disponibles, sans `import`.

| Écriture | Effet |
|---|---|
| `t.wait()` | attend la fin, et donne ce que la tâche a renvoyé ; si une erreur l'a arrêtée, cette erreur sort d'ici |
| `t.wait(2)` | attend au plus 2 secondes ; `null` si elle n'est pas finie, ou `false` pour une tâche qui ne renvoie rien |
| `t.isDone()` | répond tout de suite |
| `t.cancel()` | lui demande de s'arrêter |
| `isCancelled()` | dans la tâche : le lui a-t-on demandé ? |

- Le programme attend la fin de ses tâches avant de se terminer. `exit(0)` ne les attend pas.
- Une erreur que personne n'attend ne passe pas inaperçue : elle arrête le programme, comme une erreur que rien n'attrape. Une faute, comme un indice
  hors limites, l'arrête aussitôt.
- On peut lancer des milliers de tâches : 32 au plus travaillent à la fois (4 par processeur s'il y en a plus de 8), et les autres prennent leur tour. Celles qui dorment
  ou attendent ne comptent pas.
- Lancer une tâche et l'attendre prend une quinzaine de millionièmes de seconde : cela ne vaut pas la peine pour un petit calcul.

### Une tâche travaille sur une copie

```gallop
let noms = ["Zoé"];
start(() => { noms.push("Léa"); println(noms); }).wait();   // ["Zoé", "Léa"]
println(noms);                                              // ["Zoé"]
```

La tâche reçoit une copie de tout ce que sa fonction utilise : les variables, les objets et tout ce qu'ils contiennent, `this`, les champs
`static`. Deux tâches ne changent donc jamais la même chose en même temps, et il n'y a rien à verrouiller. Ce que `wait()` donne n'est pas
recopié, sauf si plusieurs parties du programme gardent la même `Task`.

Changer une variable extérieure est refusé, puisque ce changement serait perdu :

```gallop
var total = 0;
start(() => { total++; });      // erreur : Ce changement serait perdu. Pourquoi : une tâche n'a qu'une copie de « total »
```

De même pour une struct, un tableau de taille fixe, un champ de `this` ou un champ `static`. Il vaut mieux renvoyer le résultat, ou l'envoyer dans un canal.

- Un objet recopié a aussi son destructeur, appelé quand la copie disparaît.
- Un objet que l'on se partage deux fois reste un seul objet dans la copie, et une référence `weak` y désigne la copie.
- Une fenêtre et un objet venu d'une bibliothèque en C ne se recopient pas : la tâche ne peut pas s'en servir, mais peut en créer. Une connexion, un
  son et un canal servent au contraire à toutes les tâches qui les reçoivent, et une image se recopie.
- Recopier prend du temps : 60 millionièmes de seconde pour mille textes, et cent fois moins pour mille `int`.

### Se parler : les canaux

```gallop
let lignes = Channel<string>();
start(() => {
    for (let l in readLines("gros.txt") ?? []) { lignes.send(l); }
    lignes.close();
});
for (let l in lignes) { println(l); }       // s'arrête quand le canal est fermé et vide
```

| Écriture | Effet |
|---|---|
| `lignes.send(x)` | envoie une copie de `x` ; `false` si le canal est fermé |
| `lignes.receive()` | attend le prochain message ; `null` si le canal est fermé et vide |
| `lignes.receive(0.5)` | de même, en attendant au plus une demi-seconde |
| `lignes.close()` | plus rien ne sera envoyé ; les messages déjà envoyés arrivent encore |
| `lignes.isDone()` | tout de suite : `true` si plus aucun message ne viendra |
| `Channel<string>(100)` | un canal qui garde au plus 100 messages : quand il est plein, `send` attend |

Plusieurs tâches peuvent envoyer dans le même canal, et plusieurs y recevoir : chaque message n'arrive qu'à une seule. Un canal peut lui-même voyager dans un
message, pour indiquer où répondre.

`isDone()` sert à un programme qui ne peut pas attendre, comme une fenêtre qui se redessine : à chaque image, il prend ce qui est arrivé avec `receive(0)`, et demande si c'est
fini. Ça l'est quand le canal est vide, et qu'il est fermé ou que plus aucune autre tâche ne le connaît. Une tâche arrêtée en route, ou avant d'avoir commencé, n'a donc pas besoin de
le fermer.

<!-- avec: let w = Window("Essai", 400, 300); -->
<!-- avec: let photos = Channel<string>(); -->
<!-- avec: let trouvees: string[] = []; -->
```gallop
while (w.isOpen()) {
    while (let p = photos.receive(0)) { trouvees.push(p); }
    w.clear(Color.White);
    if (!photos.isDone()) { w.text(20, 20, "${trouvees.length} photos...", 24, Color.Black); }
    w.show();
}
```

Si plus aucune tâche ne peut avancer, le programme s'arrête et dit pourquoi, au lieu d'attendre toujours :

```text
╭─ Erreur ── mots.gp:8:19
│
│  for (let m in mots) { println(m); }
│                ^^^^
│  Le programme est bloqué : ce message n'arrivera jamais.
│
├─ Pourquoi : plus personne ne peut l'envoyer.
╰─ Solution : quand il n'y a plus rien à envoyer, ferme le canal avec
   « close() ».
```

### Tout un tableau à la fois

<!-- avec: method(int) reduis(p: string) { return p.length; } -->
<!-- avec: let photos = ["a.jpg"]; -->
```gallop
let petites = photos.parallelMap(p => reduis(p));
```

Comme `map`, en se servant de tous les processeurs. Le résultat garde l'ordre du tableau. Si plusieurs éléments lancent une erreur, c'est celle du premier d'entre eux qui
sort, comme avec `map`. Chaque élément est recopié, et avec `seedRandom` les tirages ne dépendent pas du nombre de processeurs.

### Arrêter une tâche

<!-- avec: method surveille() { } -->
```gallop
let t = start(() => { while (!isCancelled()) { surveille(); sleep(1); } });
// plus tard
t.cancel();
```

`cancel` ne coupe jamais un calcul en plein milieu. La tâche s'arrête à sa prochaine attente (`sleep`, `wait`, `receive`, `send` sur un canal plein, ou le réseau), ou
d'elle-même en regardant `isCancelled()`. Elle quitte alors tout ce qu'elle faisait : ses blocs `finally` et ses destructeurs passent, mais aucun `catch`
n'attrape cet arrêt. `wait()` lance ensuite une `TaskCancelled { }`. Si la tâche finit d'elle-même après avoir vu `isCancelled()`, `wait()` donne au contraire ce qu'elle a
renvoyé : le calcul fait jusque-là, par exemple.

- `readLine()` et `runProgram` ne s'interrompent pas : la tâche s'arrête juste après.
- Les tâches qu'elle avait lancées continuent, sauf celles d'un `parallelMap`.

Exemples : [fractale.gp](../examples/fractale.gp), qui compare le temps d'un et de tous les processeurs, et [cherche.gp](../examples/cherche.gp), qui cherche un
mot dans tous les fichiers d'un dossier.

## Erreurs, réglages et autres programmes

```gallop
method(int) main() {
    let editor = getEnv("EDITOR") ?? "nano";
    let code = runProgram(editor, ["mes notes.txt"]);
    if (code == null) {
        eprintln("${editor} est introuvable");
        return 1;
    }
    return code;
}
```

| Opération | Résultat |
|---|---|
| `eprintln(valeur)`, `eprintf(valeur)` | comme `println` et `printf`, sur la sortie d'erreur |
| `isTerminal()` | `bool` ; vrai si `println` écrit sur un écran, et non dans un fichier ou un autre programme : c'est là que des couleurs ont un sens |
| `exit(code)` | arrête aussitôt le programme avec ce code de fin |
| `getEnv(nom)` | `string?`, un réglage du système (variable d'environnement) ; `null` s'il n'existe pas |
| `runProgram(programme, arguments)` | `int?`, le code de fin ; `null` si le programme n'a pas pu être lancé |
| `open(cible)` | `bool` ; ouvre un fichier, un dossier ou une adresse web comme le ferait un double-clic ; `false` si rien n'a pu l'ouvrir |

- `gallop run x.gp > copie.txt` met dans le fichier ce qu'écrit `println`, et laisse à l'écran ce qu'écrit
  `eprintln`. Quand tout va à l'écran, l'ordre du programme est respecté.
- `exit` marche depuis n'importe quelle méthode. 0 veut dire que tout va bien. Comme pour `main`, le système ne garde qu'un
  nombre de 0 à 255 : `exit(256)` devient 0.
- `exit` ne lance pas les destructeurs, comme un arrêt sur une erreur. Ce qui est déjà affiché n'est pas perdu.
- Rien ne s'exécute après `exit`, et Gallop en tient compte : après `if (texte == null) { exit(2); }`, `texte` n'est plus `null`,
  et une méthode qui finit par `exit` n'a pas besoin de `return`. Le code écrit juste après donne un avertissement. De même, après
  `let texte = readFile(chemin) ?? exit(2);`, `texte` est un `string`.
- Dans un test, `exit` fait échouer ce test, même avec 0. Les autres se lancent quand même.
- `runProgram` attend la fin de l'autre programme. Celui-ci affiche et lit directement dans le terminal : son
  texte n'est pas récupéré.
- Chaque argument est transmis tel quel, même s'il contient des espaces, des `*` ou des `;`. Pour écrire une
  ligne comme dans un terminal : `runProgram("sh", ["-c", "ls *.gp | wc -l"])`.
- Un nom sans `/` est cherché dans les dossiers de `PATH`, comme dans un terminal.
- `open` choisit le programme habituel de l'ordinateur : le navigateur pour `http://` et `https://`, la messagerie pour `mailto:`, le gestionnaire de fichiers pour un dossier. Tout
  autre texte est un chemin, et `open` répond `false` s'il n'existe pas : un texte venu d'ailleurs ne peut donc pas lancer autre chose qu'un fichier qui est là. Mais ouvrir un
  programme, sous Windows, le lance.
- `open` n'attend pas que l'on referme ce qu'il a ouvert. Sous Linux, il confie la demande à `xdg-open`, que les bureaux fournissent ; sans bureau, il répond `false`.
- Un programme arrêté brusquement donne 128 + le numéro du signal : 139 pour un accès interdit à la mémoire.
- Pendant l'attente, Ctrl-C arrête l'autre programme mais pas celui-ci, qui peut ainsi finir son travail, par
  exemple effacer ses fichiers provisoires.

## Calcul

```gallop
struct Point {
    x: double;
    y: double;
    method(double) norm() { return sqrt(x * x + y * y); }
}

method report(marks: int[], life: int) {
    println(max(0, life - 10));                 // jamais en dessous de 0
    println(round(marks.sum() / double(marks.length)));
    println("${marks.min() ?? 0} à ${marks.max() ?? 0}");
    println(10 * cos(60 * PI / 180));           // 60 degrés : les angles sont en radians
    println(1000 * pow(1.05, 10));              // 1000 euros à 5 % pendant 10 ans
}
```

| Fonction | Résultat |
|---|---|
| `abs(x)`, `min(a, b)`, `max(a, b)` | valeur absolue, plus petit, plus grand ; du même type que ce qu'on leur donne |
| `round(x)`, `floor(x)`, `ceil(x)` | `int` : le plus proche, celui d'en dessous, celui d'au-dessus |
| `pow(x, n)` | puissance : `int` pour deux `int`, sinon `double` |
| `sqrt(x)`, `exp(x)`, `log(x)`, `log10(x)` | `double` ; `log` est le logarithme naturel |
| `sin(x)`, `cos(x)`, `tan(x)`, `asin(x)`, `acos(x)`, `atan(x)`, `atan2(y, x)` | `double`, en radians |
| `PI` | 3.141592653589793 ; s'emploie aussi dans une [constante](#constantes) |

- À égale distance de deux entiers, `round` s'éloigne de zéro : `round(2.5)` donne 3 et `round(-2.5)` donne -3. Un résultat trop
  grand pour un `int` devient le plus grand `int`, et `nan` devient 0, comme avec `int(x)`.
- Arrondir un `int` est une erreur : c'est presque toujours une division dont la virgule est déjà perdue, comme `round(7 / 2)`.
  Il faut écrire `round(7 / 2.0)`.
- `pow` de deux `int` s'arrête comme une multiplication si le résultat est [trop grand](#un-nombre-trop-grand). Un exposant négatif n'y a pas de sens : c'est une erreur de compilation
  s'il est connu, sinon il arrête le programme. `pow(2.0, -1)` donne 0.5.
- Un calcul impossible donne `nan`, comme `sqrt(-1.0)`, ou un infini, comme `log(0)`. `min` et `max` donnent `nan` dès qu'il y en a
  un, dans n'importe quel ordre.
- `sum` d'un tableau vide donne 0. Pour des objets ou des struct : `players.map(p => p.score).max()`.
- Tous ces noms restent libres. Si un fichier a sa propre méthode `max` ou `log`, écrite chez lui ou importée, c'est toujours elle
  qu'il appelle, même avec d'autres arguments. Une variable ne cache la fonction que si elle contient elle-même une fonction :
  `let max = max(a, b);` est permis.
- Dans une classe, sa propre méthode passe devant celle de Gallop si on lui donne le même nombre d'arguments. Avec `method(int) min() { ... }`, `min()` est la sienne, et `min(a, b)` reste celle
  de Gallop. De même, une classe qui a sa méthode `start()` lance encore une tâche par `start(() => ...)`. La règle est la même pour [celles du projet](#surcharge).
- `sin`, `cos`, `tan`, `atan2`, `exp`, `log` et `pow` donnent le `double` le plus proche de la vraie valeur ; une fois sur dix mille environ, celui [juste à côté](#sinus-logarithmes-et-nombres-en-texte).
- Une constante ne peut pas appeler ces fonctions, car sa valeur est calculée avant le lancement.
- Une fonction de calcul ne se range pas dans une variable : `t.map(x => sqrt(x))`, et non `t.map(sqrt)`.

## Calcul sur les bits

```gallop
let LIRE = 0b001;
let ECRIRE = 0b010;
let LANCER = 1 << 2;

method main() {
    var droits = LIRE | ECRIRE;
    droits &= ~ECRIRE;                          // tout sauf lui
    if (droits & LIRE != 0) { println("lecture permise"); }

    let couleur = 0x0A80FF;
    println(couleur >> 16 & 0xFF);              // 10, la part de rouge
    println("#${couleur.toHex(6)}");            // #0a80ff
}
```

| On écrit | Résultat, entre deux `int` |
|---|---|
| `a & b`, `a \| b`, `a ^ b` | les bits qui valent 1 dans les deux, dans l'un au moins, dans un seul |
| `~a` | tous les bits inversés : `~a` vaut `-a - 1` |
| `a << n` | décalé de `n` bits vers la gauche, soit `a` multiplié par 2, `n` fois |
| `a >> n` | vers la droite ; le signe reste : `-8 >> 1` vaut -4 |
| `a >>> n` | vers la droite, avec des 0 à gauche, même pour un nombre négatif |
| `n.toBinary()`, `n.toHex()` | un texte en base 2 ou 16 ; `n.toHex(6)` a au moins 6 chiffres, complétés par des 0 |
| `n.countBits()` | combien de bits valent 1 |
| `n.lowestBit()` | la place du premier qui vaut 1, en partant de la droite et de 0 ; `int?`, null pour 0 |

- **Ils se calculent avant les comparaisons**, contrairement au C : `n & 1 == 0` se lit `(n & 1) == 0`. Du premier calculé au dernier : `~ ! -`, puis `* / %`,
  `+ -`, `<< >> >>>`, `&`, `^`, `|`, `??`, les comparaisons, `&&`, et `||`. `1 << n + 1` se lit donc `1 << (n + 1)`.
- `a > 0 & b > 0` se lit alors `a > (0 & b) > 0`, et c'est une erreur, qui dit d'écrire `&&`.
- `&`, `|` et `^` valent aussi entre deux `bool`. Les deux côtés sont toujours calculés, alors que `&&` et `||` s'arrêtent dès que la réponse est connue. `a ^ b` est vrai
  si un seul des deux l'est.
- Chacun change une variable sur place : `|=`, `&=`, `^=`, `<<=`, `>>=`, `>>>=`.
- Décaler de 64 bits ou plus fait sortir tous les bits : `1 << 64` vaut 0. Décaler d'un nombre négatif est une erreur de compilation s'il est connu, sinon il arrête le
  programme avec sa position.
- Un `int` a toujours 64 bits : `(-1).toHex()` donne seize `f`. Les chiffres au-delà de 9 sont en minuscules ; `toUpper()` les met en majuscules.
- Dans l'autre sens, `"ff".toInt(16)` vaut 255, et `"1010".toInt(2)` vaut 10. La base va de 2 à 36, et les majuscules sont permises, mais pas le `0x` du début. En base 2 et 16,
  les 64 bits d'un nombre négatif se relisent aussi : `n.toHex().toInt(16)` redonne toujours `n`.
- Une constante peut contenir ces calculs, mais pas ces méthodes, comme pour toutes les autres.
- Un `double` et un `char` n'ont pas de bits à montrer : `int(x)` en donne un nombre. Un `int` n'est pas une condition : `if (droits & LIRE)` est refusé, avec
  `!= 0` proposé.
- `Pile<Pile<int>>` se lit toujours comme deux types qui se ferment. Deux `>` séparés par une espace ne font pas un `>>`.

[pixels.gp](../examples/pixels.gp) range un dessin entier dans un seul nombre.

## Hasard

```gallop
class Player {
    let name: string;
    let strength: int = random(10..20);     // chaque joueur tire la sienne
}

method draw(players: Player[]) {
    let dice = random(1..6);                // 1, 2, 3, 4, 5 ou 6
    let letter = random('a'..'z');
    let tens = random(0..100 by 10);        // 0, 10, 20... ou 100
    if (random() < 0.25) { println("une chance sur quatre"); }
    let height = 1.5 + random() * 0.4;      // entre 1.5 et 1.9
    players.shuffle();
    println("${players.pick().name} commence avec un ${dice}");
}
```

- `random(...)` accepte les mêmes suites qu'un `for`, `by` compris, et donne un `int` ou un `char`. Tous les éléments ont la
  même chance. Une suite vide est une erreur de compilation si ses bornes sont connues, sinon elle arrête le programme.
- `random()` donne un `double`. Une suite de nombres à virgule n'existe pas : `début + random() * (fin - début)`.
- `[random(1..6); 5]` lance cinq dés, car la valeur est recalculée pour chaque case.
- `shuffle` et `pick` conviennent aussi à un tableau de taille fixe, que `shuffle` modifie comme `sort`.
- Après `seedRandom(n)`, les tirages, les mélanges et les choix sont toujours les mêmes pour un même `n`, sur tous les
  ordinateurs. L'appel vaut pour tout le programme, et peut se répéter pour repartir du même point.
- Sans `seedRandom`, c'est le système qui donne le départ. Une constante et un `static var` ne se tirent pas au hasard, car
  leur valeur est calculée avant le lancement.
- Le générateur est xoshiro256++ : rapide et bien réparti, mais il ne convient ni aux mots de passe ni aux clés secrètes, car
  ses tirages permettent de deviner les suivants. Pour cela, il y a [randomKey](#clés-et-empreintes).

## Clés et empreintes

```gallop
let cle = randomKey();                                      // 43 lettres et chiffres
println(cle.length);
println(sha256("bonjour").substring(0, 12));                // le début de son empreinte
println(sha256("bonjour!").substring(0, 12));
```

```text
43
2cb4b1431b84
594823a11143
```

- `randomKey()` tire une clé que personne ne peut deviner : un mot de passe pour un programme, le lien secret d'une page. Le système fournit le hasard, et `seedRandom`
  n'y change rien.
- `sha256(octets)`, ou `sha256(texte)`, donne l'empreinte SHA-256 d'un contenu, en 64 chiffres hexadécimaux. Un seul octet changé la change toute : elle dit si un fichier
  téléchargé est bien celui que l'on attend, ou si deux fichiers sont pareils.
- Pour garder la clé d'un visiteur, ne rangez que `sha256(cle)` : celui qui lirait le fichier ne pourrait pas s'en servir. C'est sûr pour une clé de `randomKey`, mais pas pour un
  mot de passe choisi par quelqu'un, qui se retrouve en essayant les plus courants.
- Ces deux noms sont libres : un programme qui a déjà une méthode `sha256` garde la sienne.
- `random` et `seedRandom` sont des [noms déjà pris](#les-noms-déjà-pris).

## Temps

```gallop
method compte() {
    for (let i in 3..1 by -1) {
        printf("${i}... ");
        sleep(1);                               // une seconde
    }
    println("Partez !");

    let start = clock();
    sleep(0.05);
    println(clock() - start >= 0.05);           // true

    let t = now();                              // DateTime
    println(t);                                 // 2026-12-23 20:05:41
    println("Il est ${t.hour} h ${t.minute}");
    if (t.weekday >= 6) { println("Bon week-end"); }
}
```

- `sleep` attend au moins la durée demandée, un nombre entier ou à virgule de secondes. Une durée nulle, négative ou `nan`
  n'attend pas. Ce qui est déjà affiché se voit pendant la pause, même sans retour à la ligne.
- `clock` donne un `double`, précis au millionième de seconde ou mieux. Il ne dépend pas de l'heure de l'ordinateur, et son
  point de départ est quelconque.
- `now` donne la date et l'heure de l'ordinateur, dans son fuseau horaire, à la seconde près. `month` va de 1 à 12, `weekday`
  de 1, lundi, à 7, dimanche.
- `DateTime` est une struct comme les autres : elle se copie, se compare avec `==` et peut servir de clé. Elle se crée aussi
  à la main, avec tous ses champs ; rien ne vérifie alors que cette date existe, ni que `weekday` correspond. Mieux vaut
  [`date(...)`](#calculer-avec-des-dates).
- `sleep`, `clock` et `now` sont des [noms déjà pris](#les-noms-déjà-pris) : une méthode écrite en dehors d'un type et une constante ne peuvent pas les porter.
- `DateTime` reste libre : si un programme donne ce nom à l'un de ses types, c'est le sien qui compte, et `now()` donne
  toujours celui du langage.

### Calculer avec des dates

```gallop
struct Meeting {
    name: string;
    at: DateTime;
}

method agenda(meetings: Meeting[]) {
    let christmas = date(2026, 12, 25);
    if (now() < christmas) { println("${now().daysUntil(christmas)} jours à attendre"); }

    let start = date(2026, 1, 31, 14, 30);      // 14 h 30
    println(start.addDays(10));                 // 2026-02-10 14:30:00
    println(start.addMonths(1));                // 2026-02-28 14:30:00
    println(start.addHours(-15));               // 2026-01-30 23:30:00

    meetings.sortBy(m => m.at);                 // du plus ancien au plus récent
    let typed = readLine("Quand ? ")?.toDate();
    if (typed == null) { println("Écrivez la date comme 2026-12-25"); }
}
```

- `date` attend une année, un mois et un jour, et au besoin une heure et des minutes, puis des secondes. L'année va de 1 à 9999.
  Une date impossible, comme `date(2026, 2, 30)`, est une erreur de compilation si elle est connue, sinon elle arrête le programme.
- `toDate` lit ce que `println` affiche : `2026-12-25 20:05:41`, avec ou sans les secondes, avec ou sans l'heure. Tout le texte
  doit convenir, sans espace autour.
- `addDays` et les autres ne changent pas la date, elles en donnent une nouvelle : `t = t.addDays(1);`. Écrire `t.addDays(1);` tout
  seul est une erreur. Un nombre négatif recule.
- `addMonths` et `addYears` gardent le même jour, ou prennent le dernier du mois s'il est trop court : un mois après le 31 janvier,
  c'est le 28 ou le 29 février.
- `daysUntil` compte les nuits entre les deux jours, sans regarder l'heure : du 24 décembre à 23 h au 25 à 1 h, il y a un jour.
- `<`, `<=`, `>` et `>=` ne regardent pas `weekday`, que `==` compare comme les autres champs.
- Les calculs suivent le calendrier actuel, même avant 1582, et ignorent les changements d'heure : la nuit où l'on avance d'une heure,
  `secondsUntil` compte une heure de trop.
- Comme les [fonctions de calcul](#calcul), le nom `date` reste libre pour une méthode, une variable ou un champ.

## Plusieurs fichiers

```gallop
// main.gp
import outils.texte;

method main() {
    println(encadre("Bonjour"));
}
```

<!-- fichier: outils/texte.gp -->
```gallop
// outils/texte.gp
method(string) encadre(texte: string) {
    return trait(texte.length) + texte + trait(texte.length);
}

private method(string) trait(longueur: int) {
    var t = "";
    for (var i = 0; i < longueur; i++) { t += '-'; }
    return t;
}
```

`gallop run main.gp` suffit : les fichiers importés sont trouvés et compilés avec lui.

- Les imports se placent au début du fichier. Un point sépare les dossiers.
- **Tous partent du dossier du fichier donné à gallop**, même ceux écrits dans un sous-dossier :
  `import outils.texte;` désigne le même fichier partout. Pour vérifier un programme, on donne donc à gallop
  son fichier principal. Dans un [projet](#projets-et-paquets), ils partent du dossier de `gallop.toml`.
- `private` se place devant `let`, `method`, `class`, `struct`, `enum`, `interface` ou `exception`. Dans un bloc [`extern`](#appeler-du-c), il se place devant chaque nom à cacher. À
  l'intérieur d'un type, il a un [autre effet](#membres-private).
- Deux fichiers peuvent s'importer l'un l'autre. L'ordre des imports ne change rien.
- Un nom déclaré dans deux fichiers visibles, dont le fichier courant, est refusé là où il est utilisé :
  aucun des deux ne l'emporte en silence. Il faut renommer, rendre l'un des deux `private`, ou [préciser](#deux-noms-identiques) : `texte.trait(3)`.
- Des méthodes de même nom mais de paramètres différents restent des surcharges, même dans deux fichiers.
- Une valeur dont le type n'est pas importé s'utilise normalement. Seul le nom du type demande l'import.
- Chaque fichier peut avoir son `main`, pour l'essayer seul. Seul compte celui du fichier donné à gallop, et
  aucun autre fichier ne peut l'appeler.
- Un nom de fichier importé contient des lettres, des chiffres et `_`, sans commencer par un chiffre. Un
  mot-clé convient : `import match;`.

## Projets et paquets

Un projet est un dossier avec un `gallop.toml`. Un paquet est du code Gallop écrit par quelqu'un d'autre, que le projet réutilise.

```bash
gallop new mon-jeu                                   # gallop.toml, main.gp avec un premier test, .gitignore
cd mon-jeu
gallop add maths                                     # maths 1.0.0 ajouté : il vient du registre
gallop add https://github.com/zoe/couleurs           # couleurs 1.2.0 ajouté : il vient d'un dépôt git, et gallop prévient
gallop run
```

```toml
name = "mon-jeu"
version = "0.1.0"

[packages]
maths = "1.0.0"
couleurs = { git = "https://github.com/zoe/couleurs", version = "1.2.0" }
outils = { path = "../outils" }
```

<!-- extrait -->
```gallop
// main.gp
import couleurs;            // couleurs.gp, dans le paquet couleurs
import couleurs.palette;    // palette.gp, dans le même paquet
import outils;

method main() { println(degrade(10)); }
```

| Commande | Effet |
|---|---|
| `gallop new mon-jeu` | crée le dossier d'un projet |
| `gallop run [arguments]`, `gallop build` | sans fichier : `main.gp`, ou à défaut le fichier qui porte le nom du projet ; même depuis un sous-dossier |
| `gallop test`, `gallop check` | sans fichier : tous les fichiers `.gp` du projet |
| `gallop search [mot]` | montre les paquets du [registre](#le-registre), ou ceux dont le nom ou la description contient ce mot ; avec le nom d'un paquet, ses versions aussi |
| `gallop add elements [1.1.0]` | ajoute la version la plus récente d'un paquet du registre, ou celle-ci ; change aussi celle d'un paquet déjà là |
| `gallop add adresse [1.1.0]` | de même, pour n'importe quel dépôt git ; gallop [prévient](#ailleurs-que-dans-le-registre) que ce n'est pas sécurisé |
| `gallop add ../outils` | ajoute un dossier de cet ordinateur : on se sert toujours de ce qu'il contient |
| `gallop remove couleurs` | retire un paquet |
| `gallop update [couleurs]` | passe aux versions les plus récentes qui conviennent |
| `gallop packages` | télécharge ce qui manque, et montre la liste |
| `gallop login` | garde la clé qui permet de publier dans le registre |
| `gallop publish 1.2.0` | lance les tests, écrit la version dans `gallop.toml`, pose l'étiquette git `v1.2.0`, et envoie cette version au registre si vous en avez la clé |

Deux exemples vont ensemble : [examples/vingt-et-un](../examples/vingt-et-un/main.gp), un projet, et [examples/cartes](../examples/cartes/cartes.gp), le paquet
dont il se sert.

- **Dans un projet, les imports partent du dossier de `gallop.toml`**, quel que soit le fichier donné à gallop. Rien ne change pour un fichier qui n'est pas
  dans un projet.
- `import couleurs;` lit le fichier qui porte le nom du paquet. Un tiret devient `_` : le paquet `mon-outil` s'importe par `import mon_outil;`.
  Le mot à gauche du `=`, dans `gallop.toml`, est celui qui s'écrit après `import`. Pour un dépôt git ou un dossier, il peut être changé, si deux paquets s'appellent pareil ; pour
  le registre, c'est le nom du paquet.
- `private` vaut aussi pour un paquet : il ne montre que le reste.
- Un fichier du projet et un paquet du même nom sont refusés ; il faut renommer le fichier.
- Seuls les paquets de `gallop.toml` s'importent. Ceux dont ils ont besoin eux-mêmes sont téléchargés aussi, mais ne se voient pas, sauf ce qu'un paquet [choisit d'en montrer](#un-paquet-en-plusieurs-fichiers).
- `gallop run jeu.gp` lance ce fichier du projet ; `gallop run zoé` lance `main.gp` et lui donne « zoé ». Ce qui suit `--` va toujours au programme.
- `gallop test` ne lance pas les tests des paquets, et leurs avertissements ne s'affichent pas.
- L'éditeur se sert des paquets déjà téléchargés, sans jamais rien télécharger lui-même.

### Un paquet en plusieurs fichiers

Un gros paquet est rangé en plusieurs fichiers, et ceux qui s'en servent n'ont pas à le savoir. Son auteur écrit dans `gallop.toml` lesquels se donnent avec lui :

```toml
name = "moteur"
version = "1.0.0"
shows = ["scene", "outils.texte", "maths.space"]

[packages]
maths = "1.1.0"
```

`import moteur;` donne alors ce que déclarent `moteur.gp`, `scene.gp`, `outils/texte.gp`, et le fichier `space.gp` du paquet `maths`, que le programme n'a pas besoin de demander lui-même.

- Les noms s'écrivent comme après `import`. Celui d'un autre paquet, seul, le donne tout entier, avec ce qu'il montre lui-même.
- Le programme voit ces noms comme s'il avait importé chaque fichier : sans rien devant, ou avec le nom du paquet, `moteur.Objet`. `private` cache toujours ce qu'il cache.
- `import moteur.scene;` marche encore, pour ne prendre qu'un fichier.
- Le reste du paquet ne se voit pas, mais s'importe : `import moteur.reste;`.
- L'éditeur et les messages proposent `import moteur;`, et non chaque fichier.
- Un fichier qui n'existe pas est signalé dans `gallop.toml`, chez l'auteur du paquet.
- **Pourquoi pas dans le langage ?** Seuls les auteurs de paquets en ont besoin. Rien ne change dans la façon d'écrire un programme, ni dans ce que veut dire `import` entre deux fichiers d'un même projet.

Un éditeur ne propose alors, d'un paquet, que ce qu'il montre : ses autres fichiers s'importent toujours, mais leurs noms ne viennent plus se mêler aux vôtres.

Un paquet qui s'en sert demande un Gallop plus récent que la 0.3.0 : avant, `shows` n'est pas lu, et ses noms manquent.

### Deux noms identiques

Deux paquets peuvent déclarer le même nom, et l'on ne peut pas renommer ceux des autres. Le nom court suffit tant qu'il n'y a pas de doute ;
sinon, on met devant celui de l'import, comme le dit le message :

<!-- extrait -->
```gallop
import cartes;
import dessin;

method main() {
    let a = cartes.Point { x: 1, y: 2 };
    let b: dessin.Point = dessin.Point { x: 3, y: 4 };
    trace(b);                                           // un seul « trace » : rien à préciser
}
```

- C'est permis partout où un nom s'écrit : `cartes.trace(b)`, `cartes.TAILLE`, `cartes.Direction.Nord`, `extends cartes.Animal`, `cartes.Pile<int>`,
  `catch (e: cartes.Erreur)`, ou dans un `match`.
- De même pour les fichiers du projet : après `import outils.texte;`, `texte.trait(3)`. Si deux imports finissent par le même mot, on écrit le chemin
  entier : `outils.texte.trait(3)`. Après `import texte;`, « texte » est déjà un chemin entier : il désigne ce fichier, et aucun autre.
- Une variable, un champ ou un type qui s'appelle aussi `cartes` passe devant : `cartes.length` reste alors la longueur de ce tableau.
- Un nom du fichier courant ne se précise pas. S'il est aussi dans un import, il faut le renommer, ou le rendre `private` dans l'autre fichier.

### Versions

Toutes les versions d'un paquet restent dans le registre, et chacun choisit la sienne :

```bash
gallop search markdown          # ses versions : 1.0.2, 1.0.1
gallop add markdown             # la plus récente
gallop add markdown 1.0.1       # celle-là ; aussi pour revenir en arrière, si le projet a déjà markdown
gallop update markdown          # de nouveau la plus récente
```

- Une version a trois nombres : `1.2.0`, et l'étiquette `v1.2.0` dans un dépôt git. Le premier change quand les programmes doivent s'adapter, le deuxième pour une
  nouveauté, le troisième pour une correction. Un dépôt sans étiquette de ce genre ne s'ajoute pas encore.
- `maths = "1.2.0"`, ou `version = "1.2.0"`, veut dire « au moins celle-là, avec le même premier nombre ». Un programme ne contient qu'une version de chaque paquet : si le
  projet demande la 1.2.0 et un de ses paquets la 1.4.0, c'est la 1.4.0 qui sert. Si le premier nombre diffère, c'est une erreur, qui dit qui demande quoi.
- Une version plus récente n'arrive jamais toute seule : il faut `gallop update`. Il garde le même premier nombre, et signale s'il en existe un plus grand.
  Les paquets que demandent d'autres paquets restent à la version que ceux-ci demandent, ou à celle, plus récente, qui servait déjà.
- `gallop.lock`, écrit par gallop, retient la version exacte de chaque paquet, et de quoi la reconnaître : l'empreinte SHA-256 de son archive s'il vient du registre, son commit s'il
  vient d'un dépôt git. Il se garde dans git : tous ceux qui travaillent sur le projet ont ainsi les mêmes fichiers. Si une étiquette git a été déplacée depuis, gallop refuse le paquet,
  l'explique et donne la commande pour l'accepter. Une archive du registre dont l'empreinte a changé est toujours refusée : une version publiée n'y change jamais.
- Les paquets sont dans `packages/`, que git ignore. Ce dossier peut être effacé : `gallop run` le refait. Une fois qu'il est là, gallop n'a plus besoin du réseau.
- Un dossier de `packages/` que l'on a modifié n'est jamais effacé : gallop s'arrête et le dit.
- Plusieurs `gallop` peuvent préparer le même projet en même temps. Chacun télécharge de son côté, puis met le paquet en place d'un seul geste ; le premier suffit, et les autres jettent le leur.

### Les bibliothèques

Ce qui est utile à presque tous les programmes est dans le langage, sans `import` : textes, fichiers, dates, JSON, réseau, fenêtres. C'est la
[bibliothèque standard](library.md). Ses noms, comme `math`, `files` ou `window`, sont les chapitres de cette page ; ils ne s'écrivent pas dans un programme, et
`import math;` répond que c'est déjà là. Le reste est dans des paquets, que `gallop add` trouve par leur nom :

| Paquet | Ce qu'il apporte |
|---|---|
| [charts](https://gallop-packages.darklash.fr/charts) | courbes, barres, points et camemberts, dans une fenêtre ou une image : `chart.line("2026", values)`, `chart.save("annee.png", 900, 460)` |
| [commands](https://gallop-packages.darklash.fr/commands) | les commandes d'un programme, écrites une fois comme dans une aide : `app.command("ranger DOSSIER [--deplacer]", "range les photos", a => ...)` |
| [csv](https://gallop-packages.darklash.fr/csv) | lire et écrire les tableaux des tableurs et des banques : `parseCsv(text)`, `toCsv(rows, ';')` |
| [documents](https://gallop-packages.darklash.fr/documents) | garder le travail de quelqu'un sans jamais le perdre : une écriture coupée n'abîme rien, l'ancienne copie reste, un fichier illisible est mis de côté : `Document<Budget> { path: path }.save(budget)` |
| [elements](https://gallop-packages.darklash.fr/elements) | boutons, onglets, champs, listes et graphiques pour les fenêtres |
| [french](https://gallop-packages.darklash.fr/french) | nombres, montants, pluriels et dates en français : `euros(123450)`, `count(3, "photo")`, `jour.longDate()` |
| [markdown](https://gallop-packages.darklash.fr/markdown) | faire une page web d'un texte écrit comme sur GitHub : `toHtml(text)`, ou `parseMarkdown(text)` pour en voir les titres et les blocs |
| [maths](https://gallop-packages.darklash.fr/maths) | matrices, nombres complexes, polynômes, Fourier, équations et statistiques : `Matrix([[2, 1], [1, 3]]).solve([3, 5])`, `integral(x => sin(x), 0, PI)` |
| [native](https://gallop-packages.darklash.fr/native) | tout Vulkan, tout OpenGL et tout SDL3, sous leurs vrais noms : `import native.vulkan;`, puis `vkCreateInstance(...)` ; pour écrire un moteur de jeu ou se servir directement de la carte graphique ; Linux et Windows |
| [paths](https://gallop-packages.darklash.fr/paths) | nom, dossier et extension d'un fichier, et dossiers de l'utilisateur : `folderOf(path)`, `dataFolder("budget")` |
| [sqlite](https://gallop-packages.darklash.fr/sqlite) | garder des données dans une base, un seul fichier que l'on interroge : `db.query<Score>("select * from scores")` ; Linux seulement |
| [terminal](https://gallop-packages.darklash.fr/terminal) | couleurs, questions et tableaux dans un terminal : `"Touché !".red()`, `askInt("Ligne : ", 0, 9)`, `table(rows)` |
| [toml](https://gallop-packages.darklash.fr/toml) | des réglages faits pour être écrits à la main : `fromToml<Settings>(text)`, et `changeToml`, qui garde les commentaires |
| [website](https://gallop-packages.darklash.fr/website) | un site ou un petit service : `site.get("/joueurs/NOM", v => v.page(...))`, des formulaires, un dossier de fichiers, et les protections de base |
| [zip](https://gallop-packages.darklash.fr/zip) | faire, lire et ouvrir des archives ZIP : `zipFolder("photos", "photos.zip")`, `unzip("photos.zip", "copie")` ; la compression est écrite en Gallop |

- Leurs noms sont en anglais, comme ceux du langage. `commands`, `csv`, `documents`, `elements`, `french`, `markdown`, `paths` et `website` viennent de code que les
  [vrais programmes](#de-vrais-programmes) avaient dû écrire eux-mêmes, `terminal` d'une bataille navale jouée au clavier, et `zip` de l'extension pour VS Code, qui est une archive.
- Un mot seul, après `gallop add`, est d'abord un dossier du projet, s'il contient du Gallop, puis un paquet du registre.

### Le registre

Le registre est le site où sont les paquets : [gallop-packages.darklash.fr](https://gallop-packages.darklash.fr). On y lit la présentation de chacun, ses fichiers et ses versions.

- **Une version publiée ne change jamais**, et son numéro ne ressert pas. Son auteur peut ne plus la conseiller : elle n'est alors plus proposée, mais ceux qui s'en servent la trouvent toujours.
- Un nom appartient au premier qui l'a publié. Il est fait de lettres de a à z sans accent, de chiffres et de « - » : deux paquets ne peuvent pas avoir l'air de porter le même nom. Les chapitres de
  la [bibliothèque standard](library.md) sont réservés.
- Un paquet du registre ne dépend que d'autres paquets du registre, et rien de ce qu'il lui faut ne peut donc disparaître avec le dépôt de quelqu'un.
- gallop ne croit pas le registre sur parole. Il compare l'archive à l'empreinte de `gallop.lock`, et refuse celle qui voudrait écrire hors de son dossier, donner des ordres à git, ou
  qui contiendrait plus de 60 Mo ou de 2 000 fichiers.
- Une fois les paquets dans `packages/`, le registre ne sert plus : un projet se compile même s'il est en panne. Un paquet du registre n'a pas besoin de `git`.
- Être dans le registre ne garantit rien : c'est le code de quelqu'un d'autre, à lire si l'on a un doute.
- Son adresse n'est écrite ni dans `gallop.toml` ni dans `gallop.lock` : si elle change un jour, les projets n'en sauront rien. `GALLOP_REGISTRY` en choisit un autre, comme celui
  d'une entreprise ; il doit être en `https://`, sauf sur cet ordinateur.

Il est [écrit en Gallop](#le-registre-des-paquets), et chacun peut avoir le sien.

### Ailleurs que dans le registre

Un paquet peut aussi venir d'un dépôt git, sur GitHub ou ailleurs : `gallop add https://github.com/zoe/couleurs`. Il marche comme les autres, mais gallop prévient à chaque fois qu'il
en télécharge un :

```text
couleurs 1.2.0 téléchargé
╭─ Attention ── gallop
│
│  Ce n'est pas sécurisé : « couleurs » ne vient pas du registre de Gallop,
│  mais de https://github.com/zoe/couleurs.
│
╰─ Solution : ne t'en sers que si tu as confiance en son auteur.
```

- Dans le registre, seules des personnes invitées publient, une version ne change plus et chaque archive est contrôlée. Ailleurs, rien de tout cela : n'importe qui a pu écrire ce code, le
  déplacer sous la même étiquette, ou le retirer.
- L'avertissement n'arrête rien. Il vaut aussi pour un paquet que demande un autre paquet, et pour un autre registre, choisi par `GALLOP_REGISTRY`.
- Un dossier de cet ordinateur ne se télécharge pas : gallop n'en dit rien.

### Publier un paquet

Un paquet est un projet comme un autre, sans `main` si l'on veut, et avec un fichier à son nom. Dans son dépôt git, une fois tout enregistré :

```bash
gallop login                    # une seule fois : demande la clé du registre
gallop publish 1.0.0            # teste, pose l'étiquette, envoie au registre
```

Le registre suffit : le dépôt git peut rester sur votre ordinateur. Gardez-en alors une copie ailleurs, car le registre n'a que les fichiers de chaque version, pas leur histoire.

- Le registre fonctionne sur invitation : la personne qui s'en occupe donne une clé à chaque auteur. `gallop login` la garde dans un fichier que vous seul lisez,
  `~/.config/gallop/keys`, ou `%APPDATA%\gallop\keys` sous Windows. Une machine qui publie toute seule la reçoit dans `GALLOP_KEY`.
- `gallop.toml` contient `name`, `version`, `description`, et de préférence `license`. `README.md` devient la page du paquet.
- Ce qui part est ce que git retient sous l'étiquette : ni un brouillon, ni un fichier que `.gitignore` écarte. `.gitattributes` peut écarter aussi des fichiers du dépôt : `essais export-ignore`.
  L'archive pèse 10 Mo au plus.
- La première fois qu'un nom part, gallop demande de confirmer : tout le monde pourra lire ces fichiers, et on ne revient pas en arrière.
- Si l'envoi échoue, la même commande le recommence. Elle envoie aussi une version plus ancienne, qui n'avait que son étiquette.
- Un paquet a un fichier à son nom, comme `couleurs.gp`, que donne `import couleurs;`. S'il manque, gallop le dit et n'envoie rien au registre.
- Un programme n'a que son étiquette ; de même sans clé, ou pour un paquet qui dépend d'un dépôt git. Il s'ajoute alors par l'adresse de son dépôt.
- `gallop publish` s'arrête si un test échoue, si des fichiers ne sont pas dans git, si la version existe déjà ou si le projet a besoin d'un dossier de cet
  ordinateur. Si votre dépôt git est aussi en ligne, il n'y envoie rien : il montre la commande à lancer.
- Une adresse est `https://...`, `ssh://...`, `git@exemple.fr:zoe/couleurs` ou `file://...` ; `github.com/zoe/couleurs` suffit aussi. `http://` est refusé, car rien
  ne protégerait le téléchargement, de même qu'un mot de passe dans l'adresse.
- gallop se sert de la commande `git` : un dépôt privé s'ouvre donc si `git` sait déjà s'y connecter.
- Si le dépôt est sur GitHub, il peut lancer ses tests à chaque envoi, sous Linux et sous Windows, avec le Gallop le plus récent. Il suffit
  d'un fichier `.github/workflows/tests.yml`, donné au début de [package.yml](../.github/workflows/package.yml).
- Un paquet peut contenir du [C](#appeler-du-c). C'est le code de quelqu'un d'autre : comme partout, n'ajoutez que ceux en qui vous avez confiance.

## Tests

```gallop
method(int) area(width: int, height: int) { return width * height; }

test "calcule une aire" {
    check(area(3, 4) == 12);
    check(area(0, 5) == 0);
}

test "accepte un côté négatif" {
    check(area(-2, 3) == 6);
}
```

`gallop test aire.gp` lance tous les tests, et dit pourquoi le second échoue :

```text
✓ calcule une aire
✗ accepte un côté négatif
  ╭─ Erreur ── aire.gp:8:5
  │
  │  check(area(-2, 3) == 6);
  │  ^^^^^^^^^^^^^^^^^^^^^^^
  │  Cette condition est fausse.
  │  À gauche : -6
  │  À droite : 6
  ╰─
1 test réussi, 1 échec
```

- Un test s'écrit en dehors des méthodes et des types, avec une phrase qui dit ce qu'il vérifie. Deux tests d'un même fichier ne
  portent pas le même nom.
- `check` attend une condition, comme `if`. Si elle est fausse, le test s'arrête là ; la suite peut donc compter sur elle : après
  `check(joueur != null);`, `joueur.nom` s'utilise sans autre précaution.
- Pour une comparaison (`==`, `!=`, `<`...), les deux valeurs s'affichent comme on les écrit dans un programme, si
  [elles s'affichent](#afficher) : `À gauche : "Zoé\n"`. Chacune n'est calculée qu'une fois.
- Une erreur d'exécution fait échouer le test, pas les autres : indice hors limites, `!` sur `null`, récursion sans fin. Pour une valeur
  `T?`, écrire donc simplement `check(ages["Zoé"]! == 12);`.
- Chaque test part de zéro : ce qu'un autre a rangé dans un champ [`static`](#membres-static) a disparu. Les fichiers qu'il a écrits,
  eux, restent.
- `gallop test` lance d'abord les tests du fichier donné, puis ceux des fichiers importés, sous le nom de chacun. Il ne lance pas `main`,
  qui peut manquer. Son code de fin est 0 si tout réussit, 1 sinon, ou s'il n'y a aucun test.
- `check` ne sert que dans un test, même au milieu d'une fonction `x => ...`. Une méthode qui aide plusieurs tests renvoie un `bool`, que
  l'on vérifie : `check(isSorted(t));`.
- Les autres commandes vérifient aussi les tests : `gallop run` refuse un programme dont un test a une faute. Mais ils ne vont pas
  dans l'exécutable.
- `test` et `check` ne sont pas des mots réservés : un champ, une variable ou une méthode peut porter ces noms. Dans un fichier qui a sa
  propre méthode `check`, c'est elle qui est appelée.
- Un test qui tourne sans fin bloque les suivants : Ctrl-C arrête tout.

## Messages d'erreur

Partout, une erreur se présente de la même façon : où elle se trouve, la ligne du programme, ce qui ne va pas, puis comment le corriger.

<!-- fichier: joueur.gp -->
```gallop
class Joueur {
    let nom: string;
}

method main() {
    let zoe = Joueur { nom: "Zoé" };
    zoe.nom = "Léa";
    println(zoe.nom);
}
```

```console
$ gallop check joueur.gp
╭─ Erreur ── joueur.gp:7:9
│
│  zoe.nom = "Léa";
│      ^^^
│  Tu ne peux plus changer « nom » : il est déclaré avec « let ».
│
├─ joueur.gp:2:9 ── Déclaré ici
│  let nom: string;
│      ^^^
╰─ Solution : déclare-le avec « var ».

1 erreur
```

- Gallop dit « tu », comme quelqu'un qui aide : « J'attendais un « int », et tu donnes un « string ». »
- **`Solution`** dit quoi écrire à la place, quand Gallop le sait. **`Pourquoi`** donne la raison d'une règle, quand elle surprend. Ni l'un ni l'autre n'est
  toujours là : une faute de frappe n'a pas besoin d'explication.
- Une ligne trop longue est coupée autour de l'endroit fautif. Les autres endroits utiles, comme une déclaration, sont montrés sous la phrase.
- Une erreur est rouge ; un [avertissement](#ce-que-gallop-trouve-étrange) (`Attention`) et un [conseil](#conseils) (`Conseil`) sont jaunes et n'empêchent rien. Les couleurs disparaissent dans un
  fichier, ou si la variable `NO_COLOR` existe.
- **Une erreur qui revient n'est montrée qu'une fois**, avec les autres lignes où elle se trouve : voir juste après.
- Un éditeur montre la même phrase sous le code, sans le cadre, à chaque endroit.
- `make messages` rassemble toutes ces phrases dans une page, `build/messages.html`, où l'on peut les relire et noter des corrections. Quand l'une d'elles a changé
  dans le compilateur, `python3 tests/marques.py ./gallop` met les vérifications d'accord avec elle.

Un nom mal écrit l'est souvent partout. Le même message, dans le même fichier, tient alors dans un seul cadre :

<!-- fichier: points.gp -->
```gallop
method main() {
    let score = 3;
    println(scroe);
    println(scroe + 1);
    if (scroe > 2) { println("Gagné !"); }
}
```

```console
$ gallop check points.gp
╭─ Erreur ── points.gp:3:13
│
│  println(scroe);
│          ^^^^^
│  Je ne connais pas le nom « scroe ».
│
│  Pareil aux lignes 4 et 5.
╰─

1 erreur
```

- Seules les erreurs se regroupent, et seulement quand tout est pareil : la phrase, le fichier, et les autres endroits que montre le cadre.
- Au-delà de neuf autres lignes, les huit premières sont écrites, puis leur nombre : « Pareil aux lignes 5, 6, 7, 8, 9, 10, 11, 12 et 35 autres. » Sur la même ligne : « Pareil ailleurs sur cette ligne. »
- Gallop s'arrête à vingt erreurs. La même ne compte qu'une fois : elle ne cache donc plus les autres.

Un programme qui s'arrête en route le dit de la même façon. Avec `gallop run` et `gallop test`, la ligne est là aussi :

<!-- fichier: notes.gp -->
```gallop
method main() {
    let notes = [12, 15, 9];
    println(notes[3]);
}
```

```console
$ gallop run notes.gp
╭─ Erreur ── notes.gp:3:13
│
│  println(notes[3]);
│          ^^^^^^^^
│  La place 3 n'existe pas : le tableau a 3 éléments, de 0 à 2.
╰─
```

Un exécutable fait par `gallop build` n'emporte pas les lignes de son programme : il donne seulement le nom du fichier et le numéro, `notes.gp:3`. Il reste ainsi plus petit, et
celui à qui on le donne ne lit pas son code.

Ces erreurs-là ne s'attrapent pas : ce sont des fautes à corriger. Celles qui peuvent arriver à un programme juste sont des [exceptions](#exceptions).

### Une méthode qui s'appelle sans fin

Chaque appel prend un peu de place en mémoire tant qu'il n'est pas fini. Une méthode qui s'appelle elle-même trop de fois n'en a donc plus, et le message dit laquelle :

<!-- fichier: compte.gp -->
```gallop
method(int) compte(n: int) {
    return n + compte(n - 1);
}

method main() {
    println(compte(3));
}
```

```console
$ gallop run compte.gp
╭─ Erreur ── compte.gp:2:16
│
│  return n + compte(n - 1);
│             ^^^^^^^^^^^^^
│  « compte » s'appelle elle-même trop de fois : il n'y a plus de place pour un
│  appel de plus.
│
╰─ Solution : prévois un cas où elle répond sans s'appeler, ou fais-en une
   boucle.
```

- Quand deux méthodes s'appellent l'une l'autre, le message montre celle qui revient le plus souvent.
- Le programme s'arrête avec le code 101, comme pour les autres fautes, et ce qu'il a déjà affiché n'est pas perdu. Il en va de même dans une tâche, sous Windows et sur ARM64.
- Si plusieurs tâches remplissent leur pile au même moment, comme dans un `parallelMap`, la première donne son message et les autres attendent la fin du programme.
- L'exécutable garde pour cela l'endroit de chaque appel qui peut revenir à son point de départ : 40 octets chacun. Un programme sans récursion n'a rien de plus.
- Un vrai accès interdit à la mémoire ne peut venir que d'une fonction du C à qui l'on a donné une mauvaise valeur : le message le dit, et le code est 139.

### Ce que Gallop trouve étrange

Certaines lignes sont permises, mais ne font sûrement pas ce que l'on croit. Gallop les signale par une `Attention`, qui n'empêche pas de lancer le programme :

<!-- fichier: moyenne.gp -->
```gallop
method(double) moyenne(total: int, combien: int) {
    return total / combien;
}

method main() {
    println(moyenne(7, 2));
}
```

```console
$ gallop run moyenne.gp
╭─ Attention ── moyenne.gp:2:12
│
│  return total / combien;
│         ^^^^^^^^^^^^^^^
│  Cette division entre deux int oublie ce qui est après la virgule.
│
╰─ Solution : écris « double(total) / combien ».

3.0
```

| Ligne | Ce qui est étrange |
|---|---|
| `let m: double = a / b;` | la division entre deux `int` a déjà perdu ce qui suit la virgule |
| `faits / total * 100` | de même : multiplier d'abord, `100 * faits / total` |
| `x = x;` | la variable reçoit sa propre valeur ; il manque sans doute `this.` |
| `if (n != 1 \|\| n != 2)`, `if (n < 0 && n > 120)` | la condition est toujours vraie, ou toujours fausse |
| `for (let x in t) { t.removeAt(0); }` | retirer un élément pendant le parcours fait sauter le suivant ; rien n'est dit s'il est remis dans le même tableau |
| `t.map(x => x * 2);` | rien ne garde le nouveau tableau |

- `double(a / b)` dit que l'on veut bien oublier la virgule. Rien n'est dit non plus d'un résultat exact, comme `6 / 2`, ni d'une division donnée à une méthode : pour placer un
  dessin, `largeur / 2` convient.
- Quand il n'y a aucun doute, c'est une erreur : `s.trim();` tout seul sur sa ligne calcule un texte que personne ne garde, et `t[-1]` n'existe jamais.
- Seuls les noms et les nombres comptent : Gallop ne suit pas les valeurs d'une ligne à l'autre. Il préfère se taire que d'accuser une ligne juste.

### Les habitudes d'un autre langage

Écrire `and`, `new`, `elif` ou `int n = 3;` donne ce qu'il faut écrire à la place, et la suite du programme est vérifiée quand même :

<!-- fichier: habitude.gp -->
```gallop
method main() {
    int age = 12;
    println(age > 17 ? "adulte" : "enfant");
}
```

```console
$ gallop check habitude.gp
╭─ Erreur ── habitude.gp:2:5
│
│  int age = 12;
│  ^^^
│  Une variable commence par « let », ou par « var » si elle change ensuite.
│
╰─ Solution : écris « let age = ...; ».

╭─ Erreur ── habitude.gp:3:22
│
│  println(age > 17 ? "adulte" : "enfant");
│                   ^
│  « ? » et « : » ne choisissent pas entre deux valeurs.
│
╰─ Solution : écris « if (age > 17) "adulte" else "enfant" ».

2 erreurs
```

Ces mots ne sont pas réservés : `val`, `loop`, `from` ou `do` restent des noms comme les autres. Gallop ne les remarque que là où ils ne peuvent rien vouloir dire.

## Enums et match

```gallop
enum Direction { North, South, East, West }

enum Shape {
    Dot,
    Circle(radius: double),
    Rectangle(width: double, height: double),
}

method(double) area(shape: Shape) {
    return match (shape) {
        Dot => 0.0;
        Circle(r) => 3.14159 * r * r;
        Rectangle(w, h) => w * h;
    };
}

method(int) moveX(x: int, direction: Direction) {
    match (direction) {
        East => return x + 1;
        West => return x - 1;
        North, South => {
            println("${direction} ne change pas x");
            return x;
        }
    }
}
```

- `match` examine un enum, une [interface](#interfaces), une classe dont [d'autres héritent](#retrouver-la-classe), un `int`, un `char`, une `string` ou un `bool`, et leurs versions `T?`.
- **Tous les cas doivent être traités**, sinon le compilateur donne la liste de ceux qui manquent.
  Ajouter un cas à un enum signale ainsi chaque `match` à compléter. `else` couvre le reste ; il est
  obligatoire pour `int`, `char`, `string`, les interfaces et les classes, et vient toujours en dernier.
- Un cas répété est refusé. Un `else` inutile donne un avertissement.
- Un motif est un cas d'enum, une valeur écrite sur place (`3`, `'a'`, `"oui"`), une [constante](#constantes), `null`
  ou une [suite](#compter) (`0..9`, `'a'..'z'`, `MIN..<MAX`). Plusieurs motifs se séparent par des virgules.
- Les bornes d'une suite sont connues d'avance. Une suite vide (`9..0`) est refusée, comme deux cas qui se
  recouvrent, même en partie : le message donne la première valeur déjà traitée.
- `Circle(r)` nomme les données du cas, dans l'ordre de la déclaration ; `_` en ignore une, et `Circle`
  seul les ignore toutes. Ces noms ne sont pas modifiables.
- Pour une variable `T?`, elle est considérée non `null` dans les cas qui ne traitent pas `null`.
- `break` et `continue` dans un `match` agissent sur la boucle qui l'entoure.
- Comme valeur, chaque cas donne une expression, et toutes doivent avoir un type commun. Seule celle du
  cas choisi est évaluée. Un cas qui demande plusieurs lignes s'écrit [dans un bloc](#un-cas-sur-plusieurs-lignes).
- Un enum se compare avec `==` : même cas, et [mêmes données](#comparer). Il [s'affiche](#afficher) par le nom
  du cas, suivi de ses données : `Circle(2.0)`.
- Une valeur d'enum est immuable et peut contenir son propre type, pour un arbre par exemple :
  `enum Tree { Leaf, Branch(left: Tree, value: int, right: Tree) }`.
- Un enum ne se convertit pas en `int`, et ses cas n'ont pas de numéro.

### Un cas sur plusieurs lignes

```gallop
enum Bloc { Titre(texte: string), Liste(points: string[]), Trait }

method(string) enHtml(bloc: Bloc) {
    return match (bloc) {
        Titre(t) => "<h1>${t}</h1>";
        Liste(points) => {
            var lignes = "";
            for (let p in points) { lignes += "<li>${p}</li>"; }
            give "<ul>${lignes}</ul>";
        }
        Trait => "<hr>";
    };
}
```

Dans un `match` qui donne une valeur, un cas est une expression suivie de `;`, ou un bloc `{ ... }`, sans `;` après lui. Dans ce bloc, `give valeur;` donne la
valeur du cas, et le cas est fini. C'est un mot de Gallop ; `return` garde partout son seul sens, quitter la méthode.

- `give` s'écrit où l'on veut dans le bloc : dans un `if`, une boucle ou un `try`, dont il sort. Un `finally` traversé est exécuté.
- Chaque chemin du bloc finit par `give`, ou s'en va : `return`, `throw`, `break` et `continue` ont leur sens habituel, et le calcul en cours est abandonné. Un chemin
  oublié est refusé, comme un `match` dont tous les cas s'en vont.
- Dans deux `match` l'un dans l'autre, `give` sert le plus proche. Dans une fonction `x => { ... }`, il ne sert à rien : elle renvoie sa valeur avec `return`.
- Le bloc peut modifier les variables qui l'entourent. Ce qui a été calculé avant lui n'en sait rien : dans `x + match (n) { 1 => { x = 5; give 2; } else => 0; }`, le
  premier `x` est l'ancien. Une variable `T?` qu'il remet à `null` n'est plus sûre ensuite, même dans la condition où on l'a testée.
- `give` est interdit là où il sortirait d'un `finally`, comme `return`.
- `give` reste un nom ordinaire partout ailleurs : `let give = 3;`, et `give(3)` appelle une méthode. Dans le bloc d'un cas, une instruction qui commence par `give (` donne une valeur.
- Un `if` qui donne une valeur, `if (c) a else b`, s'écrit toujours sans accolades.

### Un seul cas

```gallop
enum Forme { Rond(rayon: double), Carre(cote: double), Vide }
interface Animal { method(string) nom(); }
class Chien implements Animal { var os: int = 3; method(string) nom() { return "Rex"; } }

method montre(f: Forme, a: Animal, note: int?) {
    let vide = f is Vide;                                       // un bool
    if (f is Rond(r)) { println("un rond de rayon ${r}"); }
    if (f is Rond(r) && r > 10) { println("un grand rond"); } else if (vide) { println("rien"); }
    if (a is Chien(c) && c.os > 0) { println("${c.nom()} a ${c.os} os"); }
    if (note is 10..20) { println("reçu"); }
    if (!(note is null)) { println(note); }                     // ici, note est un int
    println([f, Forme.Vide].filter(x => x is Rond or Carre).length);
}
```

`x is Cas` répond par vrai ou faux. Ce qui suit `is` est exactement un cas de `match` : un cas d'enum, une classe ou une interface, une valeur, une constante,
`null` ou une suite, avec les mêmes messages quand il ne convient pas.

- Les noms donnés, comme `r`, sont connus dans la suite de la condition, après `&&`, et dans le premier bloc d'un `if` ou le corps d'un `while` ; ni dans le `else`, ni
  après. C'est la règle de [`let` dans une condition](#nommer-ce-que-lon-teste), et les deux se mélangent.
- Ailleurs, ils ne servent que juste après, dans le même calcul : `let grand = f is Rond(r) && r > 10;`. Un nom qui ne servirait à rien est refusé, comme dans `let b = f is Rond(r);`
  ou derrière un `!`. `Rond` ou `Rond(_)` suffit alors.
- **`or` sépare plusieurs cas** : `f is Rond or Carre`, `c is ' ' or '\t'`, `code is 200..299 or 304`. Il suffit que l'un d'eux convienne, et la valeur n'est calculée qu'une fois.
  Ces cas ne donnent pas de nom : on ne saurait pas lequel a été reconnu. `||` continue de réunir deux conditions, et `f is Rond || Carre` est refusé avec cette explication.
  Dans un `match`, ce sont toujours des virgules qui séparent les cas : `Rond, Carre => ...`.
- Le contraire s'écrit `!(f is Vide)`.
- `is` se calcule comme `==` : après `+` et `??`, avant `&&`.
- Si `x` peut être `null`, il ne l'est plus après `if (x is Rond)`, puisque seul `null` reconnaît `null`.
- La valeur n'est calculée qu'une fois, et reste en vie tant que ses noms servent.
- `is` et `or` restent des noms ordinaires partout ailleurs : `let is = 3;`.

### Méthodes d'enum

```gallop
enum Direction {
    Nord, Est, Sud, Ouest

    method(Direction) opposee() {
        return match (this) {
            Nord => Direction.Sud;
            Sud => Direction.Nord;
            Est => Direction.Ouest;
            Ouest => Direction.Est;
        };
    }
    method(bool) estVerticale() { return this == Direction.Nord || this == Direction.Sud; }
}

println(Direction.Nord.opposee());  // Sud
```

- Les méthodes viennent après tous les cas. La virgule après le dernier cas reste facultative ; un `;` est refusé.
- `this` est la valeur elle-même. Elle s'examine avec `match (this)` ou avec `==`.
- Une valeur d'enum ne change jamais : `this = ...;` est refusé. La méthode renvoie une autre valeur, et on écrit
  `d = d.opposee();`.
- Hors d'un `match`, un cas s'écrit en entier même dans son enum : `Direction.Sud`.
- Une méthode ne peut pas porter le nom d'un cas. Un enum n'a ni champ ni constructeur.
- Les surcharges, `d.opposee` gardée comme fonction et `x => ...` avec `this` fonctionnent comme dans une classe.

## Fonctions

```gallop
method(int[]) keep(numbers: int[], test: (int) => bool) {
    let kept: int[] = [];
    for (let n in numbers) {
        if (test(n)) { kept.push(n); }
    }
    return kept;
}

method(bool) isEven(n: int) { return n % 2 == 0; }

method example() {
    let numbers = [1, 2, 3, 4];
    keep(numbers, n => n > 2);
    keep(numbers, isEven);

    var total = 0;
    let add = (n: int) => { total += n; };
    add(3);
    println(total);         // 3
}
```

- Une fonction se range partout : variable, paramètre, champ, tableau, dictionnaire, donnée d'enum. Elle
  s'appelle avec des parenthèses : `test(3)`, `button.click()`, `actions[0]()`, `action!()`.
- Le type d'une fonction facultative ou d'un tableau de fonctions demande des parenthèses :
  `((int) => bool)?`, `((int) => bool)[]`. Sans elles, `(int) => bool?` renvoie un `bool?`.
- Le type des paramètres se devine quand le contexte le donne. Sinon il faut l'écrire :
  `let double = (n: int) => n * 2;`. Le type renvoyé se devine toujours, sauf pour `null` ou `[]` seuls.
- Sans accolades, le corps est une seule expression, qui est renvoyée. Une affectation demande des accolades.
- Si la fonction attendue ne renvoie rien, un appel convient quand même : sa valeur est ignorée.
- Une `let`, un paramètre ou une variable de parcours est copié dans la fonction. Une `var` est partagée.
- Chaque tour d'un `for` a sa propre variable : une fonction créée pendant le tour 2 garde la valeur du
  tour 2, même appelée après la boucle.
- Une `var` de type `T?` modifiée par une fonction peut redevenir `null` à n'importe quel appel. Un test
  `!= null` ne suffit donc plus : il faut la copier dans une `let`, ou utiliser `!`.
- `player.card` garde le joueur : la fonction obtenue marche même après la disparition de la variable
  `player`. Le nom d'une méthode surchargée demande un type attendu, qui choisit la surcharge.
- Une variable qui contient une fonction passe avant une méthode du même nom.
- Une fonction ne peut pas s'appeler elle-même par la variable où on la range : il faut une `method`.
- Deux fonctions ne se comparent pas avec `==`.
- Dans un constructeur, une fonction qui utilise l'objet se crée une fois tous les champs prêts, sauf
  celui où on la range.

Un objet qui garde une fonction qui utilise cet objet forme un cycle, qui n'est [pas libéré](#mémoire).
C'est sans importance pour un objet qui vit autant que le programme. Sinon, une référence `weak` évite
le cycle :

```gallop
class Button {
    var clicks: int = 0;
    var click: (() => void)? = null;

    constructor() {
        weak var self: Button? = this;
        click = () => {
            let button = self;
            if (button != null) { button.clicks += 1; }
        };
    }
}
```

## Types et conversions

- `int` : 64 bits signés ; un calcul [trop grand](#un-nombre-trop-grand) arrête le programme. `float` : 32 bits. `double` : 64 bits.
- Seules les conversions qui élargissent sont implicites : `int` → `float` → `double`.
  Les autres s'écrivent `int(x)`, `float(x)`, `double(x)`, `char(x)`, `string(x)`.
- `int(x)` retire ce qui suit la virgule : `int(-3.9)` vaut `-3`. Un nombre trop grand donne le plus grand `int`, et `nan` donne 0. `int(c)` est le numéro d'un caractère, `char(n)` le contraire.
- Un texte ne se convertit pas ainsi : [`texte.toInt()`](#texte-et-saisie) donne un `int?`.
- `7 / 2` vaut `3`. Une division entière par zéro arrête le programme avec sa position ; entre deux réels, elle donne un infini ou `nan`.
- `+` met bout à bout deux `string`, ou une `string` et un `char`, jamais un nombre : `"${n} €"` est là pour ça. Entre deux `char`, il est refusé. Entre deux tableaux, il en fait
  [un nouveau](#réunir-des-tableaux).
- `%` est le reste d'une division, avec le signe du premier nombre : `-7 % 3` vaut `-1`, et `-7 / 2` vaut `-3`. Entre des nombres à virgule, c'est ce qui reste quand on a retiré le second autant de
  fois que possible : `370.5 % 360` vaut `10.5`, et `angle %= 360;` ramène un angle dans un tour. Il est exact, sans arrondi. `x % 0.0` donne `nan`.

### Un nombre trop grand

Un `int` va de -9223372036854775808 à 9223372036854775807. Un calcul qui en sort n'a pas de réponse juste : le programme s'arrête, et montre les deux nombres.

<!-- fichier: factorielle.gp -->
```gallop
method(int) factorielle(n: int) {
    return if (n <= 1) 1 else n * factorielle(n - 1);
}

method main() {
    println(factorielle(20));
    println(factorielle(21));
}
```

```console
$ gallop run factorielle.gp
2432902008176640000
╭─ Erreur ── factorielle.gp:2:31
│
│  return if (n <= 1) 1 else n * factorielle(n - 1);
│                            ^^^^^^^^^^^^^^^^^^^^^^
│  21 * 2432902008176640000 est trop grand pour un « int ».
│
├─ Pourquoi : un « int » s'arrête à 9223372036854775807.
╰─ Solution : prends un « double » : il va bien plus loin, mais arrondit les
   grands nombres.
```

- Cela vaut pour `+`, `-`, `*`, `-x`, `++`, `--`, `+=`, `-=`, `*=`, et pour `pow`, `abs` et `t.sum()`. Une seule division est concernée : le plus petit `int` divisé par -1.
- **Entre deux nombres connus d'avance**, dans une constante par exemple, c'est une erreur de compilation.
- [Les calculs sur les bits](#calcul-sur-les-bits) ne s'arrêtent pas : `<<` perd les bits qui sortent. Un `double` non plus : au-delà de 1,8 × 10³⁰⁸, il devient infini.
- Une somme doit tenir dans un `int` à chaque étape. Quand l'ordre ne peut pas se voir, comme dans `return fib(n - 1) + fib(n - 2);`, Gallop peut additionner autrement : il ne s'arrête que si
  la réponse ne tient pas, avec la phrase « Ce calcul donne un nombre trop grand pour un « int ». »
- Comme les autres fautes de programmation, celle-ci ne [s'attrape](#exceptions) pas.

**Dépasser exprès.** Une empreinte ou un tirage au hasard multiplient sans fin, et se moquent de ce qui dépasse. `wrap(...)` le permet, pour tous les calculs écrits entre ses parenthèses :

```gallop
method(int) empreinte(texte: string) {
    var h = 7;
    for (let c in texte) { h = wrap(h * 31 + int(c)); }
    return h;
}

method main() {
    println(wrap(9223372036854775807 + 1));
    println(empreinte("Gallop, un langage"));
}
```

```text
-9223372036854775808
9116005934667493728
```

- Après le plus grand `int` vient le plus petit, comme sur un compteur qui revient à zéro. C'est ce que Gallop faisait partout jusqu'à la 0.3.0, sans prévenir.
- Seuls les calculs écrits là sont concernés, pas ceux des méthodes appelées : dans `wrap(carre(n) + 1)`, `carre` s'arrête comme d'habitude. Un `wrap` sans aucun calcul est
  [signalé](#ce-que-gallop-trouve-étrange).
- `wrap` n'accepte que des `int`, et une [constante](#constantes) ne peut pas l'appeler. Son nom reste libre : si un programme a sa propre méthode `wrap`, c'est elle qui sert.

[Ce que cela coûte](#des-calculs-vérifiés) est petit dans presque tous les programmes.

### Comparer

```gallop
struct Point {
    x: int;
    y: int;
}
enum Forme { Vide, Rond(centre: Point, rayon: double) }

method compare() {
    let a = Point { x: 1, y: 2 };
    var b = a;
    println(a == b);                                // true
    b.x = 5;
    println(a == b);                                // false
    println([a, b].contains(Point { x: 5, y: 2 })); // true
    println(Forme.Rond(a, 2) == Forme.Rond(a, 2));  // true
    let visites: int[Point] = [];
    visites[a] = 1;
    println(visites[Point { x: 1, y: 2 }] ?? 0);    // 1

    println([1, 2] == [1, 2]);                      // true
    println([1, 2] == [2, 1]);                      // false
    println(["Zoé": 12, "Max": 9] == ["Max": 9, "Zoé": 12]);    // true
}
```

- `==` compare les nombres, les `bool`, les `char` et les `string` par leur valeur, et les objets par leur identité : est-ce
  le même ?
- Deux struct sont égales si tous leurs champs le sont, `private` compris ; deux enums, si c'est le même cas avec les mêmes
  données ; deux tableaux, si leurs éléments sont égaux, dans l'ordre ; deux dictionnaires, s'ils ont les mêmes clés avec les
  mêmes valeurs. Il n'y a rien à écrire, et cela ne se redéfinit pas.
- Un tableau écrit sur place prend le type de l'autre : `t == []` et `prix == [1, 2]`, où `prix` est un `double[]`, conviennent.
  Sinon, les deux types doivent être les mêmes : un `int[]` ne se compare ni à un `double[]`, ni à un `int[3]`.
- À l'intérieur, chaque champ suit sa propre règle. Un champ objet doit donc désigner le même objet, et deux champs `T?` sont
  égaux s'ils valent tous les deux `null`.
- Un champ décimal se compare comme avec `==` : `nan` est différent de tout, même de lui-même. Une struct qui en contient un
  n'est donc pas égale à sa copie, ni un tableau à lui-même.
- Une fonction ne se compare pas ; ce qui en contient une non plus. L'erreur donne le chemin : « le champ « a » est de type
  « Equipe », dont le champ « regle » est de type « (int) => int » ». Il reste possible de comparer les champs un par un.
- Une struct qui contient un tableau ou un dictionnaire se compare, mais ne peut pas servir de clé : son contenu pourrait changer.
- Comparer deux tableaux lit leurs éléments jusqu'à la première différence. Deux longueurs différentes suffisent à répondre.
- Un tableau peut se contenir lui-même, par une struct par exemple. Deux tels tableaux sont égaux si rien ne les distingue, aussi
  loin que l'on regarde.
- Les deux valeurs sont du même type, mais l'une ou l'autre, ou les deux, [peuvent être `null`](#comparer-une-valeur-qui-peut-être-null).
- `<` et `>` n'existent ni entre struct, ni entre tableaux ; pour trier, `t.sortBy(p => p.x)`.
- `indexOf` et `contains` suivent exactement les mêmes règles.
- Une liste écrite avec un enum peut être très longue. Un arbre qui penche sur des centaines de milliers de niveaux, lui,
  remplit la pile et arrête le programme.

### Afficher

```gallop
struct Joueur {
    nom: string;
    score: int;
    club: string?;
}
struct Point {
    x: int;
    y: int;

    method(string) toString() { return "(${x} ; ${y})"; }
}
enum Forme { Vide, Rond(centre: Point, rayon: double) }

method affiche() {
    let zoe = Joueur { nom: "Zoé", score: 3 };
    println(zoe);                                   // Joueur { nom: "Zoé", score: 3, club: null }
    println("Bravo ${zoe.nom} : ${[1, 2, 3]}");     // Bravo Zoé : [1, 2, 3]
    println(["Zoé": 12, "Luc": 9]);                 // ["Zoé": 12, "Luc": 9]
    let p = Point { x: 1, y: 2 };
    println(p);                                     // (1 ; 2)
    println([Forme.Vide, Forme.Rond(p, 2)]);        // [Vide, Rond((1 ; 2), 2.0)]
}
```

- `println`, `printf`, `eprintln`, `eprintf`, `"${...}"` et `string(...)` donnent toujours le même texte, sur une seule ligne.
- À l'intérieur d'une autre valeur, un texte et un `char` gardent leurs guillemets, et les caractères spéciaux s'écrivent
  comme dans le code : `["a\nb", "\u{1B}"]`. Seul, un texte s'affiche tel quel.
- Un cas d'enum s'affiche avec son nom court et ses données, sans leurs noms.
- Les champs `private` ne se montrent pas : `...` les remplace, à la fin. `Compte { nom: "Zoé", ... }`.
- `toString` est une méthode comme les autres, que l'on peut aussi appeler. Elle s'écrit `method(string) toString()`, sans
  `static` ni `private`. Sur une valeur dont le type ne l'écrit pas, utiliser `string(x)`.
- `toString` d'une struct ne peut pas la modifier, car `println` ne lui en donne qu'une copie. Et aucun `toString` ne peut
  afficher `this`, ce qui le rappellerait sans fin.
- Une classe sans `toString` ne s'affiche pas, ce qui la contient non plus. Le message dit où elle est, « le champ « chien » est de type « Chien » », et
  la solution : « ajoute « method(string) toString() » à « Chien » ». Une fonction ne s'affiche jamais. Un champ `private` ou un
  `toString` lèvent cette interdiction, puisque l'on ne montre plus la valeur en question.
- Une valeur dont le type est une interface s'affiche si cette interface déclare `toString`, avec ou sans corps.
- Un champ `T?` ou un élément `T?` s'affiche, `null` compris. Seule, une valeur `T?` se teste d'abord, comme ailleurs.
- Un tableau ou un dictionnaire qui se contient lui-même s'affiche `[...]` à cet endroit.
- `join` assemble toujours des `string` : `t.map(x => string(x)).join(" ")`. `+` n'affiche rien non plus.
- Comme pour `==`, un arbre qui penche sur des centaines de milliers de niveaux peut remplir la pile.

## Variables, champs et paramètres

- `let x: float = 1.5;` précise un type. Une variable locale reçoit toujours une valeur initiale.
- Les paramètres ne sont pas modifiables.
- Une `struct` déclarée avec `let` est entièrement immuable. Un objet désigné par un `let`
  reste modifiable à travers ses champs `var`.
- Une variable peut porter le nom d'une autre dans un bloc plus petit : elle la cache jusqu'à la fin de ce bloc. Deux du même nom dans le même bloc sont refusées.
- Une `var` ne se déclare que dans une méthode. En dehors, il y a les [constantes](#constantes) et les [`static var`](#membres-static).
- Un champ écrit toujours son type, et peut avoir une valeur par défaut : `var health: int = 100;`. Un champ `T?` vaut `null` par défaut. Seule une constante `static let` peut se
  passer de type.
- Dans une classe, `health` et `this.health` désignent le même champ, sauf si une variable locale le masque.

## Contrôle

- `if`, `else if`, `else`, `while`, `for (let x in ...)`, `for (init; condition; pas)`, `break` et `continue`, avec des accolades obligatoires ; puis [`match`](#enums-et-match) et
  [`try`](#exceptions). `break` et `continue` agissent sur la boucle la plus proche.
- `=`, `+=`, `++` et les autres sont des instructions, pas des expressions : `if (x = 5)` est refusé.
- L'évaluation se fait toujours de gauche à droite, y compris pour les arguments.
- `main` peut aussi être `method(int) main()` ; la valeur renvoyée est le code de sortie.

### Compter

```gallop
method countDemo(names: string[]) {
    for (let i in 1..3) { println(i); }                 // 1 2 3
    for (let i in 0..<names.length) { println(i); }     // tous les indices
    for (let i in 0..100 by 25) { println(i); }         // 0 25 50 75 100
    for (let i in 3..1 by -1) { println(i); }           // 3 2 1
    for (let c in 'a'..'e') { printf(c); }              // abcde
    for (let i, name in names) { println("${i + 1}. ${name}"); }
}
```

- Les bornes et le pas sont calculés une seule fois, de gauche à droite, avant le premier tour. Changer ensuite
  `t.length` ne change donc pas le nombre de tours ; pour cela, il reste `for (init; condition; pas)`.
- Sans `by`, on avance toujours de 1 : `for (let i in 1..0)` ne fait aucun tour. Si les bornes sont connues d'avance,
  un avertissement le dit.
- `..<` exclut la fin dans les deux sens : `3..<0 by -1` donne 3, 2, 1.
- Un pas de 0 est refusé, ou arrête le programme s'il n'est connu qu'à l'exécution.
- La variable ne se modifie pas, et chaque tour a la sienne : une fonction `x => ...` créée dans le corps garde sa valeur.
- Les bornes sont deux `int` ou deux `char`, et le pas un `int`. Entre deux `char`, on suit leurs codes Unicode.
- Le plus grand `int` peut servir de borne : le compte ne déborde pas.

### Garder une suite

```gallop
let CASES = 0..9;                                   // aussi en dehors des méthodes

method(int) demander(question: string, permis: int..) {
    while (let ligne = readLine("${question}, de ${permis} : ")) {
        let n = ligne.toInt() ?? continue;
        if (permis.contains(n)) { return n; }
    }
    return permis[0];
}

method main() {
    let ligne = demander("Ligne", CASES);
    let pairs = 0..20 by 2;
    for (let n in pairs) { printf("${n} "); }       // 0 2 4 ... 20
    println("${pairs.length} nombres, le dernier est ${pairs.last()}");
    println(CASES.map(i => i * i).sum());           // 285
    println(pairs);                                 // 0..20 by 2
}
```

La bibliothèque `terminal` posait la question : `askInt("Ligne : ", 0, 9)` ne dit pas si 9 est permis, et rien n'empêche d'écrire les deux nombres à l'envers. Le langage avait
déjà les mots pour le dire, mais seulement dans un `for`. `askInt("Ligne : ", 0..9)` se lit tout seul.

- **Son type est `int..`**, ou `char..` pour `'a'..'z'`, comme `int[]` est un tableau et `int?` un nombre qui manque peut-être.
- **Elle a** `length`, `contains(n)`, `last()` et `toArray()`. Comme un tableau, elle a aussi `r[i]`, `map`, `filter`, `find`, `any`, `all`, `sum`, `min`, `max`, `indexOf`,
  `lastIndexOf`, `slice`, `pick` et `parallelMap`. `random(r)`, `t.pushAll(r)` et `t.insertAll(0, r)` la prennent aussi. Pas `join`, ni ce qui changerait un tableau : `r.toArray()` en fait un.
- **Elle ne change jamais**, et ne prend presque pas de place : `0..1000000000` ne range pas un milliard de nombres. `contains` ne les parcourt pas non plus. En revanche, `map`,
  `filter` et les autres méthodes d'un tableau en font un le temps du calcul.
- **La parcourir va aussi vite** que d'écrire ses bornes dans le `for`.
- **Deux suites des mêmes nombres sont égales** : `0..<10 == 0..9`, et `0..10 by 4 == 0..8 by 4`. Elle s'affiche comme elle s'écrit, avec le nombre qu'elle atteint vraiment.
- **Elle peut être vide**, si ses bornes viennent d'un calcul : `length` vaut 0, et un `for` ne fait aucun tour. `last()`, `pick()` et `random(r)` arrêtent alors le programme.
- **`..` se lit avant `??`, `==`, `<` et `&&`**, mais après les additions : `0..n - 1` va jusqu'à `n - 1`, et `r == 0..9` compare deux suites. Une borne qui peut manquer
  demande des parenthèses : `(n ?? 0)..5`.
- Elle ne va pas dans du [JSON](#json), qui n'a pas de mot pour cela : `r.toArray()` donne un tableau.
- Pour savoir si `n` en fait partie, `r.contains(n)` ; avec des bornes écrites sur place, `n is 0..9` existe déjà.

### Choisir une valeur

```gallop
method(string) grade(score: int) {
    return if (score >= 16) "A"
        else if (score >= 10) "B"
        else "C";
}

method(int) twice(x: int?) {
    return if (x != null) x * 2 else 0;     // ici, x est un int
}
```

- `if (condition) valeur else valeur` donne une valeur. Le `else` est obligatoire, et il n'y a pas d'accolades.
  Au début d'une instruction, `if` reste l'instruction habituelle, avec ses accolades.
- Seule la valeur choisie est évaluée. Les deux doivent avoir un type commun : `if (b) 1 else null` est un `int?`.
- Le `else` prend tout ce qui le suit : `if (b) 1 else 2 + 3` donne 1 ou 5.
- Au milieu d'un calcul, il faut des parenthèses : `1 + (if (b) 2 else 3)`.

## Surcharge

Une surcharge l'emporte si elle convient au moins aussi bien pour chaque argument et mieux pour
au moins un. Sinon l'appel est ambigu, et refusé. Un littéral s'adapte : `addition(1, 2.5)`
choisit la version `float`.

Dans une classe, une struct ou un enum, ses propres méthodes passent d'abord, avec celles dont elle hérite. Une méthode du même nom, écrite ailleurs, reste à portée tant qu'aucune des siennes n'attend autant d'arguments :

```gallop
method(string) line(length: int, mark: string) { return (1..length).map(i => mark).join(""); }

class Title {
    let text: string;
    method(string) line() { return line(text.length, "-"); }     // celle du dessus : la sienne n'attend rien
}

method main() { println(Title { text: "Gallop" }.line()); }      // ------
```

- Le type des arguments ne compte pas dans ce choix : une méthode de la classe qui attend autant d'arguments cache l'autre, même si elle n'en veut pas. Le message le dit, et donne le nom complet de l'autre, `core.line`, si elle
  vient d'un fichier importé.
- `this.line(...)` ne cherche que dans la classe.

## Null

```gallop
class Node {
    let value: int;
    var next: Node?;
}

method(int) sum(head: Node?) {
    var total = 0;
    var node = head;
    while (node != null) {      // dans la boucle, node est un Node
        total += node.value;
        node = node.next;       // redevient un Node?
    }
    return total;
}
```

Le test est suivi pour les variables locales et les paramètres, pas pour les champs : un appel
pourrait les modifier entre le test et l'utilisation. Pour un champ, on [nomme sa valeur](#nommer-ce-que-lon-teste) en la testant. Comme un `!= null`, [`x is Cas`](#un-seul-cas) prouve aussi que `x` n'est pas `null`. `x!` affirme que `x` n'est
pas `null` et arrête le programme si c'est faux.

Pour afficher une valeur `int?`, `string?`, etc., la ranger avec `<` ou calculer avec elle, il faut d'abord la tester, ou lui donner une
valeur de remplacement. `==` et `!=`, eux, l'acceptent telle quelle.

### Comparer une valeur qui peut être null

```gallop
method genre(octets: int[], a: DateTime?, b: DateTime?) {
    let mot = octets.toText();                  // un string?
    if (mot == "PNG") { println(mot.length); }  // ici, mot est un string
    if (a == b) { println("même date, ou deux fois rien"); }
    if (mot != "PNG") { return; }
    println(mot.toLower());                     // ici aussi
}
```

- `null` n'est égal qu'à `null` : si `mot` est `null`, `mot == "PNG"` est faux et `mot != "PNG"` est vrai. Deux valeurs `null` sont égales.
- Tout ce qui [se compare](#comparer) se compare aussi ainsi : nombres, textes, enums, struct, tableaux, dictionnaires et objets. Un `int?` se compare à un
  `double`, comme un `int`.
- Une valeur égale à une autre qui n'est jamais `null` n'est pas `null` non plus. Le compilateur s'en sert comme d'un test `!= null` : dans le bloc, dans la suite de
  la condition après `&&`, et après un `check(mot == "PNG");`. Rien n'est appris de `a == b` si les deux peuvent être `null`.
- `a?.nom == "Zoé"` prouve de même que `a` n'est pas `null`, puisque `a?.nom` ne l'est pas ; `a?.nom != null` aussi.
- `<`, `>`, `<=` et `>=` restent refusés : `null` n'est ni avant ni après 18.

### Nommer ce que l'on teste

```gallop
class Compte { let nom: string; var limite: int?; }

method(Compte?) trouve(comptes: Compte[], nom: string) { return comptes.find(c => c.nom == nom); }

method montre(comptes: Compte[], c: Compte) {
    if (let limite = c.limite) { println("${limite} par mois"); } else { println("sans limite"); }
    if (let autre = trouve(comptes, "Livret") && let max = autre.limite && max > 100) { println(max); }
    while (let ligne = readLine()) { println(ligne); }              // jusqu'à la fin de la saisie
    println(if (let limite = c.limite) limite / 30 else 0);         // aussi pour choisir une valeur
}
```

- `if (let x = valeur)` calcule `valeur`, et entre dans le bloc si elle n'est pas `null`. `x` est alors un `int`, et non un `int?`. Il garde cette valeur même
  si le champ change ensuite.
- `x` est connu dans la suite de la condition, après `&&`, et dans le premier bloc ; ni dans le `else`, ni après. Il ne se modifie pas.
- Avec `while`, la valeur est calculée de nouveau à chaque tour.
- Un tel test se place au début de la condition ou juste après `&&`. Avec `||` ou `!`, on ne saurait pas si `x` existe : c'est refusé.
- `for (init; condition; pas)` ne l'accepte pas : il reste `while`.
- Sur une valeur qui n'est jamais `null`, il est refusé, car inutile.

### Se passer du test

```gallop
class Player {
    let name: string;
    var friend: Player?;
    var title: string?;
    method greet() { println("Salut, ${name} !"); }
}

method card(p: Player?, ages: int[string]) {
    println(p?.name ?? "personne");             // p?.name est un string?
    println(p?.friend?.name ?? "sans ami");
    println(p?.name.toUpper().length ?? 0);     // si p est null, toUpper et length sont sautés aussi
    println(ages["Max"] ?? 0);
    p?.friend?.greet();                         // ne fait rien s'il manque quelqu'un
    p?.friend = null;                           // ne change rien si p est null
    p?.title ??= "Débutant";                    // seulement s'il n'en a pas encore
}
```

| Écriture | Effet |
|---|---|
| `a ?? b` | `a`, ou `b` si `a` est `null` |
| `a ?? return x` | `a`, ou quitte la méthode si `a` est `null` ; de même `?? throw e`, `?? continue`, `?? break` |
| `a ?? exit(1)` | `a`, ou arrête tout le programme si `a` est `null` |
| `a ?? { ... }` | `a`, ou ce bloc si `a` est `null` : il s'en va, ou donne une valeur avec `give` |
| `a?.nom`, `a?.f(x)` | le champ ou le résultat de l'appel, ou `null` si `a` est `null` |
| `a?.b.c[0].d(x)` | de même : `?.` protège tout ce qui le suit |
| `a?.b = c;` | change `b` si `a` n'est pas `null` ; aussi avec `+=`, `++`, `??=`, etc. |
| `a ??= b;` | range `b` dans `a` si `a` est `null` |

- La partie qui ne sert pas n'est pas calculée : ni `b` si `a` n'est pas `null`, ni `x` dans `a?.f(x)` si `a` est `null`.
- `a ?? b ?? c` essaie chaque valeur, de gauche à droite. Le résultat est un `T` si la dernière en est un, sinon un `T?`.
  Les deux côtés ont un type commun, comme pour `if (c) a else b`.
- `??` se calcule après `+` et avant les comparaisons : `a ?? 0 > 3` se lit `(a ?? 0) > 3`, et `a ?? b + 1` se lit
  `a ?? (b + 1)`. Écrire `1 + a ?? 0` est refusé : il faut des parenthèses, `1 + (a ?? 0)`.
- `?? return` évite d'écrire le test sur une deuxième ligne. Rien d'autre n'en dépend : les destructeurs et les `finally` se lancent comme avec un `return` seul.
  Ce qui suit va jusqu'au bout de l'expression : `a ?? return b + 1` renvoie `b + 1`. `break` et `continue` ne se calculent pas : `(a ?? break) + 1`.
- Quand il y a plus à faire que sortir, par exemple prévenir l'utilisateur, un bloc remplace cette seule instruction :

  <!-- extrait -->
  ```gallop
  let ligne = readLine("Votre tir ? ") ?? { println("Au revoir."); return; };
  let place = ligne.toInt() ?? { println("Un nombre, s'il vous plaît."); continue; };
  let reglages = readFile(chemin) ?? { eprintln("${chemin} manque : réglages habituels."); give ""; };
  ```

  C'est le bloc d'un [cas de `match`](#un-cas-sur-plusieurs-lignes), avec les mêmes règles : chaque chemin s'en va ou finit par `give`. Avec `give`, le résultat a le type commun aux
  deux côtés, comme `a ?? b`. Le `;` final reste celui de l'instruction.
- Après `let t = a ?? return;`, ni `t` ni `a` ne peuvent être `null`. `a ?? return;` peut aussi s'écrire seul, juste pour cela.
- `return` est refusé dans une fonction courte, `x => x.toInt() ?? return 0`, car on ne verrait pas de quoi il fait sortir : il faut des accolades. `throw` y est
  permis. `break` et `continue` le sont dans une boucle, mais pas dans l'en-tête d'un `while` ou d'un `for (;;)`.
- `?.` s'écrit là où une valeur peut être `null`, et une seule fois : si `a` est `null`, toute la suite est sautée, avec les valeurs entre ses parenthèses et ses
  crochets, et le résultat est `null`. Si `b` peut l'être lui aussi, il lui faut le sien : `a?.b?.c`. Écrire `?.` à chaque pas reste permis.
- La suite s'arrête à la fin de l'expression, à `!` et aux parenthèses : `(a?.b).c` est refusé, car `a?.b` peut être `null`, et `a?.b!.c` arrête le programme si `a`
  est `null`.
- `a?.b = f();` n'appelle pas `f` si `a` est `null`.
- Sur une struct ou un tableau de taille fixe, `?.` donne une copie. Il refuse donc de la changer, par `=` ou par une méthode qui la modifierait. Dans
  `a?.place.x = 3`, où `a` est un objet, c'est bien son champ `place` qui change.
- Dans `a?.f(x)`, `x` peut utiliser `a` sans le tester. Après, il faut de nouveau le tester.
- La place de `??=` n'est cherchée qu'une fois : `t[suivant()] ??= 0` n'appelle `suivant` qu'une fois. Une variable remplie
  ainsi n'est plus `null` ensuite ; un champ, lui, doit encore être testé.
- Sur une valeur qui n'est jamais `null`, `??`, `?.`, `??=` et `!` sont refusés, car inutiles, de même que `?? null`. Ils
  restent permis sur une variable `T?` qu'un test a prouvée non `null`.
- Une [constante](#constantes) ne peut pas les utiliser : elle n'est jamais `null`.

## Quand deux écritures conviennent

Gallop a parfois plusieurs façons de dire presque la même chose. Voici lesquelles, ce qui les sépare, et laquelle choisir quand on hésite.

### Celles qui font la même chose

| On écrit de préférence | On peut aussi écrire | Ce qui les sépare |
|---|---|---|
| `d[k] ?? 0` | `d.get(k, 0)` | `get` calcule toujours la valeur de remplacement, `??` seulement si la clé manque |
| `method f()` | `public method f()` | rien : tout est visible, sauf ce que `private` ou `protected` précède |
| `method f()` | `method(void) f()` | rien |
| `nom` | `this.nom` | rien, sauf si une variable ou un paramètre s'appelle aussi `nom` : il faut alors `this.nom` |
| `"${x}"` | `string(x)` | rien |
| `t.sortDownBy(x => x.score)` | `t.sortBy(x => -x.score)` | la seconde n'accepte qu'un nombre ; la première aussi un texte ou une date |
| `t.last()` | `t[t.length - 1]` | rien : les deux arrêtent le programme si `t` est vide |
| `n is 0..9` | `n >= 0 && n <= 9` | rien ; si la suite est dans une variable, c'est `r.contains(n)` |
| `for (let i in 0..<n)` | `for (var i = 0; i < n; i++)` | la première compte ses tours une fois pour toutes ; la seconde relit la condition à chaque tour, et `i` peut y changer |
| `t.map(double2)` | `t.map(x => double2(x))` | rien, pour une méthode du programme ; une [fonction de calcul](#calcul) demande la seconde, `x => sqrt(x)` |
| `s += "x"` | `s = s + "x"` | rien, pas même la vitesse |

**La virgule ou le mot `or` ?** Les deux séparent plusieurs cas, chacun à sa place. Dans un `match`, c'est la virgule : `Nord, Sud => ...`. Après `is`, c'est `or` : `d is Nord or Sud`. La
virgule y serait trompeuse, car `is` s'écrit au milieu d'un calcul : dans `f(d is Nord, x)`, elle sépare déjà ce que l'on donne à `f`. Écrire `if (d is Nord, Sud)`, ou `or` dans un
`match`, est une erreur, et le message donne la bonne écriture.

### Devant une valeur qui peut être null

| Ce que l'on veut | On écrit |
|---|---|
| s'en servir seulement si elle est là | `if (let x = y) { ... }`, pour un champ, un appel ou une clé ; `if (x != null) { ... }`, pour une variable |
| une valeur de remplacement | `y ?? 0` |
| ne pas continuer sans elle | `let x = y ?? return;`, et de même `?? continue`, `?? break`, `?? throw ...`, `?? exit(1)` |
| dire quelque chose d'abord | `let x = y ?? { println("Il manque y."); return; };` |
| son champ, ou l'une de ses méthodes, si elle est là | `y?.nom` |
| la remplir une fois pour toutes | `y ??= 0;` |
| la comparer | `y == "oui"`, sans autre précaution |
| elle ne peut pas manquer, et le programme a tort si c'est le cas | `y!`, qui l'arrête alors |

Le détail est dans [Null](#null).

### Celles qui se ressemblent

| Entre | Il faut choisir |
|---|---|
| `struct` et `class` | une `struct` est une valeur, copiée chaque fois qu'on la donne : un point, une date. Une `class` est un objet, que l'on partage : un joueur, un compte |
| `enum` et classe `abstract` | un `enum` si les cas sont connus une fois pour toutes, car `match` vérifie alors qu'aucun n'est oublié ; une classe si d'autres peuvent en ajouter |
| [interface](#interfaces) et classe `abstract` | une classe peut implémenter plusieurs interfaces, mais n'a qu'une parente. Une interface n'a ni champ ni constructeur ; une classe `abstract` peut en avoir |
| `null` et [exception](#exceptions) | `null` quand l'absence est une réponse normale, que l'appelant traite aussitôt ; une exception quand il y a une raison à donner, ou plusieurs méthodes à quitter |
| `int[]` et `int[3]` | `int[]` grandit et se partage ; `int[3]` a toujours trois éléments, et se copie |
| `1..5` et `[1, 2, 3, 4, 5]` | une [suite](#garder-une-suite) ne change jamais et ne prend pas de place ; un tableau se modifie |
| `a.pushAll(b)`, `a + b` et `[a, b].flatten()` | la première change `a` ; les deux autres font un nouveau tableau, `flatten` avec autant de tableaux que l'on veut |
| `let` en dehors des méthodes, `static let` et `static var` | les deux premiers ne changent jamais, et `static let` se range dans un type ; `static var` peut changer |
| `readFile`, `readLines` et `readBytes` | tout le texte, ses lignes, ou les octets de ce qui n'est pas du texte |
| `moveFile` et `replaceFile` | la première refuse d'écraser un fichier ; la seconde prend sa place |
| `deleteFolder`, `deleteWholeFolder` et `moveToTrash` | un dossier vide ; un dossier et tout son contenu, pour toujours ; à la corbeille, d'où l'on peut le reprendre |
| `fromJson` et `parseJson` | la première donne une valeur d'un type du programme ; la seconde sert quand on ne connaît pas la forme du texte |
| `start` et `parallelMap` | un travail à côté du reste ; le même calcul sur tout un tableau |
| `runProgram` et `open` | la première lance un programme précis et attend sa fin ; la seconde confie un fichier ou une adresse au programme habituel, sans attendre |
| `sleep` et `w.waitForInput` | attendre un temps donné ; dans une fenêtre, attendre un geste de l'utilisateur |
| `return` dans `main` et `exit` | la première finit le programme normalement, destructeurs compris ; `exit` l'arrête d'où l'on est, sans eux |
| `extern "libz.so.1"` et `extern "zlib.h"` | voir le tableau d'[Appeler du C](#appeler-du-c) |

## Mémoire

Pour comprendre sans les détails, avec les forces et les faiblesses de ce choix : [La mémoire](strengths.md#la-mémoire).

- Classes, chaînes, tableaux, dictionnaires et enums avec données sont comptés par références ; les struct sont copiées, et copier une struct
  retient les références qu'elle contient.
- Un objet est libéré dès que sa dernière référence disparaît : à la fin du bloc, à la
  réaffectation, ou à la fin de l'instruction pour une valeur temporaire.
- `weak var parent: Node?;` ne garde pas l'objet en vie et se lit `null` quand il est mort.
- **Un cycle de références fortes n'est pas libéré**, y compris à travers un tableau, un dictionnaire ou une
  fonction. Il faut rendre un des côtés `weak`.
  `gallop run --leak-check` signale les objets oubliés, et dit [qui les retient](#trouver-une-fuite).
- Le comptage n'est pas atomique, et n'a pas à l'être : deux [tâches](#tâches) ne partagent aucun objet.
- Chaque taille d'objet, de chaîne ou de tableau a sa liste de places libres : créer un objet
  prend la première, le libérer l'y remet. Cette mémoire resservira au programme, mais n'est rendue au système qu'à la fin.
- Au-delà de 1 Mo, une place libérée est gardée elle aussi, jusqu'à 32 Mo en tout (16 Mo par tâche) : un programme qui crée et oublie de grands tableaux ne redemande
  pas chaque fois de la mémoire à Linux. Au-delà, tout est rendu aussitôt.
- Un texte prend 25 octets de plus que ses lettres, le tout arrondi à 16 : 32 pour `"Zoé"`, 48 pour un mot de douze lettres. Un seul texte ne peut pas dépasser 4 Go : le programme s'arrête, avec un message. Un
  plus gros fichier se lit [ligne par ligne](#fichiers-et-arguments), avec `for (let ligne in readLines(chemin)!)`, ou par morceaux avec `readBytes`.
- À partir de 4 Mo, une place est demandée à Linux en [grandes pages](#dictionnaires-textes-et-fichiers), de 2 Mo chacune.

### Trouver une fuite

```gallop
class Dossier {
    let enfants: Dossier[] = [];
    var parent: Dossier? = null;
}

method main() {
    let photos = Dossier { };
    photos.enfants.push(Dossier { parent: photos });
}
```

`gallop run --leak-check` lance ce programme, puis dit ce qui n'a pas disparu, et pourquoi :

```text
fuite mémoire : 2 objet(s) « Dossier » jamais libéré(s)
fuite mémoire : 2 objet(s) « Dossier[] » jamais libéré(s)
  ils se retiennent en rond :
    Dossier.enfants[...] → Dossier.parent → Dossier
      « weak var » pour Dossier.parent l'éviterait
```

- Chaque ligne se lit dans l'ordre : le champ `enfants` d'un `Dossier` retient un autre `Dossier`, dont le champ `parent` retient le premier. `[...]` est le contenu
  d'un tableau ou d'un dictionnaire, et `[clé]` l'une de ses clés.
- Une fonction retient aussi ce dont elle se sert : `Bouton.clic → fonction (jeu.gp:12) qui garde « b » → Bouton`. Une variable `weak var moi: Bouton? = b;`, lue
  dans la fonction à la place de `b`, l'évite.
- « et ainsi de suite » : plusieurs objets se suivent par le même champ avant de revenir au premier.
- Les ronds semblables sont comptés ensemble, et les six plus fréquents sont montrés. Les objets qui ne sont dans aucun, comme les textes d'un `Dossier`, ne sont
  perdus que parce qu'un rond les retient : le défaire les libère aussi.
- Le conseil dit seulement quels champs *peuvent* devenir `weak`. C'est à vous de choisir : dans une liste chaînée, un `suivant` qui ne retient plus rien laisserait
  disparaître la suite. Remettre le champ à `null` avant la fin convient aussi.
- Avec `--leak-check`, chaque objet prend 64 octets de plus. Sans lui, rien ne change.

### Destructeurs

Une classe peut dire ce qu'il faut faire quand un de ses objets disparaît :

```gallop
class Brouillon {
    let chemin: string;

    constructor(chemin: string) {
        this.chemin = chemin;
        writeFile(chemin, "");
    }

    destructor() { deleteFile(chemin); }
}

method essai() {
    let a = Brouillon("a.txt");
    let b = Brouillon("b.txt");
    if (fileExists("stop")) { return; }   // ici aussi, b.txt puis a.txt sont effacés
    println("travail");
}                                         // b.txt est effacé, puis a.txt
```

- Le destructeur se lance une seule fois, dès que la dernière référence disparaît : à la fin du bloc, à la réaffectation,
  à la sortie d'un tableau, ou à la fin de l'instruction pour une valeur temporaire. Dans la condition d'un `if` ou d'un
  `while`, une valeur temporaire disparaît avant le corps.
- **Le dernier d'abord**, partout : les variables d'un bloc, les champs d'un objet ou d'une struct, les éléments d'un tableau
  ou d'un dictionnaire, les variables que garde une fonction.
- L'objet passe avant ses champs : son destructeur peut donc encore s'en servir. Un objet qui en utilise un autre n'a qu'à
  le garder dans un champ pour être sûr de disparaître avant lui.
- `this` s'utilise librement pendant le destructeur. S'il est encore utilisé ensuite (rangé dans un tableau, gardé par une
  fonction), le programme s'arrête : « Un objet « Balle » sert encore après son destructeur ». Une référence `weak`
  vers cet objet se lit déjà `null`.
- Un destructeur peut faire disparaître d'autres objets, en créer, et sauver un de ses champs en le rangeant ailleurs. S'il vide
  le champ que l'on est en train de remplacer, la nouvelle valeur, déjà rangée, disparaît aussitôt.
- Les objets que gardent des champs [`static`](#membres-static) disparaissent après `main`.
- Seule une classe en a un : une struct est copiée, et chaque copie le lancerait. Une classe en a un seul, sans paramètre, sans
  `private` ni `override`, et il ne s'appelle pas : pour faire le ménage plus tôt, écrire une méthode, ou `x = null;`.
- `destructor` est donc un mot-clé, qui ne peut plus servir de nom.
- Il ne se lance pas pour un objet pris dans un cycle de références fortes, qui ne disparaît jamais, ni quand le
  programme s'arrête sur une erreur ou par Ctrl-C.
- Libérer une très longue chaîne d'objets n'épuise pas la pile : ils disparaissent l'un après l'autre. Pour un arbre très profond, au-delà de 256 objets emboîtés, le reste attend son
  tour. L'ordre entre objets sans lien peut alors changer. Et quand plus de 32 destructeurs se lancent l'un l'autre à cette
  profondeur, ce qu'ils relâchent disparaît après eux, et non aussitôt.

## Vitesse

Pour l'essentiel, et comment écrire un programme rapide : [La vitesse](strengths.md#la-vitesse). Voici toutes les mesures.

Les mêmes programmes, écrits de la façon habituelle dans chaque langage et donnant la même réponse, sur le même ordinateur (Intel i5-1135G7, Ubuntu 26.04), un seul
à la fois, le meilleur de cinq essais, démarrage compris. L'avant-dernière ligne est la moyenne géométrique des rapports à Gallop.

| Secondes | Gallop | C | Rust | Java | C# | JavaScript | PHP | Python |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| [appels](../benchmarks/appels) de méthodes (`fib(40)`) | 0,16 | 0,14 | 0,24 | 0,39 | 0,42 | 0,95 | 5,24 | 8,95 |
| [arbres](../benchmarks/arbres) d'objets | 0,14 | 0,26 | 0,43 | 0,12 | 0,32 | 0,24 | 1,72 | 1,94 |
| [dictionnaire](../benchmarks/dictionnaire), 5 millions d'accès | 0,24 | 0,20 | 0,32 | 0,62 | 0,43 | 0,81 | 0,59 | 1,81 |
| lire et découper un [fichier](../benchmarks/fichier) | 0,14 | 0,10 | 0,10 | 0,50 | 0,21 | 0,62 | 1,01 | 0,40 |
| petites [fonctions](../benchmarks/fonctions) : `map`, `filter`, `sum` | 0,07 | – | 0,04 | 0,11 | 0,15 | 0,65 | 1,59 | 1,99 |
| produit de [matrices](../benchmarks/matrices) | 0,19 | 0,13 | 0,14 | 0,19 | 0,24 | 0,30 | 3,47 | 7,06 |
| [planètes](../benchmarks/planetes), calcul en réels | 0,11 | 0,10 | 0,07 | 0,15 | 0,14 | 0,21 | 4,46 | 7,86 |
| nombres [premiers](../benchmarks/premiers) | 0,15 | 0,15 | 0,16 | 0,20 | 0,18 | 0,22 | 1,25 | 1,57 |
| composer et découper un [texte](../benchmarks/texte) | 0,24 | – | 0,22 | 0,57 | 0,48 | 0,77 | – | 1,05 |
| [tri](../benchmarks/tri) de 3 millions d'entiers et de 500 000 objets | 0,10 | 0,49 | 0,19 | 0,38 | 0,51 | 1,90 | 1,54 | 2,02 |
| **en moyenne, sur les huit programmes écrits partout** | **1** | 1,15 | 1,19 | 1,84 | 1,87 | 3,26 | 12,7 | 17,7 |
| mémoire, en Mo, en moyenne sur ces huit | 21 | 18 | 23 | 130 | 50 | 134 | 91 | 49 |

Ces programmes sont dans [benchmarks/](../benchmarks), avec les options de chaque compilateur et les règles suivies : `make benchmarks` refait ce tableau en cinq minutes environ.
Celui-ci date du 30 décembre 2026, ordinateur branché, avec gcc 15.2, rustc 1.100, Java 26, .NET 10, Node 24, PHP 8.5 et Python 3.14.

Il faut lire ces chiffres avec prudence : ce sont dix petits programmes, écrits exprès. Gallop gagne sur C au tri parce que `t.sort()` y est meilleur que
`qsort`, et aux arbres parce que ses petits objets ont leur propre réserve : un programme C ou Rust écrit pour aller vite ferait mieux. C et Rust restent nettement devant
sur les matrices, où Gallop vérifie chaque indice, et pour lire un fichier ; C l'est un peu sur les dictionnaires, les planètes et les appels, où Gallop [vérifie chaque calcul](#des-calculs-vérifiés) et pas lui, Rust sur les planètes et les petites fonctions. Java va
un peu plus vite sur les arbres, grâce à son ramasse-miettes. Garder les [grandes places](#mémoire) déjà prises, au lieu de les rendre à Linux, demande en échange un peu de mémoire :
89 Mo pour le tri, contre 48 en C. L'ancien Gallop, qui [passait par GCC](#gallop-et-le-c), allait 4 % plus vite en moyenne sur ces dix programmes, le 27 décembre.

Ce qui y contribue, sans rien changer au langage :

- **Une valeur seulement lue n'est pas comptée.** Une variable `let`, un paramètre et les champs `let` que l'on atteint par eux ne peuvent pas disparaître
  pendant qu'on s'en sert : le compilateur n'ajoute donc ni ne retire de référence. Pour `var`, il compte, car l'objet peut être remplacé
  entre-temps, sauf s'il voit que [rien ne le peut](#des-références-que-lon-ne-compte-plus).
- **Les petits objets** ont leur [propre réserve de places](#mémoire).
- **Le tri** de 512 entiers, réels ou critères, ou davantage, se fait chiffre par chiffre (en base 256), sans comparer. Celui des textes compare d'abord leurs huit
  premiers octets, déjà sous la main. Il reste stable.
- **Un dictionnaire** garde un résumé de chaque clé à côté de sa place : la clé elle-même n'est presque jamais lue pour rien. Sa table est [toute petite](#dictionnaires-textes-et-fichiers).
  Il sait aussi où commencent ses éléments : retirer toujours le premier, comme dans une file d'attente, reste immédiat.
- **Un tableau** sait aussi où il commence : `removeAt(0)` et `insert(0, x)` sont immédiats, quelle que soit sa longueur. Au milieu, seul le côté le plus court se déplace.
- **`s = s + "x"` et `s = "${s}x"`** ajoutent à la fin de `s`, comme `s += "x"`, sans recopier le début. De même pour un champ, un élément et `d[k] = (d[k] ?? "") + "x"`.
- **Un `int[]` qui ne contient que des octets** est rangé sur un octet par nombre. Un tableau se partage : le compilateur suit donc tout ce qui peut mener au même, à travers
  les variables, les champs, les paramètres et les résultats, et ne le fait que s'il est sûr de tout ce qu'on y met. Avec `--debug`, tous restent ordinaires.
- **`map` et `filter`** réservent la place de leur résultat dès le départ. `filter` rend ce qui ne sert pas, si c'est plus de la moitié.
- **Un message dans un canal** est rangé dans le canal lui-même. Celui qui envoie et celui qui reçoit ont chacun leur verrou, et ne se gênent donc pas ; une tâche qui n'a
  rien à recevoir guette un court instant avant de s'endormir, car la réveiller prend bien plus de temps qu'un message.
- **Les textes connus d'avance** sont collés pendant la compilation : `"${NOM} ${VERSION}"` n'est qu'un seul texte si les deux sont des constantes. Comparer avec un
  texte écrit dans le programme se fait sur place.
- **Le code machine est retouché** avant d'être écrit : les petites fonctions sont recopiées à la place de leur appel, ce qui est connu d'avance est calculé, une
  division par un nombre connu devient une multiplication, et ce qui sert rarement est mis à l'écart.
- **Rien n'est refait pour rien.** Dans une boucle, ce qui donne la même chose à chaque tour (la longueur d'un tableau, une ligne de matrice, un champ, la vérification
  d'un indice qui ne change pas) est fait une fois, avant elle. Dans `(d[k] ?? 0) += 1`, une clé `int` ou `string` n'est cherchée qu'une fois. Une petite struct que la méthode garde
  pour elle vit dans des registres. Toutes les vérifications restent : un indice hors limites arrête le programme au même moment, après les mêmes affichages.
- **Une méthode qui finit par s'appeler elle-même**, comme `return 1 + longueur(n.suite);`, recommence à son début au lieu de s'appeler. De temps en temps, l'appel se
  fait vraiment : une récursion sans fin remplit donc toujours la pile, et s'arrête avec son message. Une petite méthode qui s'appelle plusieurs fois, comme `fib`,
  fait en plus une partie de ces appels [sur place](#les-appels-récursifs).
- Le compilateur retrouve les noms par des dictionnaires : le temps suit la taille du programme. Vérifier 16 000 méthodes prend un quart de seconde.

### Dictionnaires, textes et fichiers

Rien n'a changé dans le langage : les mêmes programmes vont plus vite. En millisecondes, sur le même ordinateur, au repos :

| | Avant | Maintenant |
|---|---:|---:|
| cinq millions de lectures dans un dictionnaire d'un million de clés | 316 | 218 |
| de même, avec mille clés | 98 | 29 |
| `texte.toUpper()`, sur 25 Mo de mots qui ont tous un accent | 130 | 25 |
| composer, découper et compter deux millions de mots | 308 | 228 |
| lire et découper un fichier d'un million et demi de lignes | 167 | 127 |
| trier trois millions d'entiers et 500 000 objets | 109 | 95 |
| Gallop se compile lui-même | 3 989 | 2 387 |

- **La table d'un dictionnaire tient deux fois moins de place** : quatre octets par case au lieu de huit. Une plus grande part reste à portée du processeur. Et chaque valeur suit sa clé : la mémoire apporte les deux à la fois.
- **Des clés qui se suivent**, comme 1, 2, 3, se dispersent mieux : presque chacune a sa case, et la trouve du premier coup.
- **`d[k] ?? 0`** ne demande plus deux fois si la clé existe. Le compilateur le voit partout où une réponse que l'on vient de ranger est redemandée aussitôt.
- **Les textes se lisent huit ou seize octets à la fois**, jusqu'au bout : pour trouver la fin d'une ligne, découper, comparer, chercher une clé, et changer la casse de « é », « à » ou « ç » en même temps que celle des autres lettres.
  Les morceaux d'un texte sans accent n'en ont pas non plus : leur longueur est connue sans la compter.
- **Un grand tableau demande de grandes pages à Linux** : 2 Mo au lieu de 4 Ko, au-delà de 4 Mo. Le processeur s'y retrouve plus vite. Linux les donne s'il en a.
- **Le compilateur relisait tous les appels déjà écrits** pour chaque petite boucle. Plus un programme était grand, plus c'était long.

**Ce qui n'ira pas plus vite.** Le produit de matrices reste derrière C, qui ne vérifie aucun indice. Une seule vérification coûte, celle de `b[k][j]` : chaque ligne d'un `double[][]` est un tableau à part, dont il faut lire la longueur. Les
autres vérifications ne coûtent rien, une fois mesurées. Pour `map` et `filter`, Rust reste devant car il ne fabrique aucun tableau entre les deux ; Gallop en fait un à chaque étape, et une fonction donnée à `map` peut donc sans
surprise afficher ou changer quelque chose.

### Cinq lenteurs corrigées

Ces cinq façons d'écrire, toutes naturelles, prenaient bien plus de temps ou de mémoire qu'il n'en faut. Rien n'a changé dans le langage : les mêmes programmes vont plus vite. Sur le
même ordinateur, au repos :

| | Avant | Maintenant |
|---|---:|---:|
| vider un tableau de 80 000 éléments avec `t.removeAt(0)` | 6 277 ms | 0,8 ms |
| `s = s + "x"`, 400 000 fois | 3 262 ms | 3 ms |
| un million de messages dans un canal | 300 ms | 45 ms |
| `t.map(...).filter(...).sum()`, 2 000 fois sur 10 000 nombres | 57 ms | 28 ms |
| lire un fichier de 83 Mo avec `for (let l in readLines(chemin)!)` | 285 Mo, 241 ms | 3 Mo, 165 ms |
| le même avec `for (let o in readBytes(chemin)!)` | 648 Mo, 253 ms | 1 Mo, 51 ms |
| le même, gardé dans une variable avec `readBytes` | 729 Mo | 81 Mo |
| le même avec `readFile` | 162 Mo, 127 ms | 81 Mo, 100 ms |
| le même, gardé dans une variable avec `readLines` | 285 Mo, 211 ms | 204 Mo, 200 ms |

Les deux premières prenaient quatre fois plus de temps quand la taille doublait. Les canaux restent environ deux fois plus lents que ceux de Rust, dont une seule
tâche peut recevoir. Les règles sont [plus haut](#vitesse) et dans [Fichiers et arguments](#fichiers-et-arguments).

### Des boucles plus régulières

Une même petite boucle prenait de 13 à 20 ms, selon l'endroit de l'exécutable où elle tombait. Ajouter une ligne ailleurs dans le programme pouvait donc la ralentir, sans que rien ne
l'explique. Deux choses y ont mis fin. En microsecondes, pour la même boucle placée à 32 endroits différents, la plus rapide et la plus lente :

| | Avant | Maintenant |
|---|---:|---:|
| compter ceux qui conviennent, dans un tableau tiré au hasard : `if (x > 500) { n++; }` | 2 900 à 3 742 | 575 à 576 |
| compter les voyelles d'un texte | 692 à 2 045 | 896 à 918 |
| chercher le plus grand | 289 à 376 | 289 |
| décaler les éléments d'un tableau | 599 à 774 | 599 à 626 |
| la suite de Collatz | 842 à 944 | 849 à 892 |
| le crible des nombres premiers | 458 à 535 | 461 à 522 |

- **Une petite boucle commence à une adresse ronde.** Le processeur lit les instructions par paquets de 32 octets. Une boucle à cheval sur un paquet de trop en demande un de plus à
  chaque tour. Le compilateur la décale alors de quelques octets, qui ne font rien. L'exécutable grossit de 1 à 3 %. Jusqu'au 29 décembre 2026, une fois sur deux, selon la taille des
  textes du programme, l'ensemble était décalé de 16 octets et ces boucles tombaient de travers : chercher le plus grand pouvait alors prendre un tiers de temps en plus.
- **Une addition sous condition se fait sans saut.** Pour `if (c) { n++; }`, le processeur parie sur la réponse avant de la connaître, et se tromper lui coûte cher. Le compilateur
  ajoute maintenant 1 ou 0. Il fait de même pour `n += x`, `n--` et deux conditions réunies par `&&` ou `||`.
- **Ce n'est pas toujours mieux.** Si la réponse est presque toujours la même, le pari est gagné d'avance, et compter ainsi prend jusqu'à deux fois plus de temps. Si elle est
  imprévisible, c'est près de six fois moins. Une simple égalité, comme `x == 3`, est rarement vraie : elle garde son saut.

### Deux nombres à la fois

Un registre du processeur fait pour les nombres à virgule a de la place pour deux nombres, et une seule instruction calcule alors sur les deux. Le compilateur s'en sert pour les petites boucles qui
parcourent des tableaux, entiers ou à virgule. Rien n'est à écrire :

```gallop
method melange(a: double[], b: double[], c: double[]) {
    for (let i in 0..<a.length) { c[i] = a[i] * 0.3 + b[i] * 0.7; }
}
```

En millisecondes, sur le même ordinateur, branché et au repos, pour 20 millions d'éléments, ou 8 millions pour la ligne de matrice :

| | Avant | Maintenant | C, `gcc -O2` | C, `gcc -O3` | C, `clang -O2` |
|---|---:|---:|---:|---:|---:|
| additionner des entiers, `s += x` | 7,1 | 2,1 | 7,1 | 3,5 | 2,1 |
| `c[i] = a[i] * 0.3 + b[i] * 0.7` | 12,8 | 5,2 | 11,1 | 6,3 | 5,2 |
| `c[i] += a[i] * 0.001` | 16,1 | 5,0 | 9,1 | 6,0 | 4,9 |
| `c[i] *= 0.999` | 9,9 | 2,3 | 6,5 | 3,5 | 2,3 |
| `f[i] = e[i] + f[i] * 2`, en entiers | 11,2 | 4,4 | 7,7 | 7,8 | 4,8 |
| `c[i] = sqrt(a[i])` | 28,1 | 14,4 | 28,0 | 14,4 | 14,4 |
| remplir, `f[i] = 7` | 4,8 | 1,3 | 2,7 | 1,4 | 1,4 |
| une ligne de matrice, `k[i][j] += x * h[m][j]` | 12,4 | 1,9 | 2,9 | 1,4 | 1,9 |
| additionner des nombres à virgule, `s += x` | 19,2 | 19,2 | 19,2 | 19,2 | 19,3 |

C ne vérifie aucun indice. Gallop les vérifie tous, en une fois, avant de commencer. Ces mesures datent du 29 décembre ; depuis, les additions et les multiplications d'entiers sont
[vérifiées aussi](#des-calculs-vérifiés), et leurs boucles prennent un cinquième à deux fois plus de temps. Celles des nombres à virgule n'ont pas changé.

- **Les réponses sont exactement les mêmes**, au dernier chiffre près. Une somme de nombres à virgule dépend de l'ordre où on les ajoute : elle reste donc faite un par un, comme en C et en Rust.
  Une somme d'entiers n'en dépend pas.
- **Les arrêts aussi.** La nouvelle boucle s'arrête avant le premier indice qui sortirait d'un tableau. La boucle de départ, gardée telle quelle, fait les derniers tours, et c'est elle qui arrête
  le programme au bon endroit, avec le bon message.
- **Deux fois le même tableau.** Dans `t[i] += t[i - 1]`, chaque tour attend le précédent : rien ne change. Si cela dépend des tableaux que reçoit la méthode, leurs adresses sont
  comparées avant de commencer.
- **Quelles boucles ?** Celles qui n'ont ni `if`, ni appel qui reste un appel, et qui avancent d'un en un : `for (let x in t)`, `0..<n`, `0..n - 1`, `1..n`, ou un `while` qui en fait autant.
  Pas `by 2`. Les octets gardent aussi leur boucle, de même qu'une division ou une multiplication entre deux entiers inconnus.
- **Sans rien demander de plus au processeur** : ces instructions existent sur tous ceux où Gallop fonctionne. D'autres vont par quatre ou par huit, mais un ordinateur un peu ancien ne les a pas.

**`0..n - 1` va maintenant aussi vite que `0..<n`** : 0,13 ns par élément au lieu de 0,54 pour `b[i] = a[i] * 0.5 + 1.0`. Le dernier tour se reconnaissait avant d'avancer, car la dernière
valeur peut être le plus grand des entiers, et cela coupait la boucle en deux morceaux. Elle avance maintenant d'abord, puis compare à ce qui suit la dernière valeur : c'est juste aussi au bout
des entiers, où ce nombre est le plus petit de tous.

**Et avec un `if` ?** En centièmes de nanoseconde par élément, pour des nombres tirés au hasard :

| | Gallop | C, `gcc -O2` | C, `gcc -O3` |
|---|---:|---:|---:|
| le plus grand de nombres à virgule | 57 | 139 | 133 |
| le plus grand d'entiers | 40 | 74 | 71 |
| additionner les entiers plus grands que 50 | 89 | 77 | 74 |
| compter les nombres à virgule plus grands que 50 | 101 | 67 | 33 |
| mettre à zéro les nombres à virgule plus petits que 10 | 79 | 71 | 34 |
| `b[i] = if (a[i] > 50.0) 50.0 else a[i]` | 166 | 54 | 43 |

Ces boucles restent faites un tour à la fois. Pour les entiers, il n'y a rien à gagner : le processeur ne sait pas en comparer deux d'un coup sans instructions plus récentes. Pour les nombres à
virgule, on irait deux à quatre fois plus vite, mais dans des boucles que les programmes écrits en Gallop jusqu'ici n'ont presque jamais.

Une autre cause de lenteur a disparu en chemin : écrire dans un tableau de nombres obligeait à relire où commencent les lignes d'un `double[][]`, au cas où l'on viendrait de les changer. Un
nombre ne peut pas prendre la place de l'adresse d'une ligne : le compilateur le sait maintenant.

`tests/ok/par_deux.gp` et [tests/hasard_paires.py](../tests/hasard_paires.py) comparent ces boucles à celles de `--debug`, où rien n'est amélioré.

### Des calculs vérifiés

Un `int` [trop grand](#un-nombre-trop-grand) arrête le programme. Regarder chaque addition a un prix, et le compilateur en paie le moins possible :

- **Ce qui ne peut pas dépasser n'est pas regardé** : le compilateur cherche entre quels nombres reste chaque côté du calcul, dans tout le programme. Voir [Ce qui ne peut pas dépasser](#ce-qui-ne-peut-pas-dépasser).
- **Une seule instruction** suit les autres calculs. Elle ne saute que si le nombre est trop grand, ce que le processeur devine sans se tromper ; le message est mis à l'écart, loin du code utile.
- **Les petites boucles** restent faites [deux éléments à la fois](#deux-nombres-à-la-fois). Un passage très court regarde d'abord si tous les nombres du tableau sont assez petits, moins de
  68 milliards en général : rien ne peut alors dépasser. S'il y en a un plus grand, la boucle de départ fait tout, un nombre à la fois, et s'arrête au bon endroit.
- **Une récursion** dont le compilateur [change l'ordre des additions](#les-appels-récursifs) compte combien de fois elle dépasse, dans un sens et dans l'autre : si cela s'annule, la réponse est juste.

En millisecondes, sur le même ordinateur, branché et au repos, avant et depuis :

| | Sans vérifier | En vérifiant |
|---|---:|---:|
| `fib(40)`, 331 millions d'appels | 137 | 153 |
| Ackermann, `ack(3, 10)`, quatre fois | 157 | 182 |
| additionner vingt fois un arbre d'un million d'objets | 80 | 81 |
| `return n + somme(n - 1);`, 400 millions d'appels | 217 | 310 |
| la suite de Collatz, pour un million et demi de nombres | 379 | 437 |
| `s += x`, 300 millions d'éléments | 76 | 93 |
| `t.sum()`, 300 millions d'éléments | 34 | 50 |
| `s += a[i] * b[i]`, 240 millions d'éléments | 131 | 175 |
| `c[i] = a[i] + b[i]`, 300 millions d'éléments | 54 | 109 |
| `c[i] = a[i] * 2 - 1`, 300 millions d'éléments | 53 | 96 |

Dans une petite boucle qui calcule plusieurs indices par tour, c'est davantage. Voici deux programmes entiers, tels quels, puis avec `wrap(...)` autour de ces calculs, et ce que met Rust sans vérifier, puis en vérifiant :

| | Gallop | avec `wrap` | Rust | en vérifiant |
|---|---:|---:|---:|---:|
| flouter une image de 1 500 sur 1 000, six fois | 50 | 40 | 25 | 44 |
| la même, dont la taille est dans les champs d'un objet | 74 | 45 | | |
| résoudre un sudoku difficile | 1 084 | 1 103 | 1 279 | 1 264 |

Ce sont les pires cas : des boucles qui ne font rien d'autre. Sur les dix programmes [mesurés plus haut](#vitesse), neuf vont comme avant, à 2 % près, et `appels` met 12 % de temps en plus. Un langage qui
vérifie ses calculs paie toujours quelque chose : Rust peut le faire aussi, et `fib` lui prend alors 50 % de temps en plus, une somme 95 %. Le compilateur de Gallop, écrit en Gallop, met 2 % de plus.

Les nombres à virgule n'ont rien à vérifier, et vont exactement comme avant. `wrap(...)` retire toute vérification, et redonne donc à une boucle d'entiers toute sa vitesse.

### Ce qui ne peut pas dépasser

Dans une grille rangée ligne après ligne, chaque case demande une multiplication et une addition, donc deux vérifications. Le plus souvent, elles ne servent à rien :

```gallop
method(int) somme(grille: int[], largeur: int, hauteur: int) {
    var total = 0;
    for (let y in 0..<hauteur) {
        for (let x in 0..<largeur) { total += grille[y * largeur + x]; }    // y * largeur + x n'est plus vérifié
    }
    return total;
}

method main() { println(somme([0; 1500 * 1000], 1500, 1000)); }
```

`somme` ne reçoit que 1 500 et 1 000. `y` va donc de 0 à 999, `x` de 0 à 1 499, et l'indice n'atteint jamais un million et demi : le compilateur retire ses deux vérifications. `total`, lui, reste vérifié,
car les nombres de la grille peuvent être n'importe quoi. Voici ce qui lui dit entre quels nombres reste une valeur :

- **Une boucle.** Dans `for (let i in 1..n)`, i va de 1 à n.
- **Un test.** Après `if (n < 81)`, n vaut 80 au plus. Après `t[i]`, i est plus petit que la longueur de t, sinon le programme se serait arrêté.
- **Le calcul lui-même.** `n % 9` va de -8 à 8, `n & 255` de 0 à 255.
- **Tous les appels d'une méthode**, où qu'ils soient dans le programme, et tout ce qu'elle renvoie. Si elle sert aussi de valeur, comme dans `t.map(somme)`, ou si elle passe par une interface, elle peut recevoir
  n'importe quoi.
- **Un tableau constant.** Avec `let POIDS = [1, 2, 1];` en dehors des méthodes, `POIDS[k]` va de 1 à 2.
- **Le temps.** Un compteur qui n'avance que de 4 au plus à la fois mettrait près de deux ans à atteindre 2^61 : `compteur++` n'est jamais vérifié.

**Ce qui vient d'ailleurs reste inconnu** : un champ, un élément d'un tableau, un fichier, le clavier. Le calcul est alors vérifié comme avant. Quand la taille d'une image est dans un champ, on peut la
limiter soi-même, dans une variable :

```gallop
class Image {
    let largeur: int; let hauteur: int;
    let points: int[];

    method(int) somme() {
        let l = largeur; let h = hauteur;
        if (l > 100_000 || h > 100_000) { return 0; }
        var total = 0;
        for (let y in 0..<h) { for (let x in 0..<l) { total += points[y * l + x]; } }    // l'indice n'est plus vérifié
        return total;
    }
}
```

**Rien ne change dans le programme.** Un calcul qui dépasse s'arrête au même endroit, avec le même message. Au moindre doute, la vérification reste, et `--debug` les garde toutes. Avant et depuis, en
millisecondes :

| | Avant | Maintenant |
|---|---:|---:|
| flouter une image de 1 500 sur 1 000, six fois | 116 | 50 |
| la même, dont la taille est dans les champs d'un objet | 122 | 74 |
| la même encore, avec un test comme ci-dessus | 122 | 57 |
| résoudre un sudoku difficile | 1 733 | 1 084 |
| lire un million et demi de cases par `y * largeur + x` | 2,5 | 1,5 |

Les dix programmes [mesurés plus haut](#vitesse) n'y gagnent rien : ils calculent peu d'indices. Deux autres retouches comptent aussi. Un nombre lu dans un tableau constant à une place connue est calculé
d'avance : dans le flou, multiplier par `POIDS[0]`, qui vaut 1, ne demande plus rien. Et une méthode appelée à un seul endroit y est recopiée même si elle est assez longue, puisqu'elle n'existe alors plus
ailleurs ; le sudoku en profite. Compiler demande 4 % de temps en plus.

Une limite fausse retirerait une vérification utile, et le programme donnerait un nombre faux sans rien dire. [m_random_ranges.gp](../compiler/m_random_ranges.gp) invente donc des programmes, les suit pas
à pas en notant toutes les valeurs qui passent, et regarde si le compilateur les avait bien prévues. Il a trouvé une faute dans la première écriture de cette étape, corrigée aussitôt, puis plus aucune en
plus d'un million de programmes. Pour savoir s'il voit bien les fautes, on en a aussi mis 30 exprès, une par une : il en a trouvé 29, et la dernière ne changeait rien. 
### Des références que l'on ne compte plus

Chaque objet, texte ou tableau sait combien de variables et de champs le désignent : à zéro, il disparaît. Voir [la mémoire](#mémoire). Dans une boucle, ce compte coûtait parfois plus cher que le
travail lui-même :

```gallop
class Point { var x: double; var vx: double; }

method avance(points: Point[], dt: double) {
    for (let p in points) { p.x += p.vx * dt; }
}
```

`p` ajoutait 1 au compteur du point, puis le retirait à la fin du tour. Or le tableau garde déjà ce point, et rien dans la boucle ne peut l'en retirer : le compilateur le voit, et ne compte plus.
En centièmes de nanoseconde par élément :

| | Avant | Maintenant |
|---|---:|---:|
| avancer chaque objet, comme ci-dessus | 121 | 70 |
| garder le plus grand, `if (p.x > grand.x) { grand = p; }` | 139 | 62 |
| deux voisins, `t[i - 1]` et `t[i]` | 226 | 111 |
| la longueur de chaque texte | 124 | 75 |
| additionner de petits tableaux de quatre nombres | 317 | 200 |
| des objets, ou `null` | 109 | 84 |
| suivre une chaîne, `p = p.suivant` | 170 | 150 |

- **Rien ne change dans le programme** : chaque objet disparaît au même moment, et les [destructeurs](#destructeurs) se lancent dans le même ordre.
- **Quand ?** Une référence n'est plus comptée si, tant que la variable la tient, rien ne peut en retirer une autre ni regarder un compteur. Dès qu'une méthode qui change quelque chose est appelée,
  ou qu'un objet est remplacé dans un tableau ou un champ, tout reste compté.
- **Les chemins sont tous suivis** : `if`, `break`, boucles l'une dans l'autre, variable qui passe d'un objet à un autre. Au moindre doute, on compte.

[compiler/m_random_counts.gp](../compiler/m_random_counts.gp) invente des fonctions, dont beaucoup sont fausses exprès, et les suit pas à pas avant et après cette étape : les compteurs doivent être
les mêmes partout où l'on peut les voir. [tests/hasard_comptes.py](../tests/hasard_comptes.py) fait de même avec des programmes entiers, où des objets disparaissent au milieu des boucles.

### Objets, tableaux et textes

En millisecondes, sur le même ordinateur, branché et au repos, le meilleur de vingt essais :

| | Avant | Maintenant | Rust |
|---|---:|---:|---:|
| cinquante fois, une chaîne de 100 000 objets : la créer, la lire, l'oublier | 144 | 32 | 124 |
| 20 millions de `t.push(i)`, un million par tableau | 44 | 34 | 25 |
| les mêmes, vingt par tableau | 77 | 58 | 130 |
| 5 millions de `s += "x"` | 33 | 10 | 11 |
| 5 millions de `s += 'x'` | 35 | 10 | 4 |
| 5 millions de `s += "bonjour "` | 41 | 27 | 23 |
| `texte.replace("texte", "mot")`, 100 000 fois dans 3 Mo, dix fois | 37 | 21 | 19 |

- **Un objet qui disparaît emmène ce qu'il était seul à garder.** Il l'effaçait depuis l'intérieur de son propre effacement, et ainsi de suite, de plus en plus loin dans la pile. Le dernier de
  ses champs est maintenant effacé après lui : une longue chaîne disparaît maillon par maillon, en 3 ns chacun au lieu de 27. L'ordre des [destructeurs](#destructeurs) n'a pas changé.
- **Ajouter à la fin** d'un texte ou d'un tableau vérifie seulement qu'il reste de la place. Le reste, agrandir ou recopier un texte partagé, est mis à l'écart. Un court texte écrit dans le programme
  s'ajoute en une seule fois, sans parcourir ses lettres.
- **`replace`, `contains`, `indexOf` et `split`** cherchent à plusieurs places à la fois, par la première et la dernière lettre du mot : huit alors, [trente-deux](#de-petites-boucles-et-des-textes-plus-légers) depuis. `replace` connaît aussi la longueur de sa réponse sans la compter.
- Rust reste devant pour ajouter une lettre seule ou remplir un très grand tableau.

### De petites boucles, et des textes plus légers

En millisecondes, sur le même ordinateur, branché et au repos, le meilleur de plusieurs essais :

| | Avant | Maintenant | Rust |
|---|---:|---:|---:|
| le jeu de la vie, où deux petites boucles comptent les voisins de chaque case | 629 | 243 | 327 |
| flouter une image de 1 500 sur 1 000, six fois | 217 | 50 | 25 |
| résoudre un sudoku difficile | 2 462 | 1 084 | 1 279 |
| chercher 200 mots absents dans un texte de 2,8 Mo | 79 | 20 | 19 |
| `m.contains("99")`, quatre millions de fois sur de petits mots | 37 | 29 | 19 |
| `m.startsWith("mot1")`, de même | 25 | 15 | 8 |
| un tableau de deux millions de petits textes, en Mo | 139 | 109 | 109 |

- **Une petite boucle dont on connaît le nombre de tours disparaît.** Le compilateur écrit ses tours l'un après l'autre : dans `for (let a in -1..1)`, `a` vaut -1, puis 0, puis 1, et tout ce qui en dépend se
  calcule d'avance. Il le fait jusqu'à neuf tours, si l'ensemble reste court. Une boucle de `main` qui n'est dans aucune autre ne se fait qu'une
  fois : elle reste telle quelle.
- **Rien ne change dans le programme.** `break`, `continue`, `return`, un indice hors limites ou un nombre trop grand font la même chose au même tour. Avec `--debug`, la boucle reste une boucle, que l'on suit
  tour par tour.
- **Une recherche regarde trente-deux places à la fois**, dans `contains`, `indexOf`, `replace` et `split`. Avant, c'était huit. Sur de petits mots, où il y a peu de places à regarder, le gain est plus petit, et Rust reste devant.
- **Le flou et le sudoku** gagnent une partie de leur temps ici, et le reste à ne plus vérifier [ce qui ne peut pas dépasser](#ce-qui-ne-peut-pas-dépasser). Rust floute encore deux fois plus vite, surtout parce qu'il ne vérifie aucune addition : quand on le lui demande, il met 44 ms.
- **Un texte prend 16 octets de moins en mémoire** : 25 de plus que ses lettres, arrondis à 16, au lieu de 41. En échange, un seul texte ne peut pas dépasser 4 Go. Voir [Mémoire](#mémoire).

[tests/hasard_tours.py](../tests/hasard_tours.py) invente des programmes pleins de petites boucles et les compare à `--debug`. `tests/ok/cherche_au_hasard.gp` et `tests/ok/accents_au_hasard.gp` font de même pour les textes,
avec une recherche faite lettre par lettre et un tableau de caractères.

### Sinus, logarithmes, et nombres en texte

En milliardièmes de seconde par calcul, la boucle comprise, sur le même ordinateur, branché et au repos :

| | Avant | Maintenant | Rust |
|---|---:|---:|---:|
| `sin(x)`, `cos(x)` | 29 | 12 | 8 |
| `sin(x)` d'un angle de plus de 400 000 | 76 | 15 | 9 |
| `tan(x)` | 75 | 24 | 10 |
| `atan2(y, x)` | 37 | 15 | 10 |
| `exp(x)` | 18 | 11 | 5 |
| `log(x)` | 25 | 12 | 4 |
| `pow(x, 1.7)` | 60 | 31 | 13 |
| `"${x}"`, un `double` au hasard entre 0 et 1 | 233 | 66 | – |
| de même, un nombre à deux décimales | 41 | 44 | – |
| de même, un nombre presque nul, comme `1e-310` | 10 367 | 102 | – |
| 500 000 `double` en texte, en millisecondes | 100 | 27 | 55 |
| 2 millions d'`int` en texte, en millisecondes | 48 | 41 | 33 |

- **Un calcul rapide qui connaît ses limites.** Gallop calculait toujours avec deux nombres par étape, le résultat et ce que l'arrondi a perdu, pour que le dernier chiffre soit juste.
  Il fait d'abord un calcul plus simple, dont il connaît la plus grande erreur possible. Si le résultat s'arrondit pareil avec cette erreur en plus et en moins, il est sûr. Sinon,
  une fois sur vingt-cinq environ, il recommence comme avant.
- **Les réponses n'ont pas changé.** Sur 450 millions de calculs, une centaine diffère d'avant, sur le tout dernier chiffre, et c'est chaque fois la nouvelle réponse qui est juste.
  Comparées à un calcul fait à part sur 300 bits, environ une réponse sur dix mille est le nombre voisin de la meilleure, jamais plus loin.
- **Rust reste devant** : il se contente d'une réponse un peu moins sûre, et se sert d'instructions que tous les processeurs n'ont pas.
- **Un nombre à virgule s'écrit avec le moins de chiffres possible**, assez pour être relu tel quel. Il fallait essayer 15 chiffres, puis 16, puis 17. Trois multiplications suffisent
  maintenant pour trouver le bon, par la méthode de Raffaello Giulietti. Les textes sont les mêmes, sauf pour quelques puissances de deux qui avaient un chiffre de trop : 2 puissance 122
  s'écrit `5.316911983139664e+36`, et non plus `5.3169119831396635e+36`.
- **Un nombre à virgule écrit dans le programme** reste dans ses données, où le calcul le lit directement. Il ne prend un registre que pour servir dans une boucle, s'il en reste un.

`tests/ok/calcul_precis.gp` et `tests/ok/nombres_courts.gp` gardent les cas les plus difficiles. Leurs réponses ne viennent pas de Gallop.

### Les appels récursifs

Une méthode qui s'appelle elle-même passe presque tout son temps à s'appeler. Le compilateur en évite le plus possible, sans rien changer à ce qu'elle fait. En millisecondes, sur
le même ordinateur, sur batterie :

| | Gallop, avant | Gallop | C | Rust | Java | JavaScript |
|---|---:|---:|---:|---:|---:|---:|
| `fib(38)` | 125 | 70 | 81 | 115 | 187 | 469 |
| Ackermann, `ack(3, 10)` | 217 | 55 | 43 | 175 | 180 | 400 |
| additionner dix fois un arbre d'un million d'objets | 107 | 34 | 27 | 77 | 41 | 133 |
| Hanoï, 25 disques | 66 | 68 | 19 | 82 | 57 | 269 |

- **Le dernier appel devient une boucle**, même s'il y en a d'autres avant lui : dans `return fib(n - 1) + fib(n - 2);`, seul le premier reste un appel. Il est fait sur place,
  plusieurs fois : chaque copie est une boucle dans l'autre. Entre nombres à virgule, l'ordre des additions change le résultat : ces additions-là ne bougent pas.
  Ces mesures datent d'avant la [vérification des calculs](#des-calculs-vérifiés), qui ajoute un dixième à `fib` et à Ackermann.
- **Ce n'est pas toujours mieux.** Chaque boucle garde pour elle ce qui sert encore après l'appel. S'il y a plus de deux valeurs, comme les piquets de Hanoï, ou si la méthode parcourt des
  objets en mémoire, elle est seulement recopiée en elle-même, comme avant. Cette règle vient de mesures sur 34 récursions ; aucune n'est devenue nettement plus lente. À Hanoï, C fait mieux parce que
  GCC remarque que les piquets ne servent à rien dans ce calcul, et les retire.
- **Un objet prend sa place avant ceux qu'il contient.** Pour `Noeud { gauche: arbre(n - 1), droite: arbre(n - 1) }`, les objets se suivent alors en mémoire dans l'ordre où on les parcourt. Les
  valeurs sont calculées dans le même ordre qu'avant, et personne ne voit l'objet avant qu'il soit rempli ; si une erreur survient, sa place est rendue. En échange, une longue chaîne construite
  ainsi, un appel par maillon, remplit la pile vers 370 000 maillons au lieu de 650 000.
- **Un morceau de code se place là où il mène**, et un calcul qui vient de donner 0 ou un nombre négatif n'est pas comparé à 0 une seconde fois. Cela sert à toutes les méthodes.

`tests/ok/recursions.gp` compare ces réponses à celles de l'ancienne version ; `m_random.gp` invente de petites fonctions qui s'appellent une à trois fois, avec des additions, des tests et des
écritures entre leurs appels.

## De vrais programmes

### Mon budget

« Mon budget » (`applications/budget`) note ce que l'on gagne et ce que l'on dépense, et montre où part l'argent. Il compte environ 1 100 lignes de Gallop, sans une
ligne de C, et sert de banc d'essai au langage. Ses éléments de fenêtre, ses graphiques, ses montants en français, ses relevés et son enregistrement sont dans des [bibliothèques](#les-bibliothèques).

![Un mois de Mon budget](budget.png)

Ce qu'il fait des possibilités du langage :

- **Les montants sont des `int`**, en centimes : aucune addition ne perd un centime. La bibliothèque `french` les lit et les écrit en français.
- **Le fichier** est du [JSON](#json) lisible, confié au paquet [documents](https://gallop-packages.darklash.fr/documents) : il est remplacé d'un coup, la version d'avant la séance reste
  dans `budget.json.ancien`, et un fichier illisible n'est jamais écrasé.
- **L'année** est dessinée par le paquet [charts](https://gallop-packages.darklash.fr/charts) : la souris montre les montants d'un mois, et un clic l'ouvre.
- **Annuler** garde le budget entier en JSON avant chaque changement ; `change("...", () => { ... })` reçoit le changement à faire.
- **Les tests** du fichier et des opérations sont à côté du code. `tests/applications.gp` joue en plus une séance entière au clavier et à la souris.

- **Importer et exporter** passent par la boîte de dialogue du système ; un relevé en `.csv` a une ligne par opération : `date;libellé;montant`.

L'écrire a montré des manques, comblés depuis :

- Dans le langage : `if (let limite = c.limite)`, `operation with { jour: suivant }`, `method(string) DateTime.nomDuMois()` et `texte.all(c => ...)`.
- Dans ce qui l'accompagne : `replaceFile`, `clear()` sur un tableau et un dictionnaire, `waitForInput`, `wasTyped`, `focusField`, `isTyping`, `textHeight`, Maj+Tab entre
  deux champs, la sélection dans un champ, `chooseFile`, des formes pleines dessinées deux fois plus vite, et avec deux fenêtres, la seconde qui perdait ce que l'on y
  tapait.

### Mes photos

« Mes photos » (`applications/photos`) range un dossier de photos par année et par mois, et trouve celles qui sont en double. Il compte environ 1 500 lignes de Gallop,
tests compris, sans une ligne de C.

![L'année 2026 dans Mes photos](photos.png)

- **La date de prise de vue** est lue octet par octet dans le fichier, par `exif.gp` : JPEG, PNG, WebP, HEIC et fichiers bruts des appareils. À défaut, elle vient du nom
  (`IMG_20261225_183005.jpg`). La date du fichier ne sert jamais : c'est souvent celle d'une copie. Une photo sans date va dans « Sans date ».
- **Les tâches** font tout ce qui est long : lire le dossier, chercher les doublons, ranger, charger les images. Chacune raconte ce qu'elle fait dans un `Channel`, que la
  fenêtre vide à chaque image sans jamais attendre. 6 000 photos se lisent en trois secondes sur un disque rapide, et la fenêtre répond
  pendant ce temps.
- **Les doublons** ont la même taille, puis la même empreinte, calculée par `parallelMap`. Avant d'en mettre un à la corbeille, les deux fichiers sont relus et comparés
  octet par octet.
- **Rien n'est perdu** : ranger copie, sauf si l'on demande de déplacer ; un nom déjà pris devient `photo (2).jpg` ; Ctrl+Z défait un déplacement ; et ce qui est jeté va
  dans la corbeille du bureau.
- **Un dossier peut être piégé** : lien qui revient en arrière, dossier interdit, nom qui n'est pas du texte, fichier vide, ou « tube » que l'on attendrait pour toujours.
  Il est lu quand même, et le nombre de ce qui n'a pas pu l'être est dit.

L'écrire a ajouté `fullPath`, `loadImage(chemin, largeur, hauteur)`, la date gardée par `copyFile`, et dans la bibliothèque `elements`, la barre d'avancement et la liste en grille. Trois gênes ont aussi changé le langage : `mot == "PNG"` quand `mot` peut être
`null`, `?.` écrit une seule fois, et les tableaux constants dont on ne compte plus les valeurs.

### Ma maison

« Ma maison » (`applications/maison`) dessine le plan d'une maison à la souris, s'y promène en 3D et en tire des photos. Elle compte environ 3 600 lignes de Gallop, tests
compris : c'est le plus grand de ces programmes.

![Le plan d'une maison dans Ma maison](maison.png)

- **Une pièce n'est écrite nulle part.** Le fichier ne contient que des murs, et `plan.gp` en retrouve les pièces : il suit les murs en tournant toujours du même côté, et chaque tour
  fermé en est une. Déplacer un mur suffit donc à changer les deux pièces qu'il sépare. Un nom et une couleur tiennent à un point de la pièce, et la suivent.
- **Tout est en centimètres entiers**, sauf ce qui tourne : deux murs qui se touchent ont exactement le même coin.
- **Un meuble est décrit une seule fois**, par quelques blocs. Vus d'en haut, ils font son dessin sur le plan ; en 3D, le meuble lui-même.
- **Le soleil** est calculé pour la ville, le jour et l'heure, à une fraction de degré : le matin, il entre bien par les fenêtres de l'est.
- **La photo** suit la lumière avec `trace()`, du dossier `scene/` de ce programme, qui parle lui-même à la carte graphique. Une petite image d'essai mesure d'abord combien il en faut, comme un appareil
  photo ; puis la grande avance par morceaux d'un vingtième de seconde, et la fenêtre répond toujours.
- **Annuler** revient à une copie entière de la maison : `fromJson<Maison>(toJson(maison))`. Un objet de quelques milliers de caractères se copie bien plus vite qu'une image ne se dessine.

![Le salon de cette maison, le soir](maison-soir.jpg)

L'écrire a corrigé la souris des fenêtres : tirer vite un mur partait d'un endroit où l'on n'avait pas appuyé,
parce que seule la dernière place de la souris était retenue. Chaque clic a maintenant [la sienne](#clavier-et-souris).

### Mes échecs

« Mes échecs » (`applications/echecs`) joue aux échecs contre l'ordinateur, à sept niveaux. Il compte environ 2 400 lignes de Gallop, tests compris. C'est lui qui demande le plus au processeur : au niveau
Maître, il regarde pendant huit secondes environ un million de positions par seconde.

![Une partie contre l'ordinateur](echecs.png)

- **L'échiquier est un `int[]` de 128 places**, 16 par rangée, dont la moitié gauche est la vraie. Une pièce sort de l'échiquier quand `place & 0x88` n'est pas 0 : un seul calcul le dit, sans rien
  comparer. Un coup tient lui aussi dans un seul `int` : d'où, vers où, et ce qu'il a de spécial. Jouer un coup ou le reprendre ne crée donc aucun objet.
- **Les règles se vérifient en comptant** : combien de suites de coups y a-t-il depuis cette position ? Les réponses sont connues, jusqu'à 15,8 millions, et la moindre règle oubliée les change.
- **Il regarde de plus en plus loin**, et garde le meilleur coup trouvé si le temps s'arrête. Une réponse qui réfute déjà un coup dispense de regarder les autres, et les positions déjà
  vues, par d'autres chemins, sont retenues dans une table de 262 144 cases.
- **La recherche est une [tâche](#tâches)**, qui travaille sur sa copie de la position. Elle raconte où elle en est dans un [canal](#se-parler--les-canaux), que la fenêtre lit sans l'attendre ; un nouveau coup ou un
  coup repris l'arrête avec `cancel()`.
- **Une seule tâche cherche à la fois.** Trois de plus, qui se disent ce qu'elles trouvent, regardaient deux fois et demie plus de positions, mais presque toujours les mêmes : elles n'allaient guère plus loin
  dans le même temps. Elles ont été retirées.
- **Les pièces sont dessinées** par le programme, et le bruit du bois calculé : il n'emporte ni image ni son.

L'écrire a corrigé un [avertissement](#ce-que-gallop-trouve-étrange) : retirer un élément pour le remettre au début du même tableau, pendant qu'on le parcourt, ne fait rien sauter, et Gallop ne le signale plus.

### Mon site

« Mon site » (`applications/site`) fait un site web à partir de textes `.md`, et le montre dans le navigateur pendant que l'on écrit. Il compte environ 800 lignes de
Gallop, tests compris. C'est le premier de ces programmes sans fenêtre : du texte, des dossiers et un serveur web.

![Le guide de Gallop dans Mon site](site.png)

- **Cette documentation est un de ses sites**, [en ligne](https://d4emondev.github.io/Gallop-Language/) : `docs/index.md` et `docs/site.txt` suffisent. `make site` le fait sur
  son ordinateur ; à chaque envoi, GitHub construit Gallop, puis le site, avec [site.yml](../.github/workflows/site.yml). `tests/applications.gp` la refait à chaque fois, et refuse un lien cassé.
- **Lire un texte** est le travail du paquet [markdown](https://gallop-packages.darklash.fr/markdown), né de ce programme : il en tire un `enum Block` (titre, liste, tableau...) dont certains cas
  contiennent d'autres blocs, puis l'écrit avec un `match`. `ecrivain.gp` hérite de sa classe `HtmlWriter` et n'en change que ce qui est propre au site : les adresses, les espaces du
  français et les couleurs du code.
- **L'aperçu** relit tout le dossier à chaque question du navigateur, plus de deux fois par seconde, et compare le contenu : deux dictionnaires avec `!=`. Rien n'est
  donc manqué, quel que soit l'éditeur.
- **Un lien cassé est dit** avec son fichier et sa ligne : page, image, ou titre qui n'existe pas.
- **Rien d'autre n'est remplacé** : le site est préparé dans un dossier provisoire, puis prend la place de l'ancien, seulement si celui-ci porte la marque du programme.

`deleteWholeFolder`, `moveFolder`, `listAllFiles`, `createTempFolder` et `?? return` y servent tous. Trois gênes étaient restées, qui ont chacune fait naître quelque chose :

- dans un `match` qui donne une valeur, un cas ne pouvait pas avoir plusieurs lignes : d'où [`give`](#un-cas-sur-plusieurs-lignes) ;
- la feuille de style, le modèle de page et le site de départ étaient de longs textes entre `"""`, sans couleurs dans l'éditeur : ce sont maintenant de vrais fichiers, dans
  `allure/` et `depart/`, que l'exécutable [emporte](#emporter-des-fichiers) ;
- ouvrir l'aperçu dans le navigateur demandait une commande pour Linux et une autre pour Windows : c'est devenu `open(adresse)`.

### Le registre des paquets

Le [registre](#le-registre) (`applications/registre`) est lui-même un programme en Gallop, d'environ 750 lignes : un seul exécutable, posé sur un serveur derrière Nginx. Il garde
les paquets dans un dossier et le reste dans une base [sqlite](https://gallop-packages.darklash.fr/sqlite), répond à chaque adresse avec [website](https://gallop-packages.darklash.fr/website), montre leurs pages avec
[markdown](https://gallop-packages.darklash.fr/markdown), et partage avec la commande `gallop` les fichiers qui disent ce qu'est un paquet : les deux ont donc les mêmes règles.

- **Rien de ce qu'un paquet contient ne s'exécute**, ni sur le serveur, ni dans le navigateur de celui qui le lit. Une page web qui s'y trouve est montrée comme du texte.
- **Les clés n'y sont pas** : seulement leur [empreinte](#clés-et-empreintes). Celui qui volerait la base ne pourrait rien publier.
- **Une coupure ne perd rien** : une version n'est annoncée que si son archive est entière sur le disque.

Trois choses manquaient à Gallop, et y sont maintenant : recevoir et envoyer des octets ([`bytes()`](#un-serveur-web), `httpRequest` avec un `int[]`), `sha256` et `randomKey`.
[README.md](../applications/registre/README.md) explique comment l'installer.

## Depuis la spécification

La [spécification 0.1](specification-0.1.md), du 22 décembre 2026, est gardée telle qu'elle a été écrite. Tout ce qu'elle annonçait existe, et voici ce qu'est devenu chaque point
qu'elle laissait ouvert :

| Elle disait | Aujourd'hui |
|---|---|
| un compilateur écrit en C, puis en Gallop un jour | il est [écrit en Gallop](#un-compilateur-écrit-en-gallop) depuis le 23 décembre 2026, et [n'a plus besoin du C](#gallop-et-le-c) depuis le 26 |
| typage statique, « avec inférence de types envisagée » | un type se devine pour une variable, une constante et une petite fonction ; il s'écrit pour un champ, un paramètre et ce que renvoie une méthode |
| « la liste définitive des types numériques et leurs tailles reste à établir » | `int` a 64 bits, `float` 32 et `double` 64 ; `char` s'y ajoute : [Types et conversions](#types-et-conversions) |
| « les constructeurs, destructeurs, règles de visibilité et mécanismes d'héritage restent à spécifier » | [constructeurs](#créer-un-objet), [destructeurs](#destructeurs), [`private`](#membres-private), [héritage](#héritage) |
| « les règles exactes de copie, d'affectation et de passage en paramètres » des struct | une struct est copiée à chaque fois ; un paramètre [ne se modifie pas](#variables-champs-et-paramètres) |
| « la gestion des références circulaires devra être prise en charge » | par `weak`, écrit dans le programme ; `gallop run --leak-check` montre les oublis : [Mémoire](#mémoire) |
| le comportement en mémoire des chaînes et des collections | elles sont comptées comme les objets ; une chaîne ne change jamais, un tableau et un dictionnaire se partagent |
| les mots-clés « prévus pour la conception future » | tous existent |

## Pas encore disponible

Gallop sur un Mac, ou sous Windows avec un processeur ARM64, son dans un autre format que `.wav`, classement alphabétique français, construire sous Windows un programme pour Linux, fichier `.h` ou `.c` dans un programme pour Windows, paquet sans version, texte affiché par un programme lancé,
fonction du C à nombre d'arguments variable (sauf annoncée une fois par usage), fonction donnée au C qui garde des variables, plusieurs suites de tirages à la fois, dates dans d'autres fuseaux horaires, fonctions de calcul dans une constante,
attente du premier message parmi plusieurs canaux, appel de la version d'une interface que l'on remplace, interface pour une struct ou un enum, méthode générique dans une interface, classe dont il est interdit d'hériter,
méthode `static`, champ ou `toString` ajoutés à un type existant, `with` sur un champ d'un champ (`o with { point.x: 1 }`).


## Installer

`make installer` fabrique `dist/gallop-0.3.0-linux-x86_64.sh`, un seul fichier à copier sur un autre ordinateur :

```bash
sh gallop-0.3.0-linux-x86_64.sh
```

`make arm64-installer` fait de même `gallop-0.3.0-linux-arm64.sh`, pour un ordinateur qui a [un processeur ARM64](#pour-un-processeur-arm64). Chacun des deux refuse l'autre processeur en le disant.

- Il installe la commande `gallop`, l'extension de VS Code s'il le trouve, le guide et les exemples, puis compile et lance un premier programme pour essayer.
- Rien ne se compile là-bas pour installer Gallop, et rien ne se télécharge. La commande n'a besoin d'aucune bibliothèque de plus que celle du C, qui est partout : elle se lance sur n'importe quel Linux qui a ce processeur.
- Un compilateur C n'est [pas nécessaire](#du-programme-à-lexécutable).
- Tout va dans `~/.local`, sans droits particuliers. `--prefix DOSSIER` en choisit un autre, comme `/usr/local` avec `sudo`.
- Si le terminal ne connaît pas encore `~/.local/bin`, il propose d'ajouter une ligne à `~/.bashrc` ou `~/.zshrc`. Il ne le fait jamais sans réponse, sauf avec `--yes`.
- L'installer de nouveau, ou une version plus récente, remplace l'ancienne ; les fichiers qu'elle avait en plus sont retirés, les vôtres restent.
- `~/.local/share/gallop/uninstall` retire tout ce que l'installateur a ajouté, y compris la ligne et l'extension.
- Un fichier incomplet ou abîmé est refusé avant de toucher à quoi que ce soit.

Ce fichier est un script de quelques lignes, [start.sh](../installer/start.sh), suivi d'une archive. Il la déballe et lance [setup.gp](../installer/setup.gp), le
véritable installateur, écrit en Gallop. [pack.gp](../installer/pack.gp) assemble le tout ; les mêmes sources donnent le même fichier, à l'octet près.
`make test-installer` l'installe dans des dossiers personnels vides, avec et sans VS Code, compilateur C ou droits d'écrire, puis le retire.

Pour qui a les sources, `make install` et `make install-vscode` suffisent.

### Installer sous Windows

`make windows-installer`, sous Linux, fabrique `dist/gallop-0.3.0-windows-x86_64-setup.exe`, un seul fichier de 3,7 Mo, à lancer d'un double-clic sous Windows 10 ou 11 :

```text
Installation de Gallop 0.3.0 dans C:\Users\Zoé\AppData\Local\Programs\Gallop
  ? Pour vous seul, sans droit particulier. Continuer ? [O/n]
  ✓ la commande gallop, le guide et les exemples
  ✓ « gallop » est connu des terminaux que vous ouvrirez
  ✓ l'extension de VS Code ; relancez-le s'il est ouvert
  ✓ un premier programme, compilé et lancé pour essayer
```

- **`gallop` marche dans tout nouveau terminal**, sans redémarrer : son dossier est ajouté au « Path » de l'utilisateur, dont le reste ne change pas, pas même les `%USERPROFILE%`.
- **Il se retire comme les autres applications**, par les réglages de Windows, ou avec `uninstall.exe`, dans son dossier. Ce que vous avez vous-même mis dans ce dossier reste.
- **L'installer de nouveau**, ou une version plus récente, remplace l'ancienne, même pendant que VS Code se sert de `gallop.exe`. Windows refuse d'effacer un programme en marche, mais
  accepte de le déplacer : l'ancien attend dans le dossier provisoire, et l'installation suivante l'efface.
- `--prefix DOSSIER` choisit un autre dossier, `--yes` ne pose pas de question, `--no-path` et `--no-vscode` laissent de côté « Path » et VS Code. Un dossier où se trouve déjà autre
  chose est refusé.
- La première fois, Windows affiche souvent « Windows a protégé votre ordinateur », car ce fichier n'est pas signé : « Informations complémentaires », puis « Exécuter quand même ».

C'est un petit projet en Gallop, [installer/windows](../installer/windows/main.gp) : il [emporte](#emporter-des-fichiers) l'archive de `make windows-archive`, et l'ouvre avec la
bibliothèque [zip](https://gallop-packages.darklash.fr/zip). [tests/installateur_windows.py](../tests/installateur_windows.py) l'installe sous Wine, le met à jour et le retire, puis
vérifie que les fichiers et les réglages sont comme avant. À chaque envoi, GitHub fait de même sur un vrai Windows.

Sans installer : [une archive à déballer](#la-commande-gallop-sous-windows).

## Dans un éditeur

L'[installateur](#installer) ajoute l'extension à VS Code ; depuis les sources, c'est `make install install-vscode`. Pour les fichiers `.gp` :

| Fonction | Ce qu'elle fait |
|---|---|
| Couleurs | elles marchent même sans `gallop` ; s'y ajoutent des morceaux de code tout prêts : `main`, `method`, `match`, `for`... |
| Icône | un fer à cheval devant chaque fichier `.gp`, si le thème d'icônes choisi n'en a pas d'autre pour lui |
| Erreurs | soulignées pendant la frappe, avec les mêmes messages que `gallop check` |
| Survol | le type d'un nom, et le commentaire écrit au-dessus de sa déclaration ou à la fin de sa ligne |
| Corrections | l'ampoule, ou Ctrl+. sur une erreur : [ce qui manque](#corrections-proposées) s'écrit tout seul |
| Définition | Ctrl+clic ou F12 sur un nom, aussi dans un autre fichier ; sur un `import`, ouvre le fichier |
| Utilisations | Maj+F12 sur un nom : tous les endroits qui s'en servent, dans tout le projet |
| Renommer | F2 sur un nom le change [partout](#renommer) ; un fichier renommé ou déplacé reste importé |
| Complétion | les membres après un point, méthodes ajoutées comprises, les champs qui restent entre les accolades d'un objet, les cas qui restent dans un `match`, les fichiers après `import`, sinon tous les noms visibles, puis ceux des fichiers [pas encore importés](#compléter-un-nom-pas-encore-importé) |
| Paramètres | après `(` et `,` : les paramètres de la méthode appelée, celui que l'on écrit en gras ; ↑ et ↓ passent d'une surcharge à l'autre |
| Types | `let total = calcule();` affiche `: int` en gris ; un double-clic l'écrit vraiment. Le réglage `gallop.showTypes` les retire |
| Plan | types, champs, méthodes et tests du fichier |
| Recherche | Ctrl+T : un type, une méthode ou une constante de n'importe quel fichier du projet, même fermé. `nvj` trouve `nouveauJeu` |
| ▶ Lancer, ▶ Tester | au-dessus de `main` et de chaque test ; enregistrent les fichiers, puis lancent `gallop run` ou `gallop test` dans le terminal |
| Déboguer | à côté de ▶ Lancer, ou F5 : [suit le programme pas à pas](#déboguer) |

- Tout vient de `gallop lsp`, que l'éditeur lance lui-même. C'est le compilateur : il connaît donc exactement le même langage. Un autre
  éditeur peut l'utiliser aussi ; il lui faut seulement savoir que les fichiers `.gp` se confient à la commande `gallop lsp`.
- Dans un [projet](#projets-et-paquets), les paquets que `gallop` vient de télécharger sont connus aussitôt. Une faute dans `gallop.toml` se montre sur le
  premier `import` du fichier ouvert.
- L'extension cherche `gallop` dans le `PATH`, puis dans `~/.local/bin`. Le réglage `gallop.path` en désigne un autre.
- Un fichier modifié mais pas encore enregistré compte déjà pour les autres. Leurs erreurs se mettent à jour quand on l'enregistre.
- Les erreurs d'un fichier importé se résument à une seule, sur son `import`.
- Dans un [projet](#projets-et-paquets), un import part du dossier de `gallop.toml`. Ailleurs, il se cherche dans le dossier du fichier, puis dans ceux qui le contiennent : `outils/texte.gp` peut ainsi être ouvert seul, même
  s'il importe `outils.nombres` comme le demande le programme qui s'en sert.
- Après une erreur de syntaxe, seules les erreurs de syntaxe s'affichent, comme avec `gallop check`. Le survol et la complétion
  continuent.
- ▶ Tester lance tous les tests du fichier et de ceux qu'il importe, pas seulement celui d'en dessous.
- `gallop run` part du dossier ouvert dans l'éditeur : c'est de là que se comptent les chemins donnés à `readFile`. Sans dossier ouvert,
  il part de celui du fichier.
- Relancer un programme encore en marche, ou fermer son terminal, l'arrête aussitôt : son exécutable provisoire reste alors dans `/tmp`
  jusqu'au prochain démarrage de l'ordinateur.
- « Le projet », ce sont les dossiers ouverts dans l'éditeur, et celui du fichier. Au-delà de 5000 dossiers, le reste est ignoré, et renommer est refusé.
- Les types ne s'affichent pas quand la valeur les dit déjà : `let p = Point { x: 1 };`, `let nom = "Zoé";`, `let s = Sens.Haut;`.
- Ranger la mise en page n'existe pas encore.
- Le compilateur entier, soit le plus gros programme Gallop à ce jour, se vérifie en deux dixièmes de seconde. Y renommer un type
  écrit à 200 endroits, dans 22 fichiers, prend une demi-seconde.

### Déboguer

Un clic dans la marge, devant une ligne, y met un point rouge : le programme s'arrêtera là. « Déboguer », au-dessus de `main`, ou F5 le lance.

| Touche | Ce qu'elle fait |
|---|---|
| F5 | continue jusqu'au prochain point |
| F10 | fait l'instruction, et s'arrête à la suivante |
| F11 | entre dans la méthode que l'instruction appelle |
| Maj+F11 | finit cette méthode, et s'arrête dans celle qui l'a appelée |
| F6 | arrête le programme là où il en est |

- **Les valeurs s'écrivent comme dans le code** : `Joueur { nom: "Zoé", points: 5 }`, `["Zoé": 9, "Léa": 7]`, `Carre(1.5, "c")`, `null`. Elles se déplient, et poser la souris
  sur un nom du code montre la sienne.
- « Espion » garde une expression sous les yeux : `joueurs[0].points * 2`, `ages["Zoé"] ?? 0`, `sens == Direction.Nord`. Elle peut lire des variables, des champs et des éléments,
  et calculer. Elle n'appelle aucune méthode : ce serait faire avancer un programme arrêté.
- Un clic droit sur un point lui donne une **condition**, `i == 100`, ou en fait un **message** affiché sans s'arrêter : `tour {i} : {somme}`.
- **Une erreur que rien n'attrape** arrête le programme là où elle est lancée, tant que ses variables existent encore ; dans les tâches aussi. Une faute, comme un indice
  hors limites ou une récursion infinie, fait de même. « Toutes les erreurs lancées », dans la liste des points d'arrêt, s'arrête aussi à celles qu'un `catch` attrape.
- Le programme garde son terminal : il lit le clavier et affiche comme avec ▶ Lancer. Ctrl+C l'arrête.
- Avec des [tâches](#tâches), toutes s'arrêtent ensemble, et chacune montre où elle en est. Un pas suit la même, pendant que les autres avancent.
- Un point sur une ligne où rien ne s'exécute se déplace à la suivante de la même méthode. Il reste gris si le programme n'appelle jamais cette méthode : elle n'est pas dans
  l'exécutable.
- Les méthodes du langage se traversent d'un seul pas, avec la petite fonction `x => valeur` donnée à `map`, `filter` ou `sortBy`. Un bloc `x => { ... }` se suit comme une méthode.
- Un `launch.json` n'est utile que pour donner des arguments : `"args": ["ajoute", "du pain"]`.
- Le programme est un peu plus lent, comme avec `--debug` : ses variables restent en mémoire. Un point avec une condition, dans une boucle, arrête le programme à chaque
  tour pour la calculer : comptez une seconde pour 50 000 tours environ.
- On ne peut pas changer une valeur, ni déboguer un test ou un programme lancé par `runProgram`.

**Comment ?** L'éditeur lance `gallop debug`, qui compile le programme, le lance, et le tient avec ce que chaque système a fait pour cela : `ptrace` sous Linux, et les
fonctions de débogage de `kernel32` sous Windows. Un point d'arrêt est un octet du programme, remplacé le temps qu'il faut. Le compilateur sait où il a mis chaque ligne et chaque variable : il n'a rien à écrire dans l'exécutable, et rien d'autre
que Gallop n'est à installer. Il parle le protocole DAP, que d'autres éditeurs connaissent aussi : `gallop debug --editor PORT jeu.gp`, où PORT est le
numéro du port de cet ordinateur où l'éditeur attend.

### Renommer

```gallop
struct Joueur { points: int; }              // F2 sur « points », puis « score »
method gagne(j: Joueur) { println(j.points); }  // change aussi, comme dans les autres fichiers
```

- Le programme garde le même sens, ou rien ne change. Avant de répondre, le compilateur relit chaque fichier avec le nouveau nom, et vérifie que
  chaque nom désigne la même chose qu'avant.
- Un nom déjà pris est refusé, et l'erreur dit par quoi : « score » est déjà le nom d'un champ de « Joueur » (jeu.gp, ligne 3).
- Ce qui fait partie de Gallop, d'un paquet téléchargé ou d'un fichier C ne se renomme pas, ni une fonction d'une bibliothèque.
- Renommer une méthode change aussi celles qui la remplacent, et celle de l'interface qui la demande.
- Une seule surcharge change à la fois : `aire(c: Cercle)` peut devenir `surface(c: Cercle)` pendant que `aire(r: Rect)` reste. À l'inverse, une méthode peut
  prendre le nom d'une autre si leurs paramètres diffèrent : elle en devient une surcharge.
- Les textes et les commentaires ne changent pas. Une struct ou un enum s'affiche avec ses noms : `println(joueur)` écrit donc le nouveau.
- Près d'une erreur, le compilateur ne sait plus toujours ce que désigne un nom : il demande alors de la corriger d'abord.
- Un fichier ou un dossier renommé ou déplacé dans l'explorateur de VS Code reste importé : `import couleurs;` devient `import teintes;`, et `couleurs.Point`
  devient `teintes.Point`. Si le nouveau nom ne peut pas s'écrire après `import`, comme `mes-teintes.gp`, l'import reste tel quel et devient une erreur.

### Conseils

Un programme correct contient parfois une étourderie : une variable que l'on calcule et que l'on oublie d'afficher, un import qui ne sert plus. `gallop check`,
`gallop build` et l'éditeur le disent, sans rien empêcher :

```text
╭─ Conseil ── jeu.gp:5:9
│
│  let total = prix * nombre;
│      ^^^^^
│  Tu ne te sers jamais de « total ».
╰─
```

| Conseil | Que faire |
|---|---|
| Tu ne te sers jamais de « x ». | s'en servir, ou l'effacer |
| « x » reçoit des valeurs, mais personne ne les lit. | de même : `x = 3;` ou `x += 1;` ne la lisent pas |
| « x » ne change jamais. | écrire `let` à la place de `var` |
| Tu importes « outils », mais ce fichier ne s'en sert pas. | retirer l'import |

- `gallop run` et `gallop test` n'en disent rien : pendant un essai, on laisse souvent une variable de côté.
- `let _ = lire();` dit que l'on ne veut pas de cette valeur. Un objet qui a un [destructeur](#destructeurs) n'est pas signalé non plus : le garder jusqu'à la fin du
  bloc est parfois tout ce que l'on veut.
- Rien n'est dit des paramètres, des champs ni des méthodes : une interface les demande parfois, et un autre programme peut s'en servir. Rien non plus tant qu'il reste une
  erreur, ni des paquets que l'on emploie.
- Dans l'éditeur, ce qui ne sert à rien est grisé, et l'ampoule écrit `let` ou retire l'import.

### Corrections proposées

| Erreur | Correction |
|---|---|
| nom, type ou méthode inconnu, ou ajoutée à un type, qu'un autre fichier du projet ou d'un paquet déclare | ajouter son `import` |
| nom que deux fichiers importés déclarent | écrire `cartes.Point`, ou l'autre |
| `match` qui ne traite pas tous les cas | ajouter ceux qui manquent, avec leurs données, ou `else` |
| classe qui n'écrit pas ce que demande une interface ou une classe `abstract` | écrire ces méthodes |

- Une valeur à renvoyer est la plus simple de son type : `0`, `""`, `null`, `[]`, `Sens.Haut`... Quand il n'y en a pas, la méthode
  appelle `exit(1);     // à écrire`, et le cas d'un `match` reste à remplir.
- Un import se range à sa place si les autres sont dans l'ordre alphabétique, sinon après eux. Le premier s'écrit après les lignes de commentaire
  qui présentent le fichier.

### Compléter un nom pas encore importé

- Après les noms visibles viennent ceux des autres fichiers du projet et de ses paquets, avec « import couleurs » à côté. En choisir un écrit aussi
  l'import.
- Un fichier qui a un `main` n'y figure pas : c'est un programme, pas une bibliothèque. On peut quand même l'importer à la main.
- Sans `gallop.toml`, « les autres fichiers » sont ceux du dossier d'où partent les imports, et de ses sous-dossiers.

## Un compilateur écrit en Gallop

Le compilateur est lui-même un programme Gallop, dans `compiler/` :

| Étape | Fichiers |
|---|---|
| Le lexer découpe le texte en jetons | [lexer.gp](../compiler/lexer.gp), [token.gp](../compiler/token.gp) |
| Le parser range les jetons en arbre | [parser.gp](../compiler/parser.gp), [ast.gp](../compiler/ast.gp) |
| Les fichiers importés sont chargés | [modules.gp](../compiler/modules.gp) |
| Les paquets du projet sont trouvés, et téléchargés au besoin | [project.gp](../compiler/project.gp), [toml.gp](../compiler/toml.gp), [git.gp](../compiler/git.gp) |
| Les déclarations reçoivent leurs types | [declarations.gp](../compiler/declarations.gp), [type.gp](../compiler/type.gp), [name_index.gp](../compiler/name_index.gp) |
| Les types génériques sont suivis de vrais types, ou devinés | [generics.gp](../compiler/generics.gp) |
| Les constantes sont calculées | [constants.gp](../compiler/constants.gp) |
| Ce que l'on garde d'une constante est copié | [rows.gp](../compiler/rows.gp) |
| Les expressions reçoivent leurs types | [checker.gp](../compiler/checker.gp), [conversions.gp](../compiler/conversions.gp), [typed.gp](../compiler/typed.gp) |
| Les appels choisissent leur surcharge | [calls.gp](../compiler/calls.gp) |
| Les instructions sont vérifiées | [statements.gp](../compiler/statements.gp) |
| Les `null` et les champs déjà remplis sont suivis | [flow.gp](../compiler/flow.gp) |
| Les méthodes qui modifient une struct sont repérées | [changes.gp](../compiler/changes.gp) |
| Les appels d'où une erreur peut sortir sont repérés | [risks.gp](../compiler/risks.gp) |
| Le programme devient du code machine, en [plusieurs étapes](#du-programme-au-processeur) | [m_program.gp](../compiler/m_program.gp), et les autres `m_*.gp` |
| La recopie de chaque type, pour une autre tâche | [m_copies.gp](../compiler/m_copies.gp) |
| Le rangement serré des tableaux d'octets | [bytes.gp](../compiler/bytes.gp) |
| La lecture et l'écriture de chaque type en JSON | [json_types.gp](../compiler/json_types.gp), [m_json.gp](../compiler/m_json.gp) |
| Les messages reçoivent leur cadre | [frame.gp](../compiler/frame.gp), et [engine/frame.gp](../runtime/engine/frame.gp) pour un programme qui tourne |
| Les tests, pour `gallop test` | [m_tests.gp](../compiler/m_tests.gp) |
| Ce qu'un programme échange avec une bibliothèque en C | [externs.gp](../compiler/externs.gp), [m_foreign.gp](../compiler/m_foreign.gp), [bridge.gp](../compiler/bridge.gp), [c_compiler.gp](../compiler/c_compiler.gp) |
| La ligne de commande enchaîne ces étapes | [gallop.gp](../compiler/gallop.gp) |
| `gallop new`, `add`, `publish`... s'occupent d'un projet | [commands.gp](../compiler/commands.gp) |
| Ces étapes sont testées ensemble | [tests.gp](../compiler/tests.gp) |
| `gallop lsp` échange des messages avec un éditeur | [lsp.gp](../compiler/lsp.gp), [json.gp](../compiler/json.gp) |
| `gallop debug` suit un programme pas à pas | [dap.gp](../compiler/dap.gp) parle à l'éditeur, [debugger.gp](../compiler/debugger.gp) relie les adresses aux lignes et aux variables, [debug_values.gp](../compiler/debug_values.gp) montre les valeurs, [tracer.gp](../compiler/tracer.gp) tient le programme, et [un autre](../compiler/windows/tracer.gp) sous Windows |
| Il analyse un fichier, même incomplet | [analysis.gp](../compiler/analysis.gp) |
| Il refait la page de la bibliothèque standard | [library_page.gp](../compiler/library_page.gp) |
| Il cherche ce que désigne chaque nom, et l'explique | [names.gp](../compiler/names.gp), [lookup.gp](../compiler/lookup.gp), [builtins.gp](../compiler/builtins.gp) |
| Il complète un nom, montre les paramètres et les types | [completion.gp](../compiler/completion.gp), [signatures.gp](../compiler/signatures.gp), [hints.gp](../compiler/hints.gp) |
| Il trouve les utilisations d'un nom, et le renomme | [uses.gp](../compiler/uses.gp) |
| Il corrige une erreur, et tient les imports à jour | [fixes.gp](../compiler/fixes.gp), [imports.gp](../compiler/imports.gp) |
| Il parcourt les fichiers du projet, et fait le plan de chacun | [workspace.gp](../compiler/workspace.gp), [search.gp](../compiler/search.gp), [outline.gp](../compiler/outline.gp) |

Tout ce dont Gallop est fait est écrit en Gallop. Seules des vérifications et l'extension de VS Code ne le sont pas, pour une raison :

| Partie | Langage | Pourquoi |
|---|---|---|
| Le compilateur, la ligne de commande, `gallop lsp`, la gestion des paquets | Gallop | |
| Ce que le langage fournit : dates, HTTP, serveur web, fenêtres, boutons, tâches, JSON | Gallop | `runtime/*.gp` |
| Le moteur : la mémoire, les textes, les appels à Linux ou à Windows, les pixels, les verrous des tâches | Gallop | `runtime/engine/` |
| L'installateur, l'emballage de l'extension, les lanceurs de tests, du guide et des applications | Gallop | `installer/`, `tools/`, `tests/*.gp` |
| Les tirages au hasard, et les faux éditeur, sites et dépôts des tests | Python | un avis extérieur : une faute de Gallop ne peut pas s'y cacher elle-même |
| L'extension VS Code | JavaScript | VS Code n'en accepte pas d'autre ; elle ne fait que transmettre à `gallop lsp` et à `gallop debug` |

Il faut donc un compilateur Gallop pour construire le compilateur Gallop. Le projet garde pour cela
`bootstrap/gallop`, un exécutable fait par une version précédente :

1. `bootstrap/gallop` compile `compiler/gallop.gp`, ce qui donne `build/first` ;
2. `build/first` le compile de nouveau, ce qui donne `./gallop` : il ne doit plus rien à l'ancien générateur.

Un exécutable ne se relit pas comme un texte. Mais il se refait : les mêmes sources donnent le même, à l'octet près, et le dépôt garde dans son histoire la version qui
passait encore par le C. En partant de celle-là, avec un compilateur C, on doit retomber sur celui de `bootstrap/`.

- Pour ajouter une nouveauté au langage : modifier `compiler/`, puis `make test`. Le compilateur ne peut pas
  encore l'utiliser dans son propre code, car `bootstrap/gallop` ne la connaît pas.
- `make unit` lance en quelques secondes les tests du compilateur, écrits en Gallop. Celui d'une seule méthode est à côté d'elle ;
  ceux de [tests.gp](../compiler/tests.gp) font traverser à un petit programme le lexer, le parser et la vérification des types,
  jusqu'à l'exécutable. Ils disent quelle étape se trompe, là où les autres vérifications montrent seulement un résultat faux.
- `make bootstrap` relance les tests, puis remplace `bootstrap/gallop` par la version actuelle. À partir
  de là, le compilateur peut utiliser la nouveauté lui-même.
- `make self`, que `make test` lance d'abord, fait compiler le compilateur par lui-même : le résultat doit
  être le même que lui, octet par octet.
- `make test` compte les résultats qui ont changé depuis la version de `bootstrap/` (exécutables, erreurs, arbres), et
  `make compare` les montre.
  Après une simple réorganisation du code, il ne doit rien trouver.
- [library.md](library.md) se sert des mêmes descriptions que l'éditeur : `gallop run compiler/library_page.gp --ecrire` refait ses listes, et sans `--ecrire`, dit ce qui
  n'est plus à jour. Une méthode ou un type que Gallop fournit et que la page oublie est une erreur.
- `compiler/engine.gp` contient le texte des fichiers de `runtime/engine/`, le moteur, dont chaque programme embarque ce qui lui sert. `make` le
  réécrit quand le moteur change.
- `compiler/library.gp` contient de même le texte de `runtime/library.gp`, la partie du langage écrite en Gallop : `DateTime`. Elle ne s'ajoute
  qu'aux programmes qui écrivent `now`, `date(`, `toDate` ou `DateTime`, et `gallop types` ne la détaille pas.
- Le réseau suit le même chemin : `runtime/network.gp` s'appuie, par un bloc `extern "engine"`, sur `runtime/engine/network/`. Il ne
  s'ajoute qu'aux programmes qui écrivent un de ses noms.
- Les fenêtres aussi : `runtime/graphics.gp` s'appuie sur `runtime/engine/graphics/`, qui calcule chaque pixel, lit les polices et confie le résultat à SDL3, ou à Windows.
- Les tâches de même : `runtime/tasks.gp` s'appuie sur `runtime/engine/tasks.gp`, et chacune est un fil d'exécution du système. Comme deux tâches ne partagent
  aucun objet, le comptage des références reste une simple addition, et un programme sans tâches ne paie rien. `serve`, dans `runtime/server.gp`, est
  écrit avec elles.
- Le JSON de même : `runtime/json.gp` s'appuie sur `runtime/engine/json.gp`, qui lit le texte caractère par caractère. Le compilateur écrit pour chaque type
  une fonction qui le lit et une qui l'écrit : rien ne se cherche par son nom pendant l'exécution, sauf les champs du texte.
- Le premier compilateur était écrit en C. Il est gardé, tel qu'il était le 23 décembre 2026, dans
  `archive/compilateur-c/`, et n'évolue plus.
- `gallop tree` montre un nœud par ligne, sous celui qui le contient, avec sa position
  `ligne:colonne+longueur`. Pour un bloc, c'est celle de son accolade fermante. Le fichier est lu seul,
  sans ceux qu'il importe, et ses types ne sont pas vérifiés.
- `gallop types` montre, pour chaque fichier, ce qu'il importe et les noms qu'il peut utiliser ; puis chaque
  type et chaque méthode, avec ses types résolus et son corps vérifié. Chaque expression porte son type, chaque
  variable la position de sa déclaration, chaque appel la surcharge choisie, et les conversions que le
  programme n'écrit pas apparaissent (« adaptation »). « avec références » signale un type qui contient des
  chaînes, des tableaux ou des objets, que le compilateur devra compter ; « sans suite », une instruction
  après laquelle rien ne s'exécute. C'est tout ce que la suite a besoin de savoir.
- `make test` donne aussi au compilateur des milliers de textes et de programmes tirés au hasard, corrects ou abîmés, d'un ou
  de plusieurs fichiers. Il ne doit jamais s'arrêter brusquement ni oublier un objet, et chaque programme correct doit
  donner un exécutable. `tests/commandes.txt` montre ce que donnent plus de 150 lignes de commande.
- `make test` met aussi le réseau à l'épreuve, avec `tests/reseau.py`, sans sortir de l'ordinateur : de faux sites, bien élevés ou non, avec ou sans
  https, puis un serveur écrit en Gallop face à des visiteurs qui envoient n'importe quoi ou s'arrêtent en route.
- `make test` vérifie de même les fenêtres, avec `tests/fenetre.py`, sans écran ni haut-parleur : un petit fichier joue le rôle de l'utilisateur, et des
  images, des sons et des polices abîmés ne doivent jamais arrêter brusquement un programme. Le dessin se vérifie au pixel près dans `tests/ok/dessin.gp`.
- `make test` crée aussi des projets, des paquets et leurs dépôts git, avec `tests/paquets.py`, toujours sans sortir de l'ordinateur. Des paquets tirés au
  hasard, qui se demandent les uns les autres, vérifient que les versions choisies suivent la règle. Un faux registre y ment de toutes les façons : fausse empreinte, archive piégée,
  réponse incompréhensible. Le vrai est lancé par `tests/registre.py`, qui lui parle avec `gallop`, avec un navigateur mal élevé, à travers Nginx, et le coupe au milieu d'un envoi.
- Les vérifications écrites en Gallop se lancent avec `bootstrap/gallop`, une version précédente : une faute de la nouvelle ne peut pas leur faire dire que tout va bien.
- `make test` lance aussi les tests des programmes de `applications/`, avec `tests/applications.gp`, et joue sans écran une séance de « Mon budget », une de « Mes photos », une de « Ma maison » et une de « Mes échecs ».
  Il demande aussi des pages à l'aperçu de « Mon site », change un texte, et vérifie tous les liens de cette documentation.
- `make test` compare aussi le JSON à celui de Python, avec `tests/hasard_json.py` : des types tirés au hasard, et des textes justes ou abîmés. Les valeurs lues,
  ou l'endroit de la première erreur, doivent être les mêmes.
- `make test` parle enfin à `gallop lsp` comme un éditeur, avec `tests/editeur.py` : il doit montrer les mêmes erreurs que `gallop check`,
  expliquer chaque nom du projet, proposer chaque nom effacé des exemples, et répondre sans s'arrêter sur des programmes abîmés.
- À chaque envoi, GitHub lance tout `make test`, partagé entre neuf machines Linux avec [tests.yml](../.github/workflows/tests.yml). Une autre fabrique
  `gallop` pour ARM64, que neuf vrais [ARM64](#pour-un-processeur-arm64) installent, avant de reconstruire Gallop avec lui et de passer les mêmes essais. Une dernière fabrique
  `gallop.exe`, que de vrais Windows essaient ensuite : ils lancent les programmes de `tests/`, la commande elle-même, son réseau, ses fenêtres, ses paquets et son
  installateur. Sur chacune de ces trois machines, chaque paquet du registre est ajouté à un projet vide, et ses tests sont lancés, comme avec `make check-libraries`. Avec le réglage `TOUT_VERIFIER=1`, un essai qui se passerait d'un outil absent échoue, au lieu de le dire et de continuer.
- Un vrai Windows ne vérifie pas tout ce que `make windows` vérifie avec Wine : ni ce qu'entendent les haut-parleurs, ni le choix d'un fichier dans la fenêtre de
  Windows, ni les questions de l'installateur, car personne n'est là pour y répondre.
- `make check-libraries`, avec `tests/libraries.gp`, prend en ligne la dernière version des [bibliothèques](#les-bibliothèques) et lance leurs tests avec ce Gallop. Chacune fait la
  même chose de son côté, à chaque envoi. `make test` s'en passe, car il ne sort pas de l'ordinateur.
- Une méthode intégrée de plus se décrit aussi dans [builtins.gp](../compiler/builtins.gp), pour le survol et la complétion. Un mot-clé
  de plus s'ajoute aux couleurs, dans `editors/vscode/syntaxes/` ; `make test` signale l'oubli.
- `readFile` remplace par `�` un octet qui n'est pas de l'UTF-8. Le compilateur refuse donc aussi un vrai `�`
  dans une chaîne, qui peut s'écrire `\u{FFFD}`, et ne sait pas ouvrir un fichier dont le nom contient un tel
  octet.
- Un programme lancé par `gallop run` qui renvoie lui-même 134, 137, 139 ou un autre code réservé aux arrêts
  brusques est annoncé à tort comme interrompu.

## Du programme à l'exécutable

Gallop écrit lui-même l'exécutable, en code machine : il ne demande de l'aide à aucun autre compilateur, et le compilateur Gallop, son moteur et tous les
programmes de ce projet n'ont pas une ligne de C. `gallop build`, `run` et `test` marchent donc sur un ordinateur où rien d'autre n'est installé.

- L'exécutable est un seul fichier, pour Linux et le processeur de l'ordinateur où l'on est. Une option en fait un [pour Windows](#pour-windows), une autre [pour un processeur ARM64](#pour-un-processeur-arm64). Il n'y a pas de machine virtuelle à installer : il se lance seul, sur n'importe quel Linux.
  Le même a marché sur Ubuntu 16.04 comme sur 26.04. « Bonjour » fait 16 Ko.
- Il ne marche ni sous macOS, ni sur un processeur de 32 bits.
- Sous Linux, s'il se sert d'une bibliothèque, il en a besoin là où il se lance, et la cherche au moment où il s'en sert : OpenSSL pour une adresse `https`, libpng pour un
  `.png`, gdk-pixbuf pour une photo, SDL3 pour une fenêtre ou un son. S'il en manque une, il dit comment l'installer. Le réseau sans `https`, et dessiner sans
  fenêtre, n'en demandent aucune.
- Construire un petit programme prend moins d'un dixième de seconde ; le compilateur entier, 48 000 lignes, un peu plus de deux secondes et demie.
- Sinus, logarithme et puissance sont calculés par Gallop lui-même. Ils peuvent différer de ceux d'un autre langage sur le dernier de leurs 16 ou 17 chiffres, dans moins
  d'un cas sur quatre cents ; `log10`, dans un cas sur dix. Vérification faite avec 70 chiffres, c'est presque toujours Gallop le plus proche de la vraie valeur : voir
  [Sinus, logarithmes, et nombres en texte](#sinus-logarithmes-et-nombres-en-texte).

### Pour Windows

Pour donner un programme à quelqu'un qui n'a pas Linux :

```bash
gallop build --windows jeu.gp
```

Il en sort `jeu.exe`, un seul fichier, à envoyer tel quel. Rien n'est à installer, ni ici ni là-bas : Gallop écrit lui-même ce fichier, et le programme se sert de ce que
Windows contient déjà. Même une fenêtre, un son, une photo ou une adresse `https` n'y demandent rien, alors que sous Linux il leur faut une bibliothèque. Il faut Windows 10 ou 11, sur un
processeur x86-64.

**Le même programme.** Aucune ligne n'est à changer pour Windows, et le programme doit afficher la même chose partout. C'est Gallop qui s'occupe des différences :

| Sous Windows | Ce que fait Gallop |
|---|---|
| un chemin s'écrit `C:\Users\Zoé` | il le donne avec des `/`, comme ailleurs, et accepte les deux ; un chemin de plus de 260 lettres marche aussi |
| le dossier personnel n'est pas dans `HOME` | `getEnv("HOME")` le donne quand même |
| le terminal écrit mal les accents | ils s'affichent toujours, comme les couleurs, quels que soient les réglages |
| les arguments d'un programme sont une seule ligne | `runProgram` les transmet exactement ; à un fichier `.bat`, qui les relit à sa façon, il refuse ceux qui pourraient lancer autre chose |
| une fin de ligne fait deux signes | un fichier garde ce que le programme y écrit ; le presse-papiers, lui, est traduit |

**Lancé d'un double-clic**, un programme sans fenêtre ouvre un terminal, qui se fermerait aussitôt à la fin : il attend donc que l'on appuie sur Entrée. Un programme qui ouvre des
fenêtres, avec Gallop ou avec une bibliothèque comme SDL3, n'a pas de terminal du tout ; s'il s'arrête sur une erreur, le message s'affiche dans une petite boîte, sans son cadre. Lancé depuis un terminal, il y écrit comme d'habitude, ou dans le fichier demandé par « > », mais le
terminal n'attend pas sa fin : c'est la règle de Windows pour ces programmes.

**Ce que Windows dira.** La première fois, il affiche souvent « Windows a protégé votre ordinateur », car il ne connaît pas l'auteur de ce fichier. Il faut cliquer sur
« Informations complémentaires », puis sur « Exécuter quand même ». Il le fait pour tout programme qui n'est pas signé avec un certificat, et un certificat s'achète.
Certains Windows 11 récents ont un « Contrôle intelligent des applications », qui refuse tout programme non signé sans laisser le choix ; il se règle dans « Sécurité Windows ».

**Une bibliothèque écrite en C** a un autre nom sous Windows : il s'ajoute au bloc [`extern`](#une-bibliothèque-sous-windows), et la DLL accompagne le programme.

Ce qui reste à Linux : `--debug`, et les blocs `extern` qui nomment un fichier `.h` ou `.c`. Le compilateur le dit au lieu de
faire un programme qui ne marcherait pas.

- Un programme dont la mémoire est abîmée, par une DLL qui écrit trop loin par exemple, est tué par Windows avant d'avoir pu s'expliquer : `gallop run` le dit à sa place. Lancé autrement, il s'arrête sans un mot, et ce
  qui attendait encore d'être affiché est perdu. `runProgram` donne alors 134, comme sous Linux, et c'est aussi sa réponse pour les autres arrêts par Windows qui n'ont pas d'équivalent.
- `moveToTrash` se sert de la corbeille de Windows, et seulement si le disque en a une : sur une clé USB, il répond `false` au lieu d'effacer pour de bon.
- `makeExecutable` n'a rien à faire, puisque c'est le nom d'un fichier qui dit s'il se lance. `isExecutable` répond donc `true` pour `.exe`, `.com`, `.bat` et `.cmd`.
- `setFileDate` refuse une date d'avant 1601, que Windows ne sait pas noter.
- Le presse-papiers n'est qu'à un programme à la fois, et l'historique de Windows (touche Windows et « V ») s'en empare après chaque copie. Copier et coller attendent donc leur tour, un quart de seconde au plus.
- `open` ouvre un fichier avec le programme que Windows associe à la fin de son nom ; s'il n'y en a pas, il répond `false`.
- Pendant que l'utilisateur déplace ou agrandit une fenêtre, le programme attend ; son image, elle, suit la nouvelle taille.
- Une police se cherche dans le dossier des polices de Windows. Sans `font`, c'est Segoe UI qui écrit, au lieu de DejaVu Sans : un texte n'a donc pas tout à fait la même largeur.
- Une adresse de cet ordinateur qui refuse une connexion le dit tout de suite, alors que d'habitude Windows insiste pendant deux secondes. Et un port ne sert qu'à un serveur à la fois,
  comme sous Linux ; Windows, lui, laisserait deux programmes le prendre.
- `https` vérifie le certificat d'un site avec ceux que Windows connaît. Les plus vieux sites, que Linux refuse, sont refusés aussi.
- La pile a 8 Mo comme sous Linux, et une [récursion sans fin](#une-méthode-qui-sappelle-sans-fin) s'arrête avec le même message et le même code, 101.

Tout cela est vérifié avec [Wine](https://www.winehq.org), qui lance des programmes Windows sous Linux : `make windows` refait les programmes de `tests/ok/` et de `tests/panique/`, ceux de
[tests/windows](../tests/windows), qui parlent à Windows, des DLL tirées au hasard, puis le réseau, les fenêtres et les sons. Les sorties doivent être les mêmes, au signe près. Wine n'est pas tout à fait
Windows : à chaque envoi, GitHub relance donc ces mêmes programmes sur [un vrai Windows](#un-compilateur-écrit-en-gallop). Il y a trouvé cinq erreurs que Wine ne montrait pas, corrigées
depuis : deux tâches dont la pile débordait au même moment se prenaient l'une pour l'autre, un programme qui [emporte des fichiers](#emporter-des-fichiers) ne démarrait pas, lire une image arrêtait le programme, deux serveurs pouvaient prendre le même port, et se
connecter à `localhost` prenait deux secondes.

**Sur son propre PC.** `make windows-tests` prépare `dist/gallop-0.3.0-windows-essais.zip`, à déplier sur un PC sous Windows : un double-clic sur `essais.cmd` y relance ces essais, sans rien y fabriquer. Puis
[une fenêtre](../tests/pc_windows/main.gp), écrite en Gallop, pose treize questions sur ce qu'un programme ne peut pas vérifier seul : le son, le vrai clavier, la corbeille, l'installateur, VS Code. Tout va dans
`rapport.txt`. [LISEZMOI.txt](../tests/pc_windows/LISEZMOI.txt), dans l'archive, dit quoi installer avant, et comment savoir si Windows refuse les programmes qu'il ne connaît pas.

### Pour un processeur ARM64

Le processeur d'un Raspberry Pi, d'un ordinateur portable à processeur Snapdragon ou de beaucoup de serveurs ne comprend pas les instructions d'un x86-64. Pour y donner un programme :

```bash
gallop build --arm64 jeu.gp
```

Il en sort `jeu`, un seul fichier, à copier sur un ordinateur sous Linux qui a un processeur ARM64, dit aussi « aarch64 ». Rien n'est à installer ici pour le fabriquer. `uname -m` dit quel processeur a un
ordinateur : `x86_64` ou `aarch64`. Un Raspberry Pi convient s'il a un système de 64 bits.

**Le même programme.** Aucune ligne n'est à changer, et il affiche la même chose, au dernier chiffre près. Il se sert des mêmes bibliothèques, au même moment : SDL3 pour une fenêtre, OpenSSL pour une adresse `https`.

**Programmer là-bas.** La commande `gallop` y marche tout entière, avec les tests, les paquets, l'éditeur et le débogueur : voir [Installer](#installer). Les programmes qu'elle fait sont alors pour ARM64, sans rien
demander. Elle ne sait pas en faire pour un Linux x86-64, seulement [pour Windows](#pour-windows).

- Un bloc [`extern`](#appeler-du-c) qui nomme une bibliothèque, comme `"libz.so.1"`, ne demande rien de plus. S'il nomme un fichier `.h` ou `.c`, il faut ici un compilateur C qui travaille pour ARM64 : Gallop
  cherche `aarch64-linux-gnu-gcc`, ou celui que nomme `GALLOP_CC`, et dit comment l'installer s'il manque.
- Seule la fabrication change d'ordinateur : `gallop run --arm64` est refusé là où le programme ne se lancerait pas.
- Un Mac récent a aussi un processeur ARM64, mais pas Linux : il ne lance pas ces programmes.

Le résultat est le même jusque dans les cas que chaque processeur traite à sa façon. Un ARM64 répond 0 à une division par zéro, au lieu de s'arrêter ; il donne le plus grand entier quand un nombre à virgule est trop grand pour un
`int` ; et il laisse un autre processeur voir deux écritures dans le désordre. Gallop vérifie donc lui-même la première, corrige la deuxième, et met de l'ordre là où [deux tâches](#tâches) se parlent.

Tout cela est vérifié de deux façons. `make arm64`, sur un ordinateur x86-64, fait chaque programme de `tests/ok/` et de `tests/panique/` pour les deux processeurs, lance le second avec
[QEMU](https://www.qemu.org), qui imite un ARM64, et compare. Et à chaque envoi, GitHub refait Gallop sur [un vrai ARM64](#un-compilateur-écrit-en-gallop), où il passe les mêmes essais que sur un x86-64.

### La commande gallop sous Windows

Pour programmer en Gallop sans avoir Linux, il y a `gallop.exe`, un seul fichier. Le plus simple est [son installateur](#installer-sous-windows). `make windows-archive`, sous Linux, fabrique `dist/gallop-0.3.0-windows-x86_64.zip` : cette commande,
l'extension de VS Code, le guide et les exemples. On déballe l'archive où l'on veut, puis [LISEZMOI.txt](../installer/windows.txt) dit comment ajouter ce dossier au `Path`.

```text
C:\Users\Zoé> gallop new mon-jeu
C:\Users\Zoé> cd mon-jeu
C:\Users\Zoé\mon-jeu> gallop run
Bonjour, tout le monde !
```

- **Tout y est** : `run`, `build`, `test`, `check`, les projets et leurs paquets, suivre un programme pas à pas, et ce que demande un éditeur. Les programmes se construisent
  pour Windows sans rien ajouter : `gallop build jeu.gp` donne `jeu.exe`. En faire un pour Linux demande Linux.
- **Un chemin s'écrit comme on veut**, `jeux\pong.gp` ou `jeux/pong.gp`. Les messages le montrent avec des `/`, et `gallop.toml` en garde aussi : le même projet marche des deux côtés.
- **Les majuscules comptent**, alors que Windows ne les distingue pas : `import Outils;` ne prend pas `outils.gp`, et le message donne le vrai nom. Sinon, le programme ne se
  construirait plus chez quelqu'un qui a Linux.
- Un paquet qui vient d'un dépôt git, et `gallop publish`, ont besoin de [git](https://git-scm.com), comme sous Linux. Ceux du registre s'en passent.
- `gallop test` lance chaque test dans un programme à part, pour qu'une erreur n'arrête que lui. Windows ne sait pas dédoubler un programme : il se lance donc lui-même une nouvelle
  fois par test, ce qui est un peu plus lent.

C'est le même compilateur, à deux fichiers près : [compiler/windows](../compiler/windows) remplace [system.gp](../compiler/system.gp), où se trouve tout ce qui change d'un système à
l'autre, et `dap.gp`, le débogueur. Sous Wine, `gallop.exe` se construit lui-même, et le résultat est le même que celui que fait Linux, à l'octet près.
[tests/commande_windows.py](../tests/commande_windows.py) compare aussi ses messages à ceux de `./gallop`, sur tous les programmes de `tests/erreurs/`, puis lui fait passer les essais des
paquets et de l'éditeur. À chaque envoi, GitHub refait ces essais sur un vrai Windows.

### Quand il faut un compilateur C

Dans un seul cas : un bloc [`extern`](#appeler-du-c) nomme un fichier `.h` ou `.c`. Gallop ne lit pas le C. Il écrit alors un petit fichier, le « pont », qui donne à
chaque fonction annoncée une forme connue d'avance ; le compilateur C en fait une bibliothèque, qui est rangée dans l'exécutable. Celui-ci reste un seul fichier.

Un bloc qui [nomme la bibliothèque elle-même](#nommer-la-bibliothèque), comme `extern "libz.so.1"`, s'en passe.

Pour ARM64, le pont demande à GCC de se passer d'une de ses optimisations, « split wide types » : avec elle, GCC 15.2 oublie parfois le signe d'un petit entier reçu dans une struct. [tests/ok/c_signes.gp](../tests/ok/c_signes.gp) le vérifie.

Gallop essaie `cc`, puis `gcc`, puis `clang`. `GALLOP_CC` en impose un autre, qui est alors le seul essayé, et `GALLOP_CFLAGS` lui donne des options de plus. S'il n'y en a
aucun, le message donne la commande à taper sur ce système :

```text
╭─ Erreur ── gallop
│
│  Il te manque un compilateur C.
│
├─ Pourquoi : l'un des blocs « extern » de ce programme nomme un fichier .h ou
│  .c.
╰─ Solution : installe-en un avec « sudo apt install gcc libc6-dev ».
```

Il en va de même si le compilateur est là, mais pas les fichiers de la bibliothèque C, comme `stdio.h`. Les systèmes reconnus sont les familles de Debian et d'Ubuntu, de
Fedora, d'Arch et d'openSUSE, d'après `/etc/os-release` ; ailleurs, le message dit seulement d'installer GCC ou Clang.

### Chercher une erreur avec gdb

Dans VS Code, [« Déboguer »](#déboguer) suffit, et montre les valeurs écrites en Gallop. Dans un terminal, il y a gdb.

`gallop build --debug jeu.gp` ajoute à l'exécutable ce dont gdb a besoin : la ligne que traduit chaque instruction, et le nom, le type et la place de chaque
variable. Le programme est celui que l'on a écrit, sans rien de ce que le compilateur ajoute :

```text
$ gdb ./jeu
(gdb) break Joueur.gagne
(gdb) run
Breakpoint 1, Joueur.gagne (this=0x7ffff7fe7000, points=6) at jeu.gp:9
9	        let avant = score;
(gdb) print *this
$1 = {nom = "Zoé", score = 0, amis = {0x7ffff7fe7180}}
```

- Un point d'arrêt se met sur une ligne, `break jeu.gp:17`, ou sur une méthode, avec le nom de son type : `break Joueur.gagne`. `break panic` s'arrête là où une
  erreur va mettre fin au programme ; `up` remonte alors jusqu'à la méthode qui l'a provoquée, et `info locals` montre ses variables.
- Un texte et un tableau montrent leur contenu, une struct ses champs, et un enum le cas où il est, avec ses données. Un objet est une adresse : `print *zoe` montre ce
  qu'il contient. Un tableau de textes ou de tableaux est aussi une suite d'adresses, `print *noms[0]` : gdb s'arrête sur une de ses propres erreurs si on lui en dit plus.
- Une valeur qui peut manquer se montre avec `exists`, comme `{exists = true, value = 12}` ; un texte ou un objet qui manque vaut `0x0`.
- Une variable n'apparaît qu'après sa déclaration, et disparaît à la fin de son bloc.
- Le programme est un peu plus lent, car chaque variable reste en mémoire du début à la fin de sa méthode ; il fait la même chose.

### Du programme au processeur

| Étape | Fichiers | Rôle |
|---|---|---|
| instructions simples | [m_program.gp](../compiler/m_program.gp), `m_writer.gp`, `m_statements.gp`, `m_types.gp`, `m_builtins.gp` | partent de l'arbre vérifié ; [ownership.gp](../compiler/ownership.gp) dit qui garde chaque objet en vie, et [risks.gp](../compiler/risks.gp), quels appels peuvent lancer une erreur |
| les mêmes, plus rapides | [m_optimize.gp](../compiler/m_optimize.gp) | recopie les petites fonctions à la place de leur appel, calcule ce qui est connu d'avance, met à l'écart ce qui sert rarement |
| les récursions | [m_recursion.gp](../compiler/m_recursion.gp) | change le dernier appel d'une fonction à elle-même en boucle, et choisit combien de fois faire les autres sur place |
| ce qui n'est pas à refaire | [m_loops.gp](../compiler/m_loops.gp) | range les petites struct dans des registres, se sert de nouveau de ce qui est déjà calculé ou lu, sort des boucles ce qui n'y change pas |
| les petites boucles | [m_turns.gp](../compiler/m_turns.gp) | écrit leurs tours [l'un après l'autre](#de-petites-boucles-et-des-textes-plus-légers), quand leur nombre est connu |
| ce qui n'est pas à vérifier | [m_ranges.gp](../compiler/m_ranges.gp) | cherche entre quels nombres reste chaque valeur, et retire la vérification des calculs [qui ne peuvent pas dépasser](#ce-qui-ne-peut-pas-dépasser) |
| ce qui n'est pas à compter | [m_counts.gp](../compiler/m_counts.gp) | enlève les [références que rien ne peut voir](#des-références-que-lon-ne-compte-plus) |
| deux à la fois | [m_pairs.gp](../compiler/m_pairs.gp) | calcule [deux éléments en une instruction](#deux-nombres-à-la-fois) dans les petites boucles sur des tableaux |
| bibliothèques | [m_foreign.gp](../compiler/m_foreign.gp), [bridge.gp](../compiler/bridge.gp) | donnent et reprennent les valeurs comme le font les fonctions du C sur ce processeur ; le second écrit le pont vers un `.h` ou un `.c` |
| registres | [m_registers.gp](../compiler/m_registers.gp) | choisit ce qui reste dans l'un des registres du processeur, et ce qui va en mémoire |
| code machine | [m_select.gp](../compiler/m_select.gp), `m_machine.gp` | choisit les instructions qui font chacune des instructions simples ; `m_select_x64.gp` et `m_x64.gp` sont la part d'un x86-64, `m_select_arm64.gp` et `m_arm64.gp` celle d'un ARM64, qui écrivent leurs octets |
| exécutable | [m_image.gp](../compiler/m_image.gp), [m_elf.gp](../compiler/m_elf.gp), [m_pe.gp](../compiler/m_pe.gp), [carried.gp](../compiler/carried.gp) | les range dans un fichier que Linux sait lancer, ou Windows ; le dernier y ajoute les fichiers de `inside` |
| avec `--debug` | [m_debug.gp](../compiler/m_debug.gp) | décrit les lignes, les variables et les types, au format DWARF que lit gdb |

Pour savoir si une valeur déjà lue est encore bonne, chaque lecture et chaque écriture dit ce qu'elle regarde : le début d'un tableau, un nombre qu'il contient, l'adresse d'un objet qu'il
contient, un champ, un compteur de références. Remplir un élément ne change ni une longueur ni un champ. Deux tableaux, eux, sont peut-être le même : écrire dans l'un oblige à relire l'autre. Et rien de
ce que protège un test, comme `if (n != null)`, n'est lu avant ce test.

Le moteur, dans [runtime/engine](../runtime/engine), est du Gallop ordinaire, à une exception près : le bloc `extern "machine"` de `machine.gp` lui permet de lire
une adresse de la mémoire et d'appeler le système. Ces méthodes n'existent que là, dans `tracer.gp`, le débogueur, et dans `system.gp`, qui dit sur quelle machine est la commande : un programme n'y a pas accès. Seules les méthodes du moteur dont un programme se sert
vont dans son exécutable.

Ce qui dépend du système est à part : `linux/` et `windows/`, dans [runtime/engine](../runtime/engine) et dans ses dossiers `network/` et `graphics/`, ont les mêmes méthodes, écrites de
deux façons. Un exécutable reçoit la partie commune et l'une des deux. Linux ne donne pas les mêmes numéros à ce qu'on lui demande sur tous les processeurs : `linux/x64/` et `linux/arm64/` ne contiennent que ces numéros. Sous Windows, chaque appel nomme la fonction voulue, comme `ask("user32.GetDC", [fenetre])`, et le générateur
la note dans l'en-tête du fichier : c'est Windows qui la cherche au départ.

Quand un programme lance des tâches, chacune est faite par un fil de Linux, que [tasks.gp](../runtime/engine/tasks.gp) lui demande directement, ou par la bibliothèque
du C si le programme se sert d'une bibliothèque. Un registre du processeur, `gs` ou `tpidr_el0`, donne à chaque fil l'adresse de ce qui n'appartient qu'à lui : les champs `static`,
l'erreur en cours, le texte en construction et ses places libres en mémoire. Il ne prend donc presque jamais de verrou. Seuls les tâches, les canaux et
l'affichage sont communs. Les compteurs de références restent ordinaires, sans précaution particulière, puisqu'un objet n'appartient qu'à une tâche à la fois ; ceux des
textes écrits dans le programme, dont toutes peuvent se servir, ne bougent jamais. Un programme sans tâche n'a rien de tout cela.

- `make machine` vérifie tout cela. Les programmes de `tests/ok/`, `tests/panique/` et `tests/essais/` se lancent deux fois, avec et sans `--debug`, où rien n'est optimisé :
  le résultat doit être le même, sans objet oublié. Des textes JSON tirés au hasard sont comparés à ce qu'en dit Python.
- [tests/hasard_bibliotheques.py](../tests/hasard_bibliotheques.py) fabrique de petites bibliothèques en C, avec des fonctions et des struct tirées au hasard, et les appelle depuis
  Gallop, une fois sur deux par un pont : chaque côté doit voir exactement ce que l'autre lui a donné.
- [tests/hasard_taches.py](../tests/hasard_taches.py) invente des types et des objets qui se partagent, et les fait passer dans une tâche, un canal, `parallelMap`, un champ
  `static` ou une exception. Le programme doit afficher la même chose avec et sans `--debug`, et construit par la version de `bootstrap/`, sans rien oublier en mémoire.
- [tests/hasard_octets.py](../tests/hasard_octets.py) fait passer des tableaux d'octets par des variables, des champs, des méthodes et des fichiers tirés au hasard. Rangés
  serrés ou non, ils doivent donner la même chose, avec `--debug` et avec la version précédente de Gallop.
- [tests/hasard_sauts.py](../tests/hasard_sauts.py) invente des boucles qui comptent sous toutes sortes de conditions : écrites [sans saut](#des-boucles-plus-régulières) ou non, elles
  doivent compter pareil.
- [tests/hasard_paires.py](../tests/hasard_paires.py) invente des boucles sur des tableaux, parfois deux fois le même, avec des indices décalés et des arrêts en route : faites
  [deux éléments à la fois](#deux-nombres-à-la-fois) ou non, elles doivent donner les mêmes nombres.
- [tests/hasard_tours.py](../tests/hasard_tours.py) invente de [petites boucles](#de-petites-boucles-et-des-textes-plus-légers) l'une dans l'autre, sur des grilles et de petits tableaux, d'où l'on sort en route :
  elles doivent donner la même chose que leurs tours soient écrits l'un après l'autre ou non.
- [tests/hasard_limites.py](../tests/hasard_limites.py) invente des calculs tout près du plus grand et du plus petit `int`, dans des boucles, des tableaux et des récursions. Python, dont les entiers
  n'ont pas de fin, dit pour chaque appel la réponse exacte, ou [l'arrêt et ses deux nombres](#un-nombre-trop-grand).
- [tests/recursions.py](../tests/recursions.py) remplit la pile de toutes les façons : des appels petits ou énormes, seuls ou à deux, dans le programme, dans une tâche ou dans plusieurs à la fois. Chacun doit s'arrêter
  avec [son message](#une-méthode-qui-sappelle-sans-fin).
- [tests/hasard_comptes.py](../tests/hasard_comptes.py) fait disparaître des objets au milieu de boucles qui les parcourent, les gardent ou les échangent. Leurs destructeurs doivent
  se lancer au même moment, que les [références](#des-références-que-lon-ne-compte-plus) soient toutes comptées ou non.
- [tests/hasard_constantes.py](../tests/hasard_constantes.py) lit, garde, modifie et partage des lignes de [constantes](#constantes) tirées au hasard. Le programme doit afficher
  la même chose que si une méthode refaisait le tableau à chaque fois : une constante ne change donc jamais.
- [tests/arm64.py](../tests/arm64.py) fait ces programmes pour les deux processeurs, et compare ce qu'ils affichent : voir [Pour un processeur ARM64](#pour-un-processeur-arm64).
- [m_random.gp](../compiler/m_random.gp) éprouve l'optimisation, les registres et le code machine seuls : des fonctions tirées au hasard sont d'abord suivies pas à pas, puis traduites, et
  l'exécutable doit donner les mêmes nombres. Elles imitent ce que font les vrais programmes : des boucles sur des objets et des tableaux qui sont parfois les mêmes, des
  adresses peut-être nulles, des indices vérifiés, des struct, des récursions, des `int?`. Ces derniers ont montré qu'un nombre rempli à un seul endroit, mais lu avant, comme celui d'un `int?` d'abord
  `null`, change d'un tour de boucle à l'autre : l'optimisation et le choix des registres cherchent donc ceux qui sont dans ce cas, et ne les croient plus fixes.
- [m_random_counts.gp](../compiler/m_random_counts.gp) éprouve de même l'étape qui enlève ces références, sur des fonctions justes ou abîmées exprès.
- [m_random_ranges.gp](../compiler/m_random_ranges.gp) suit pas à pas des programmes dont les nombres sont souvent au bord de ce que contient un `int`, et vérifie que chaque valeur reste
  dans les [limites](#ce-qui-ne-peut-pas-dépasser) que le compilateur lui a trouvées.
- [tests/hasard_programmes.py](../tests/hasard_programmes.py) invente de vrais programmes : des méthodes se donnent des struct, des objets, des tableaux et des
  dictionnaires, les changent dans des boucles et s'appellent elles-mêmes. Avec et sans `--debug`, et avec la version précédente de Gallop, ils doivent afficher la même
  chose, ou s'arrêter au même endroit.
- [tests/ordre.py](../tests/ordre.py) mélange les méthodes et les types de ces mêmes programmes : leur ordre ne compte pas, et la réponse ne doit pas changer.
- [tests/moving.gp](../tests/moving.gp) relance ces programmes avec un moteur où les textes et les tableaux changent de place à chaque ajout, et où toute place
  rendue est remplie de déchets : une méthode du moteur qui garde une adresse trop longtemps se trompe alors dès le premier programme.
- [tests/debogueur.py](../tests/debogueur.py) parle à `gallop debug` comme le ferait un éditeur : où le programme s'arrête, ce que contiennent ses variables, les erreurs, les
  tâches. Puis il avance pas à pas dans tous ceux de `tests/ok/` en montrant tout : suivre un programme ne doit rien changer à ce qu'il fait.
- [tests/debogage.py](../tests/debogage.py) suit des programmes dans gdb et compare ce qu'il montre, puis avance pas à pas dans tous ceux de `tests/ok/`, en regardant
  chaque variable : gdb ne doit jamais se plaindre.
- [tests/reseau.py](../tests/reseau.py) et [tests/fenetre.py](../tests/fenetre.py) mettent à l'épreuve le reste du moteur ; [tests/noms.py](../tests/noms.py) compare les adresses que trouve le
  moteur pour un nom de site à celles que donne le système, puis lui envoie des réponses abîmées.
- La variable `GALLOP_TRACE`, si elle existe, montre les instructions simples de chaque méthode et l'adresse où elle commence, pour chercher une faute du générateur.

### Gallop et le C

Jusqu'au 26 décembre 2026, Gallop traduisait un programme en C, puis le confiait à GCC ou Clang. C'était le chemin le plus court pour commencer : leurs optimisations, tous
leurs processeurs et gdb, sans rien écrire. Mais il fallait un compilateur C sur chaque ordinateur où l'on programme, presque toute l'attente venait de lui, et le
moteur de chaque programme, près de 7 000 lignes, était écrit en C.

Le code machine a d'abord été écrit à côté, sous une option, jusqu'à ce que les mêmes programmes donnent le même résultat des deux façons. Puis le C a été retiré.
Trois essais, gardés dans [archive/essais-code-machine](../archive/essais-code-machine), avaient montré d'avance que c'était possible.
