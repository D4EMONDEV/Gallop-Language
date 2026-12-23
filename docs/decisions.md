# Décisions d'implémentation

La [spécification 0.1](specification-0.1.md) laisse volontairement des points ouverts. Ce
document décrit comment le compilateur les tranche.

## Validé

Choix confirmés par l'auteur du langage le 22 décembre 2026.

| Sujet | Décision |
|---|---|
| Taille de `int` | 64 bits signés |
| `10.5` sans type indiqué | `double`, sauf là où un `float` est attendu |
| `printf` | n'ajoute pas de retour à la ligne, comme en C ; `println` en ajoute un |
| `null` | interdit par défaut ; `T?` autorise `null` et oblige à le tester, pour tous les types |
| Créer un objet | accolades, ou constructeur si la classe en déclare un |
| Tableaux | `int[]`, extensibles, partagés comme un objet ; `.copy()` pour une copie |
| Parcours d'un tableau | `for (let x in t)` |
| Tri | `t.sort()` et `t.sortBy(x => critère)` modifient le tableau lui-même |
| Retirer au milieu | `t.removeAt(position)` |
| Fonction écrite sur place | `x => valeur`, ou `(x: int) => { ... return ...; }` |
| Type d'une fonction | `(int) => bool` ; sans valeur renvoyée : `(string) => void` |
| `var` utilisée par une fonction | partagée : la fonction voit et peut faire les changements |
| Méthode comme valeur | par son nom sans parenthèses : `numbers.filter(isEven)` |
| Longueur et indices d'un texte | en caractères : `"Épona".length` vaut 5 |
| Un caractère | type `char`, écrit `'a'` |
| Texte vers nombre | `toInt()` et `toDouble()` renvoient `int?` et `double?`, `null` en cas d'échec |
| Saisie | `readLine()` renvoie une `string?`, `null` à la fin de l'entrée |
| Lire et écrire un fichier | `readFile(chemin)`, `readLines(chemin)`, `writeFile(chemin, texte)`, `appendFile(chemin, texte)` |
| Fichier illisible | `null` à la lecture, `false` à l'écriture |
| Arguments du programme | `method main(args: string[])`, facultatif |
| Utiliser un autre fichier | `import lexer;`, ou `import outils.texte;` pour `outils/texte.gp` |
| Ce qu'un fichier rend utilisable | tout, sauf ce que `private` précède |
| Imports en chaîne | non : chaque fichier importe lui-même ce qu'il utilise |
| Même nom dans deux fichiers | erreur, seulement si ce nom est utilisé |
| `enum` | chaque cas peut transporter des données : `Circle(radius: double)` |
| Nom d'un cas | `Direction.North` ; dans un `match`, `North` suffit |
| `match` | `North => ...;`, un seul cas exécuté, sans `break` |
| Dictionnaires | `int[string]`, écrits `["Zoé": 12]`, partagés comme un tableau |
| Clé absente | `ages["Max"]` est un `int?`, donc `null` |
| Parcours d'un dictionnaire | `for (let name, age in ages)`, clé puis valeur |
| `match` comme valeur | permis : `let text = match (d) { ... };` |
| `if` comme valeur | `let text = if (n > 1) "points" else "point";`, sans accolades |

Tout le reste est **provisoire** : ce que fait le compilateur aujourd'hui, pas une règle
définitive du langage.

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
- À côté d'une valeur `float`, les décimaux écrits en toutes lettres sont des `float` : si `x` en est un,
  `[1.5, x]` est un `float[]`, quels que soient le nombre et l'ordre des éléments.
- Une variable `Player[]` ne se convertit pas en `Player?[]` : le tableau est partagé, et on pourrait
  alors y ranger un `null` à l'insu de son propriétaire.
- `Player?[]` est un tableau dont les éléments peuvent être `null` ; `Player[]?` est un tableau qui
  peut lui-même être `null`.
- `for (let x in t)` relit la longueur à chaque tour : le corps peut modifier le tableau.
- `==` n'est pas défini entre tableaux, pour ne pas laisser croire que le contenu est comparé.
- Un élément struct se modifie sur place : `points[0].x = 1.0;`.

### Opérations

```gallop
class Runner {
    let name: string;
    var score: int;
}

method(string) podium(runners: Runner[]) {
    let ranked = runners.filter(r => r.score > 0);  // un nouveau tableau
    ranked.sortBy(r => -r.score);                   // du plus grand au plus petit
    return ranked.map(r => r.name).join(", ");
}
```

| Opération | Résultat |
|---|---|
| `t[i]`, `t.length` | élément à la position `i`, nombre d'éléments |
| `t.push(x)`, `t.pop()` | ajoute à la fin, retire et renvoie le dernier |
| `t.insert(i, x)`, `t.removeAt(i)` | ajoute à la position `i`, retire et renvoie l'élément `i` |
| `t.sort()`, `t.sortBy(x => critère)`, `t.reverse()` | modifient `t`, ne renvoient rien |
| `t.indexOf(x)`, `t.contains(x)` | `int?`, `bool` |
| `t.find(x => condition)` | le premier qui convient, ou `null` |
| `t.filter(x => condition)` | un nouveau tableau de ceux qui conviennent |
| `t.map(x => valeur)` | un nouveau tableau des valeurs calculées |
| `t.any(x => condition)`, `t.all(x => condition)` | `bool` ; sur un tableau vide, `false` et `true` |
| `t.slice(debut, fin)` | une copie de `debut` inclus à `fin` exclu ; sans `fin`, jusqu'au bout |
| `t.join(separateur)` | un `string[]` assemblé en un texte |
| `t.copy()` | une copie |

- `x => ...` est une [fonction](#fonctions). Une fonction rangée dans une variable ou une méthode
  désignée par son nom conviennent aussi : `t.filter(isEven)`.
- `sort` classe les nombres, les `char` et les `string` ; `sortBy` attend un critère de l'un de ces types.
- Le tri est stable : à critère égal, l'ordre de départ est conservé. Pour trier par nom puis par score,
  on trie donc d'abord par nom, puis par score.
- Le critère est calculé une seule fois par élément.
- Les `string` se classent par code Unicode : les majuscules avant les minuscules, et les lettres
  accentuées après `z`. Un classement alphabétique français reste à faire.
- `nan` est classé en dernier.
- `indexOf` et `contains` comparent comme `==` : le contenu des `string`, l'identité des objets. Pour une
  struct ou une valeur facultative, il faut `find` ou `any`.
- `any`, `all` et `find` s'arrêtent dès que la réponse est connue.
- Un critère de tri qui ajoute ou retire des éléments arrête le programme.

## Dictionnaires

`int[string]` se lit « des `int`, rangés par `string` ».

```gallop
method(int[string]) countWords(text: string) {
    let counts: int[string] = [];       // vide : le type est nécessaire
    for (let word in text.split(' ')) {
        counts[word] = counts.get(word, 0) + 1;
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
| `d.get(k, defaut)` | la valeur, ou `defaut` si la clé est absente |
| `d.contains(k)` | `bool` |
| `d.remove(k)` | `bool` : la clé était-elle présente ? |
| `d.length`, `d.copy()` | comme pour un tableau |
| `d.keys()`, `d.values()` | de nouveaux tableaux |

- Une clé est de type `string`, `int`, `char`, `bool` ou enum sans données. Pas de décimaux : `0.1 + 0.2`
  ne retrouverait pas `0.3`.
- Le parcours suit l'ordre d'ajout. Remplacer une valeur garde sa place ; supprimer puis rajouter une clé
  la met à la fin. `for (let k in d)` parcourt seulement les clés.
- Le corps d'un `for` peut modifier le dictionnaire : une entrée supprimée n'est plus visitée, une entrée
  ajoutée le sera.
- `d[k] += 1` est refusé, car la clé peut être absente : écrire `d[k] = d.get(k, 0) + 1`.
- `d[k]!` arrête le programme si la clé est absente. Pour une struct, il donne une copie : il faut la
  modifier puis la réaffecter.
- Le défaut de `get` est toujours évalué, même si la clé est présente.
- Dans un littéral, deux clés constantes identiques sont refusées.
- Si les valeurs sont déjà facultatives (`int?[string]`), `d[k]` ne distingue pas une clé absente d'une
  valeur `null` ; `contains` le fait.
- `==` n'est pas défini entre dictionnaires, comme entre tableaux.
- Les crochets s'enchaînent de gauche à droite : `int[][string]` range des `int[]` par nom, et
  `int[string][]` est un tableau de dictionnaires.

## Texte et saisie

```gallop
method(int) countDigits(text: string) {
    var count = 0;
    for (let c in text) {
        if (c >= '0' && c <= '9') {
            count++;
        }
    }
    return count;
}

method askAge() {
    let line = readLine("Ton âge : ");
    if (line == null) {
        return;
    }
    let age = line.trim().toInt();
    if (age != null) {
        println("Dans un an : ${age + 1}");
    }
}
```

| Opération | Résultat |
|---|---|
| `s.length`, `s[i]` | nombre de caractères, caractère à l'indice `i` |
| `s.substring(debut, fin)` | de `debut` inclus à `fin` exclu ; sans `fin`, jusqu'au bout |
| `s.indexOf(x)` | `int?`, `null` si `x` est absent |
| `s.contains(x)`, `s.startsWith(x)`, `s.endsWith(x)` | `bool` |
| `s.split(x)` | `string[]` ; le séparateur ne peut pas être vide |
| `s.trim()` | sans espaces, tabulations ni fins de ligne aux extrémités |
| `s.toInt()`, `s.toDouble()` | `int?`, `double?` ; tout le texte doit être un nombre, sans espace |

- Là où `x` est un texte à chercher, un `char` convient aussi : `s.split(',')`.
- Une chaîne n'est pas modifiable : `s[0] = 'x'` est refusé. `s += 'x'` construit une nouvelle valeur.
- Un « caractère » est un code Unicode. Certains emojis composés en comptent donc plusieurs.
- Lire un indice au hasard dans un long texte accentué demande de le parcourir. Un texte sans accent,
  ou lu dans l'ordre, est toujours rapide.
- `int(c)` donne le code d'un caractère et `char(n)` l'inverse. Les `char` se comparent par leur code.
- Une chaîne est toujours de l'UTF-8 valide. Un octet invalide lu par `readLine`, dans un fichier ou dans un
  argument, devient `�`.
- `readLine` retire la fin de ligne. Le message affiché avant la saisie est facultatif.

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
| `deleteFile(chemin)` | `bool` ; efface un fichier, jamais un dossier |
| `deleteFolder(chemin)` | `bool` ; efface un dossier, seulement s'il est **vide** |
| `createTempFolder()` | `string?`, le chemin d'un dossier neuf et vide, dans `TMPDIR` ou `/tmp` |

- Un chemin relatif part du dossier où le programme est lancé, pas de celui où il se trouve.
- La raison d'un échec n'est pas donnée. Ignorer le résultat de `writeFile` est permis : l'échec passe
  alors inaperçu.
- `writeFile` et `appendFile` n'ajoutent pas de fin de ligne, comme `printf`.
- `readLines` accepte les fins de ligne de Windows. Un fichier vide donne un tableau vide.
- La marque invisible que certains logiciels Windows placent au début d'un fichier est retirée.
- Seul le texte UTF-8 est fidèle. Relire puis réécrire une image ou un vieux fichier Latin-1 l'abîmerait,
  car ses octets invalides deviennent `�`.
- Le fichier entier est en mémoire. La lecture au fil de l'eau, utile pour plusieurs Go, reste à faire.
- Le dossier de `createTempFolder` n'est pas effacé tout seul. Seul l'utilisateur du programme peut le lire.
- `args` contient ce qui suit le fichier `.gp`, sans le nom du programme. Les options de `gallop run` se
  placent donc avant le fichier : `gallop run --leak-check x.gp notes.txt`.

## Erreurs, réglages et autres programmes

```gallop
method(int) main() {
    let chosen = getEnv("EDITOR");
    let editor = if (chosen != null) chosen else "nano";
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
| `getEnv(nom)` | `string?`, un réglage du système (variable d'environnement) ; `null` s'il n'existe pas |
| `runProgram(programme, arguments)` | `int?`, le code de fin ; `null` si le programme n'a pas pu être lancé |

- `gallop run x.gp > copie.txt` met dans le fichier ce qu'écrit `println`, et laisse à l'écran ce qu'écrit
  `eprintln`. Quand tout va à l'écran, l'ordre du programme est respecté.
- `runProgram` attend la fin de l'autre programme. Celui-ci affiche et lit directement dans le terminal : son
  texte n'est pas récupéré.
- Chaque argument est transmis tel quel, même s'il contient des espaces, des `*` ou des `;`. Pour écrire une
  ligne comme dans un terminal : `runProgram("sh", ["-c", "ls *.gp | wc -l"])`.
- Un nom sans `/` est cherché dans les dossiers de `PATH`, comme dans un terminal.
- Un programme arrêté brusquement donne 128 + le numéro du signal : 139 pour un accès interdit à la mémoire.
- Pendant l'attente, Ctrl-C arrête l'autre programme mais pas celui-ci, qui peut ainsi finir son travail, par
  exemple effacer ses fichiers provisoires.

## Plusieurs fichiers

```gallop
// main.gp
import outils.texte;

method main() {
    println(encadre("Bonjour"));
}
```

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
  son fichier principal.
- `private` se place devant `method`, `class`, `struct` ou `enum`. Il n'existe pas encore pour les membres
  d'une classe.
- Deux fichiers peuvent s'importer l'un l'autre. L'ordre des imports ne change rien.
- Un nom déclaré dans deux fichiers visibles, dont le fichier courant, est refusé là où il est utilisé :
  aucun des deux ne l'emporte en silence. Il faut renommer, ou rendre l'un des deux `private`.
- Des méthodes de même nom mais de paramètres différents restent des surcharges, même dans deux fichiers.
- Une valeur dont le type n'est pas importé s'utilise normalement. Seul le nom du type demande l'import.
- Chaque fichier peut avoir son `main`, pour l'essayer seul. Seul compte celui du fichier donné à gallop, et
  aucun autre fichier ne peut l'appeler.
- Un nom de fichier importé contient des lettres, des chiffres et `_`, sans commencer par un chiffre. Un
  mot-clé convient : `import match;`.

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

- `match` examine un enum, un `int`, un `char`, une `string` ou un `bool`, et leurs versions `T?`.
- **Tous les cas doivent être traités**, sinon le compilateur donne la liste de ceux qui manquent.
  Ajouter un cas à un enum signale ainsi chaque `match` à compléter. `else` couvre le reste ; il est
  obligatoire pour `int`, `char` et `string`, et vient toujours en dernier.
- Un cas répété est refusé. Un `else` inutile donne un avertissement.
- Un motif est un cas d'enum, une constante ou `null`. Plusieurs motifs se séparent par des virgules.
- `Circle(r)` nomme les données du cas, dans l'ordre de la déclaration ; `_` en ignore une, et `Circle`
  seul les ignore toutes. Ces noms ne sont pas modifiables.
- Pour une variable `T?`, elle est considérée non `null` dans les cas qui ne traitent pas `null`.
- `break` et `continue` dans un `match` agissent sur la boucle qui l'entoure.
- Comme valeur, chaque cas donne une expression, et toutes doivent avoir un type commun. Seule celle du
  cas choisi est évaluée.
- Un enum sans données se compare avec `==` et s'affiche par son nom. Si un cas transporte des données,
  ni l'un ni l'autre : il faut un `match`.
- Une valeur d'enum est immuable et peut contenir son propre type, pour un arbre par exemple :
  `enum Tree { Leaf, Branch(left: Tree, value: int, right: Tree) }`.
- Un enum ne se convertit pas en `int`, et ses cas n'ont pas de numéro.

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

- `int` : 64 bits signés, le débordement reboucle. `float` : 32 bits. `double` : 64 bits.
- Seules les conversions qui élargissent sont implicites : `int` → `float` → `double`.
  Les autres s'écrivent `int(x)`, `float(x)`, `double(x)`, `char(x)`, `string(x)`.
- `int(x)` tronque vers zéro et sature aux bornes ; `nan` donne 0.
- `7 / 2` vaut `3`. Une division entière par zéro arrête le programme avec sa position.
- `+` concatène des `string` et des `char`, jamais un nombre : l'interpolation est là pour ça.
- `==` compare le contenu des `string` et l'identité des objets. Il n'existe pas encore pour les struct.

## Variables, champs et paramètres

- `let x: float = 1.5;` précise un type. Une variable locale reçoit toujours une valeur initiale.
- Les paramètres ne sont pas modifiables.
- Une `struct` déclarée avec `let` est entièrement immuable. Un objet désigné par un `let`
  reste modifiable à travers ses champs `var`.
- Un champ peut avoir une valeur par défaut : `var health: int = 100;`. Un champ `T?` vaut `null` par défaut.
- Dans une classe, `health` et `this.health` désignent le même champ, sauf si une variable locale le masque.

## Contrôle

- `if`, `else if`, `else`, `while`, `for (init; condition; pas)`, `break`, `continue`. Accolades obligatoires.
- `=`, `+=`, `++` et les autres sont des instructions, pas des expressions : `if (x = 5)` est refusé.
- L'évaluation se fait toujours de gauche à droite, y compris pour les arguments.
- `main` peut aussi être `method(int) main()` ; la valeur renvoyée est le code de sortie.

### Choisir une valeur

```gallop
method(string) grade(score: int) {
    return if (score >= 16) "A"
        else if (score >= 10) "B"
        else "C";
}

method(int) orZero(x: int?) {
    return if (x != null) x else 0;     // ici, x est un int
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
pourrait les modifier entre le test et l'utilisation. `x!` affirme que `x` n'est pas `null`
et arrête le programme si c'est faux.

Pour afficher, comparer ou calculer avec une valeur `int?`, `string?`, etc., il faut d'abord la tester.

## Mémoire

- Classes, chaînes, tableaux, dictionnaires et enums avec données sont comptés par références ; les struct sont copiées, et copier une struct
  retient les références qu'elle contient.
- Un objet est libéré dès que sa dernière référence disparaît : à la fin du bloc, à la
  réaffectation, ou à la fin de l'instruction pour une valeur temporaire.
- `weak var parent: Node?;` ne garde pas l'objet en vie et se lit `null` quand il est mort.
- **Un cycle de références fortes n'est pas libéré**, y compris à travers un tableau, un dictionnaire ou une
  fonction. Il faut rendre un des côtés `weak`.
  `gallop run --leak-check` signale les objets oubliés.
- Le comptage n'est pas atomique : à revoir avant d'introduire des threads.

## Pas encore disponible

Tableaux de taille fixe, majuscules et minuscules, création d'un dossier et liste de son contenu, texte affiché
par un programme lancé, arrêt immédiat du programme, destructeurs, méthodes de struct, variables globales,
`private` pour les membres d'une classe, et les autres mots-clés de la section 9 de la spécification.
Utiliser l'un de ces mots donne un message clair.

## Un compilateur écrit en Gallop

Le compilateur est lui-même un programme Gallop, dans `compiler/` :

| Étape | Fichiers |
|---|---|
| Le lexer découpe le texte en jetons | [lexer.gp](../compiler/lexer.gp), [token.gp](../compiler/token.gp) |
| Le parser range les jetons en arbre | [parser.gp](../compiler/parser.gp), [ast.gp](../compiler/ast.gp) |
| Les fichiers importés sont chargés | [modules.gp](../compiler/modules.gp) |
| Les déclarations reçoivent leurs types | [declarations.gp](../compiler/declarations.gp), [type.gp](../compiler/type.gp) |
| Les expressions reçoivent leurs types | [checker.gp](../compiler/checker.gp), [conversions.gp](../compiler/conversions.gp), [typed.gp](../compiler/typed.gp) |
| Les appels choisissent leur surcharge | [calls.gp](../compiler/calls.gp) |
| Les instructions sont vérifiées | [statements.gp](../compiler/statements.gp) |
| Les `null` et les champs déjà remplis sont suivis | [flow.gp](../compiler/flow.gp) |
| Les expressions deviennent du C | [c_writer.gp](../compiler/c_writer.gp), [c_builtins.gp](../compiler/c_builtins.gp), [c_lambdas.gp](../compiler/c_lambdas.gp) |
| Les instructions et les déclarations aussi | [c_statements.gp](../compiler/c_statements.gp), [c_program.gp](../compiler/c_program.gp) |
| La ligne de commande enchaîne ces étapes | [gallop.gp](../compiler/gallop.gp) |

Il faut donc un compilateur Gallop pour construire le compilateur Gallop. Le projet garde pour cela
`bootstrap/gallop.c`, le C que le compilateur a produit pour lui-même :

1. `make` compile `bootstrap/gallop.c` avec le compilateur C, ce qui donne `build/seed` ;
2. `build/seed` compile `compiler/gallop.gp`, ce qui donne `./gallop`.

- Pour ajouter une nouveauté au langage : modifier `compiler/`, puis `make test`. Le compilateur ne peut pas
  encore l'utiliser dans son propre code, car `build/seed` ne la connaît pas.
- `make bootstrap` relance les tests, puis remplace `bootstrap/gallop.c` par le C de la version actuelle. À partir
  de là, le compilateur peut utiliser la nouveauté lui-même.
- `make self`, que `make test` lance d'abord, fait compiler le compilateur par lui-même : le résultat doit
  produire le même C que lui, octet par octet.
- `make test` compte les résultats qui ont changé depuis la version de `bootstrap/` (C produit, erreurs, arbres), et
  `make compare` les montre. Une référence relâchée trop tôt, par exemple, se voit là avant de se voir à l'exécution.
  Après une simple réorganisation du code, il ne doit rien trouver.
- `compiler/runtime.gp` contient le texte de `runtime/gallop_rt.h`, que chaque programme embarque. `make` le
  réécrit quand le runtime change.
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
  après laquelle rien ne s'exécute. C'est tout ce que la génération de C a besoin de savoir.
- `make test` donne aussi au compilateur 4 500 textes et programmes tirés au hasard, corrects ou abîmés, d'un ou
  de plusieurs fichiers. Il ne doit jamais s'arrêter brusquement ni oublier un objet, et le C produit doit être
  valide. `tests/commandes.txt` montre ce que donnent 75 lignes de commande.
- `readFile` remplace par `�` un octet qui n'est pas de l'UTF-8. Le compilateur refuse donc aussi un vrai `�`
  dans une chaîne, qui peut s'écrire `\u{FFFD}`, et ne sait pas ouvrir un fichier dont le nom contient un tel
  octet.
- Un programme lancé par `gallop run` qui renvoie lui-même 134, 137, 139 ou un autre code réservé aux arrêts
  brusques est annoncé à tort comme interrompu.

## Pourquoi générer du C

Le compilateur produit du C, puis appelle GCC ou Clang. Gallop profite ainsi tout de suite de
leurs optimisations, de toutes leurs architectures et de gdb. Le générateur
([c_program.gp](../compiler/c_program.gp)) lit un arbre déjà vérifié et ne prend aucune décision de typage :
le remplacer par LLVM ou par un assembleur maison ne touchera pas aux autres phases.
