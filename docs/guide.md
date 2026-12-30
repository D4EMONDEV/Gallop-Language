# Apprendre Gallop

Ce guide part de zéro : il suffit de savoir ouvrir un terminal. Chaque chapitre se lit en quelques minutes et s'appuie sur les précédents. Si vous
programmez déjà, commencez par [Si vous connaissez un autre langage](#si-vous-connaissez-un-autre-langage), puis parcourez les exemples.

Tous les exemples fonctionnent : à chaque vérification de Gallop, ils sont lancés, et ce qu'ils affichent est comparé à ce que montre ce guide. Seuls le jeu du chapitre 7 et la fenêtre
du chapitre 19 ne sont pas lancés, mais seulement compilés.

1. [Un premier programme](#1-un-premier-programme)
2. [Donner un nom à une valeur](#2-donner-un-nom-à-une-valeur)
3. [Choisir et répéter](#3-choisir-et-répéter)
4. [Écrire ses méthodes](#4-écrire-ses-méthodes)
5. [Du texte](#5-du-texte)
6. [Des tableaux](#6-des-tableaux)
7. [Quand il n'y a rien : null](#7-quand-il-ny-a-rien--null)
8. [Des dictionnaires](#8-des-dictionnaires)
9. [Regrouper des valeurs : struct](#9-regrouper-des-valeurs--struct)
10. [Des objets : class](#10-des-objets--class)
11. [Une valeur parmi quelques-unes : enum](#11-une-valeur-parmi-quelques-unes--enum)
12. [Des objets qui se ressemblent](#12-des-objets-qui-se-ressemblent)
13. [Donner une méthode à une autre](#13-donner-une-méthode-à-une-autre)
14. [Quand quelque chose se passe mal](#14-quand-quelque-chose-se-passe-mal)
15. [Garder des données dans un fichier](#15-garder-des-données-dans-un-fichier)
16. [Vérifier son programme](#16-vérifier-son-programme)
17. [Plusieurs fichiers et paquets](#17-plusieurs-fichiers-et-paquets)
18. [Un programme complet](#18-un-programme-complet)
19. [Une fenêtre](#19-une-fenêtre)
20. [Et ensuite](#20-et-ensuite)

[Aide-mémoire](#aide-mémoire)

## 1. Un premier programme

Installez d'abord Gallop. Sous Linux, avec `git` et `make`, cela prend moins d'une minute :

```bash
git clone https://github.com/D4EMONDEV/Gallop-Language.git
cd Gallop-Language
make
make install install-vscode
```

La dernière ligne range la commande `gallop` dans `~/.local/bin`, et son extension dans VS Code ; sans VS Code, écrivez seulement `make install`. Si quelqu'un vous a donné un
[installateur](decisions.md#installer), pour Linux ou [pour Windows](decisions.md#installer-sous-windows), ce seul fichier suffit : il n'a besoin d'aucun droit particulier, et dit ce qu'il
fait.

La commande `gallop` est alors disponible dans chaque nouveau terminal. S'il ne la trouve pas, fermez puis rouvrez votre session : certains systèmes ne regardent dans `~/.local/bin` qu'à
cet instant. Écrivez ceci dans un fichier `bonjour.gp` :

<!-- fichier: bonjour.gp -->
```gallop
method main() {
    println("Bonjour !");
}
```

Puis, dans le même dossier :

```console
$ gallop run bonjour.gp
Bonjour !
```

- `method main() { ... }` est l'endroit où commence tout programme.
- `println` affiche une ligne.
- Une instruction se termine par `;`.
- Ce qui suit `//` est un commentaire : Gallop l'ignore jusqu'à la fin de la ligne. Un long commentaire s'écrit entre `/*` et `*/`.

Trois commandes suffisent pour commencer :

| Commande | Ce qu'elle fait |
|---|---|
| `gallop run bonjour.gp` | lance le programme |
| `gallop check bonjour.gp` | cherche les erreurs, sans le lancer |
| `gallop build bonjour.gp` | en fait un programme à part, `bonjour`, qui se lance sans Gallop par `./bonjour` |
| `gallop build --windows bonjour.gp` | de même pour quelqu'un qui a Windows : `bonjour.exe` |
| `gallop build --arm64 bonjour.gp` | de même pour un ordinateur sous Linux à [processeur ARM64](decisions.md#pour-un-processeur-arm64), comme un Raspberry Pi |

Une erreur dit où elle se trouve, et souvent comment la corriger. Oublions un point-virgule :

<!-- fichier: rate.gp -->
```gallop
method main() {
    let nom = "Zoé"
    println("Bonjour ${nom} !");
}
```

```console
$ gallop check rate.gp
╭─ Erreur ── rate.gp:2:20
│
│  let nom = "Zoé"
│                 ^
│  Il manque « ; » à la fin de l'instruction.
╰─

1 erreur
```

Quand une ligne est permise mais ne fait sûrement pas ce que l'on croit, Gallop le signale par une `Attention`, et lance quand même le programme.

Dans VS Code, l'extension de Gallop ajoute les couleurs, ces erreurs soulignées pendant que l'on tape, et des boutons « Lancer » et « Déboguer ».

**Dans la suite, un exemple sans `method main()` montre seulement ce qu'elle contient.** Pour l'essayer, placez-le entre ses accolades. Dans les messages, `essai.gp:2:1` est
alors la ligne 2 de l'exemple, tel que vous le lisez.

## 2. Donner un nom à une valeur

```gallop
let prenom = "Zoé";
var age = 12;
age += 1;
println("${prenom} a ${age} ans");
```

```text
Zoé a 13 ans
```

- `let` donne un nom à une valeur qui ne changera pas, `var` à une valeur qui peut changer. Préférez `let` : on sait alors, en le lisant, que rien ne la modifie.
- `${...}` place une valeur, ou un calcul, au milieu d'un texte.

Changer une valeur `let` est une erreur, trouvée avant même de lancer le programme :

<!-- refusé -->
```gallop
let prenom = "Zoé";
prenom = "Léa";
```

```text
╭─ Erreur ── essai.gp:2:1
│
│  prenom = "Léa";
│  ^^^^^^
│  Tu ne peux plus changer « prenom » : il est déclaré avec « let ».
│
├─ essai.gp:1:5 ── Déclaré ici
│  let prenom = "Zoé";
│      ^^^^^^
╰─ Solution : déclare-le avec « var ».
```

Chaque valeur a un **type**, que Gallop devine :

| Type | Exemples |
|---|---|
| `int` | `12`, `-3`, `1_000_000` |
| `double` | `2.5`, `0.1` |
| `string` | `"Zoé"` |
| `char` | `'a'`, un seul caractère |
| `bool` | `true`, `false` |

On peut l'écrire, `let prix: double = 3;`, et c'est parfois nécessaire. Un type ne change jamais : une variable qui contient un `int` ne contiendra jamais un texte.

Les calculs s'écrivent `+`, `-`, `*`, `/` et `%`, le reste d'une division, qui marche aussi avec une virgule : `370.5 % 360` vaut 10.5. **Entre deux `int`, la division donne un `int`** :

```gallop
println(7 / 2);
println(7 % 2);
println(7 / 2.0);
println(int(3.9));          // retire ce qui suit la virgule
println(round(3.9));        // le plus proche
println(double(7) / 2);
```

```text
3
1
3.5
3
4
3.5
```

Un `int` peut contenir de très grands nombres, jusqu'à 9 223 372 036 854 775 807. Si un calcul va plus loin, le programme [s'arrête et le dit](decisions.md#un-nombre-trop-grand), au lieu de donner
un résultat faux.

## 3. Choisir et répéter

```gallop
let note = 14;
if (note >= 16) {
    println("Bravo !");
} else if (note >= 10) {
    println("C'est bien.");
} else {
    println("Courage.");
}
```

```text
C'est bien.
```

- On compare avec `==`, `!=`, `<`, `<=`, `>` et `>=`. Un seul `=` donne une valeur.
- `&&` veut dire « et », `||` « ou », `!` « non » : `if (age >= 12 && !estAbsent) { ... }`.
- Les accolades sont obligatoires.

`if` peut aussi choisir une valeur :

```gallop
let points = 1;
println("${points} point${if (points > 1) "s" else ""}");
```

```text
1 point
```

`for` répète en comptant, `while` tant qu'une condition est vraie :

```gallop
for (let i in 1..3) { println("Tour ${i}"); }
for (let i in 10..0 by -5) { println(i); }

var economies = 100;
var annees = 0;
while (economies < 150) {
    economies += economies / 10;
    annees++;
}
println("${economies} euros au bout de ${annees} ans");
```

```text
Tour 1
Tour 2
Tour 3
10
5
0
160 euros au bout de 5 ans
```

- `1..3` va de 1 à 3 compris. `0..<3` s'arrête juste avant 3 : 0, 1, 2.
- Une telle suite se garde aussi dans une variable : après `let notes = 0..20;`, `notes.contains(25)` vaut `false`. Son type s'écrit `int..`.
- `break` sort de la boucle, et `continue` passe au tour suivant.

Quand une valeur a plusieurs cas, `match` est plus clair qu'une suite de `if` :

```gallop
for (let jour in 5..8) {
    match (jour) {
        1..5 => println("au travail");
        6, 7 => println("week-end");
        else => println("ce jour n'existe pas");
    }
}
```

```text
au travail
week-end
week-end
ce jour n'existe pas
```

## 4. Écrire ses méthodes

Une méthode est un morceau de programme qui porte un nom. Ce qu'elle reçoit s'écrit entre parenthèses, avec son type ; ce qu'elle renvoie, juste après `method` :

```gallop
method(double) aire(largeur: double, hauteur: double) {
    return largeur * hauteur;
}

method annonce(piece: string, surface: double) {
    println("${piece} : ${surface} m²");
}

method main() {
    annonce("Cuisine", aire(3, 4.5));
    annonce("Salon", aire(6, 5));
}
```

```text
Cuisine : 13.5 m²
Salon : 30.0 m²
```

- `method(double)` renvoie un `double`, avec `return`. `method` tout court ne renvoie rien.
- L'ordre des méthodes dans le fichier ne compte pas.
- Une méthode ne peut pas modifier ce qu'elle reçoit : `largeur = 2;` serait refusé.
- Deux méthodes peuvent porter le même nom si elles ne reçoivent pas la même chose.

Oublier de renvoyer une valeur sur un des chemins est une erreur :

<!-- refusé -->
```gallop
method(string) avis(note: int) {
    if (note >= 10) { return "reçu"; }
}

method main() { println(avis(8)); }
```

```text
╭─ Erreur ── essai.gp:3:1
│
│  }
│  ^
│  « avis » peut se terminer sans renvoyer de « string ».
│
╰─ Solution : ajoute un « return » sur ce chemin.
```

## 5. Du texte

```gallop
let phrase = "  Le cheval galope  ".trim();
println(phrase.length);
println(phrase.toUpper());
println(phrase[3]);
println(phrase.substring(3, 9));
println(phrase.contains("galop"));
println(phrase.replace("cheval", "poney"));
println(phrase.split(' '));
```

```text
16
LE CHEVAL GALOPE
c
cheval
true
Le poney galope
["Le", "cheval", "galope"]
```

- La première lettre est à la position 0. `phrase[3]` est donc la quatrième.
- `substring(3, 9)` va de la position 3 à la position 9, sans la prendre.
- Un texte ne se modifie pas : ces méthodes en donnent un nouveau, à ranger quelque part.
- `"\n"` est un retour à la ligne, `"\""` un guillemet, et `"\${"` les caractères `${`.

On parcourt un texte caractère par caractère :

```gallop
var voyelles = 0;
for (let c in "cheval") {
    if ("aeiouy".contains(c)) { voyelles++; }
}
println(voyelles);
println("06 12-34".filter(c => c >= '0' && c <= '9'));      // ne garde que les chiffres
```

```text
2
061234
```

`c => c >= '0' && c <= '9'` est une petite fonction, qui répond oui ou non pour chaque caractère `c`. Le [chapitre 13](#13-donner-une-méthode-à-une-autre) y revient.

Un long texte s'écrit entre `"""`, et l'on aligne des colonnes avec `alignLeft` et `alignRight` :

```gallop
println("""
    MENU
      Le prix comprend le service.
    """);
println("${"Soupe".alignLeft(10, '.')}${4.alignRight(3)} €");
println("${"Tarte".alignLeft(10, '.')}${12.alignRight(3)} €");
```

```text
MENU
  Le prix comprend le service.
Soupe.....  4 €
Tarte..... 12 €
```

## 6. Des tableaux

Un tableau range plusieurs valeurs du même type, dans l'ordre :

```gallop
let notes = [12, 8, 15];        // un int[]
notes.push(17);
notes[1] = 9;
println(notes);
println("${notes.length} notes, la première est ${notes[0]}");

var total = 0;
for (let n in notes) { total += n; }
println("moyenne : ${total / double(notes.length)}");
```

```text
[12, 9, 15, 17]
4 notes, la première est 12
moyenne : 13.25
```

- `let` fixe le nom, pas le contenu : on peut encore ajouter et remplacer des notes.
- Un tableau vide doit dire ce qu'il contiendra : `let noms: string[] = [];`.
- `for (let i, n in notes)` donne aussi la position.

Beaucoup de boucles s'écrivent en un mot :

```gallop
let mots = ["cheval", "âne", "poney", "zèbre"];
println(mots.filter(m => m.length > 4));
println(mots.map(m => m.length));
println(mots.any(m => m.startsWith("z")));
mots.sortBy(m => m.length);
println(mots.join(", "));
let points = [3, 9, 4];
points.sortDown();                  // du plus grand au plus petit
println(points);
println(points.sum());
```

```text
["cheval", "poney", "zèbre"]
[6, 3, 5, 5]
true
âne, poney, zèbre, cheval
[9, 4, 3]
16
```

`mots.last()` donne le dernier, sans le retirer ; `mots.pop()` le retire.

Pour réunir deux tableaux, `pushAll` ajoute tout le second à la fin du premier, et `+` en fait un nouveau :

```gallop
let courses = ["pain", "lait"];
courses.pushAll(["sel", "riz"]);
println(courses);
println(["eau"] + courses);
println(courses.length);        // « + » n'y a pas touché
```

```text
["pain", "lait", "sel", "riz"]
["eau", "pain", "lait", "sel", "riz"]
4
```

Demander une position qui n'existe pas arrête le programme, en disant où :

<!-- fichier: trop_loin.gp -->
```gallop
method main() {
    let notes = [12, 8, 15];
    println(notes[3]);
}
```

```console
$ gallop run trop_loin.gp
╭─ Erreur ── trop_loin.gp:3:13
│
│  println(notes[3]);
│          ^^^^^^^^
│  La place 3 n'existe pas : le tableau a 3 éléments, de 0 à 2.
╰─
```

## 7. Quand il n'y a rien : null

Que renvoie `"douze".toInt()` ? Ce texte n'est pas un nombre : la réponse est `null`, « rien ». Un type qui accepte `null` se termine par `?` : `int?` est un
nombre, ou rien. Gallop oblige à prévoir les deux cas :

<!-- refusé -->
```gallop
let age = "12".toInt();
println(age + 1);
```

```text
╭─ Erreur ── essai.gp:2:9
│
│  println(age + 1);
│          ^^^
│  « + » ne marche pas avec null, et cette valeur de type « int? » peut l'être.
│
╰─ Solution : teste-la d'abord avec « != null », ou donne une autre valeur avec
   « ?? ».
```

Il y a trois façons de répondre :

```gallop
let texte = "12";

if (let age = texte.toInt()) {          // 1. si c'est un nombre, l'appeler « age »
    println("Dans un an : ${age + 1}");
} else {
    println("Ce n'est pas un nombre.");
}

println("douze".toInt() ?? 0);          // 2. une valeur de remplacement
println(texte.toInt()! + 1);            // 3. « je suis sûr » : arrête le programme si c'est faux
```

```text
Dans un an : 13
0
13
```

`readLine` lit ce que l'on tape. Elle renvoie un `string?`, car il n'y a parfois plus rien à lire :

<!-- saisie: Zoé|12 -->
```gallop
let nom = readLine("Ton nom : ") ?? "inconnu";
let age = readLine("Ton âge : ")?.toInt() ?? 0;     // ?. n'appelle toInt() que s'il y a une ligne
println("${nom} aura ${age + 1} ans");
```

```text
Ton nom : Zoé
Ton âge : 12
Zoé aura 13 ans
```

`?.` protège tout ce qui le suit : `readLine()?.trim().length` est `null` s'il n'y a plus de ligne, sans appeler `trim`. Et une valeur qui peut être `null` se compare
sans détour, puisque `null` n'est égal qu'à `null` :

<!-- saisie: oui -->
```gallop
if (readLine("On joue ? ") == "oui") { println("C'est parti !"); }
```

```text
On joue ? oui
C'est parti !
```

Dans une méthode, il n'y a souvent plus rien à faire sans cette valeur. `?? return` s'en va aussitôt, et la suite n'a plus à y penser :

```gallop
method(string) dansUnAn(texte: string) {
    let age = texte.toInt() ?? return "Ce n'est pas un nombre.";
    return "Dans un an : ${age + 1}";
}

method main() {
    println(dansUnAn("12"));
    println(dansUnAn("douze"));
}
```

```text
Dans un an : 13
Ce n'est pas un nombre.
```

Quand il y a quelque chose à dire avant de partir, un bloc prend la place de ce seul `return` :

<!-- saisie: douze|12 -->
```gallop
while (true) {
    let texte = readLine("Ton âge : ") ?? return;
    let age = texte.toInt() ?? { println("Écris-le en chiffres."); continue; };
    println("Dans un an : ${age + 1}");
    return;
}
```

```text
Ton âge : douze
Écris-le en chiffres.
Ton âge : 12
Dans un an : 13
```

Ce bloc doit s'en aller, ou donner une valeur avec `give` : `?? { println("Je dirai 18."); give 18; }`.

Dans une boucle, `?? continue` passe au suivant et `?? break` s'arrête là. `?? throw` lance une erreur, comme on le verra au [chapitre 14](#14-quand-quelque-chose-se-passe-mal).

Cela fait plusieurs écritures, et chacune a son usage. Un tableau dit [laquelle choisir](decisions.md#devant-une-valeur-qui-peut-être-null) ; au début, `if (let ...)` et `??` suffisent.

De quoi écrire un premier jeu :

<!-- à lire -->
```gallop
method main() {
    let secret = random(1..100);
    var essais = 0;
    println("J'ai choisi un nombre de 1 à 100.");
    while (let ligne = readLine("Ton idée : ")) {
        if (let idee = ligne.trim().toInt()) {
            essais++;
            if (idee == secret) {
                println("Trouvé ! Nombre d'essais : ${essais}");
                return;
            }
            println(if (idee < secret) "C'est plus." else "C'est moins.");
        } else {
            println("Tape un nombre.");
        }
    }
}
```

## 8. Des dictionnaires

Un dictionnaire range des valeurs sous des noms, ou d'autres clés. `int[string]` se lit « des `int`, rangés par `string` » :

```gallop
let ages = ["Zoé": 12, "Luc": 9];
ages["Max"] = 30;
println(ages["Zoé"] ?? 0);
println(ages["Léa"] ?? 0);          // absente : null, donc 0
println(ages.contains("Luc"));
for (let nom, age in ages) { println("${nom} : ${age}"); }
```

```text
12
0
true
Zoé : 12
Luc : 9
Max : 30
```

Comme la clé peut manquer, `ages["Zoé"]` est un `int?`. `ages.get("Zoé", 0)` donne la même chose que `ages["Zoé"] ?? 0`. Pour compter, `?? 0` donne une valeur de départ :

```gallop
let compte: int[string] = [];
for (let mot in "le chat voit le chien et le chat fuit".split(' ')) {
    (compte[mot] ?? 0) += 1;
}
println(compte);
```

```text
["le": 3, "chat": 2, "voit": 1, "chien": 1, "et": 1, "fuit": 1]
```

## 9. Regrouper des valeurs : struct

Une `struct` réunit des valeurs qui vont ensemble, et les méthodes qui s'en servent :

```gallop
struct Point {
    x: int;
    y: int = 0;         // 0 si l'on n'en dit rien

    method(int) somme() { return x + y; }
    method avance(dx: int) { x += dx; }
}

method main() {
    var a = Point { x: 3, y: 4 };
    let b = a;          // une copie
    a.avance(10);
    println("${a} et ${b}");
    println(a.somme());
    println(b == Point { x: 3, y: 4 });
    println(a with { y: 0 });       // une copie, dont un champ change
}
```

```text
Point { x: 13, y: 4 } et Point { x: 3, y: 4 }
17
true
Point { x: 13, y: 0 }
```

Une struct est **copiée** chaque fois qu'on la donne : changer `a` ne change pas `b`. Elle convient à ce qui est une simple valeur, comme un point, une date
ou un montant.

Dans `for (let p in points)`, `p` est donc une copie lui aussi. Pour modifier les struct d'un tableau, écrivez `for (let i, p in points) { points[i].avance(1); }`.

## 10. Des objets : class

Un joueur ou un compte n'est pas une simple valeur : c'est *quelqu'un*, que plusieurs parties du programme connaissent. C'est le rôle d'une `class` :

```gallop
class Compte {
    let nom: string;
    private var solde: int = 0;

    method depose(somme: int) {
        if (somme > 0) { solde += somme; }
    }
    method(string) toString() { return "${nom} : ${solde} €"; }
}

method cadeau(compte: Compte) { compte.depose(50); }

method main() {
    let compte = Compte { nom: "Zoé" };
    let meme = compte;      // le même objet, pas une copie
    meme.depose(100);
    cadeau(compte);
    println(compte);
}
```

```text
Zoé : 150 €
```

- Un champ `let` ne change plus une fois l'objet créé ; un champ `var` peut changer.
- `private` cache un membre : seules les méthodes de `Compte` touchent à `solde`. Il ne peut donc pas devenir négatif par erreur ailleurs. Sans ce mot, un
  membre est visible partout ; on peut l'écrire, avec `public`, mais cela ne change rien.
- `toString` dit comment l'objet s'affiche.
- Un objet disparaît tout seul quand plus rien ne le désigne. Il n'y a pas de mémoire à rendre.

| | `struct` | `class` |
|---|---|---|
| la donner, la ranger | en fait une copie | désigne le même objet |
| `==` | a-t-elle le même contenu ? | est-ce le même objet ? |
| convient à | un point, une date, une couleur | un joueur, un compte, une fenêtre |

Un objet peut aussi servir de clé dans un dictionnaire. Là encore, c'est l'objet qui compte, et non son nom :

```gallop
class Joueur { let nom: string; }

method main() {
    let zoe = Joueur { nom: "Zoé" };
    let autre = Joueur { nom: "Zoé" };
    let points: int[Joueur] = [];
    points[zoe] = 3;
    points[autre] = 8;
    for (let joueur, total in points) { println("${joueur.nom} : ${total}"); }
}
```

```text
Zoé : 3
Zoé : 8
```

Quand créer l'objet demande du travail, on écrit un constructeur. L'objet se crée alors par un appel :

```gallop
class De {
    let faces: int;
    static var fabriques: int = 0;      // partagé par tous les dés

    constructor(faces: int) {
        this.faces = max(faces, 2);
        fabriques++;
    }
}

method main() {
    let de = De(6);
    let piece = De(0);
    println("${de.faces} et ${piece.faces} faces, ${De.fabriques} dés fabriqués");
}
```

```text
6 et 2 faces, 2 dés fabriqués
```

Deux objets qui se désignent l'un l'autre ne disparaîtraient jamais. Dans ce cas, l'un des deux champs s'écrit `weak var` : il désigne l'autre sans le retenir.
`gallop run --leak-check jeu.gp` montre ces oublis, champ par champ : [Trouver une fuite](decisions.md#trouver-une-fuite). Le détail est dans
[Mémoire](decisions.md#mémoire), et l'essentiel dans [Forces et faiblesses](strengths.md#la-mémoire).

## 11. Une valeur parmi quelques-unes : enum

```gallop
enum Meteo {
    Soleil,
    Pluie(millimetres: int),
    Neige(centimetres: int)
}

method(string) conseil(meteo: Meteo) {
    return match (meteo) {
        Soleil => "Mets un chapeau.";
        Pluie(mm) => if (mm > 10) "Reste ici." else "Prends un parapluie.";
        Neige(_) => "Sors la luge !";
    };
}

method main() {
    for (let m in [Meteo.Soleil, Meteo.Pluie(3), Meteo.Neige(20)]) {
        println("${m} : ${conseil(m)}");
    }
}
```

```text
Soleil : Mets un chapeau.
Pluie(3) : Prends un parapluie.
Neige(20) : Sors la luge !
```

- Une valeur `Meteo` est toujours l'un de ces trois cas. Chaque cas peut porter ses propres données.
- `match` doit les traiter tous. Ajoutez un cas `Vent`, et Gallop vous montrera chaque endroit à compléter :

<!-- refusé -->
```gallop
enum Feu { Rouge, Orange, Vert }

method(bool) peutPasser(feu: Feu) {
    return match (feu) { Vert => true; Rouge => false; };
}

method main() { println(peutPasser(Feu.Vert)); }
```

```text
╭─ Erreur ── essai.gp:4:12
│
│  return match (feu) { Vert => true; Rouge => false; };
│         ^^^^^
│  Ce « match » oublie : Orange.
│
╰─ Solution : ajoute ces cas, ou « else ».
```

Un cas a parfois besoin de plusieurs lignes. Ouvrez alors des accolades, et donnez sa valeur avec `give` :

```gallop
enum Commande { Vide, Articles(prix: double[]) }

method(string) facture(c: Commande) {
    return match (c) {
        Vide => "Rien à payer.";
        Articles(prix) => {
            var total = 0.0;
            for (let p in prix) { total += p; }
            if (total > 50) { give "${total} €, livraison offerte"; }
            give "${total + 5} €, livraison comprise";
        }
    };
}

method main() {
    println(facture(Commande.Vide));
    println(facture(Commande.Articles([12.5, 20.0])));
    println(facture(Commande.Articles([40.0, 15.5])));
}
```

```text
Rien à payer.
37.5 €, livraison comprise
55.5 €, livraison offerte
```

`give` termine le cas ; `return`, lui, quitterait la méthode entière.

Quand un seul cas vous intéresse, `is` suffit. Il répond par vrai ou faux, et peut nommer ce que le cas transporte :

```gallop
enum Meteo { Soleil, Pluie(millimetres: int), Neige(centimetres: int) }

method main() {
    let semaine = [Meteo.Pluie(3), Meteo.Soleil, Meteo.Pluie(25)];
    println(semaine[1] is Soleil);
    for (let m in semaine) {
        if (m is Pluie(mm) && mm > 10) { println("Grosse pluie : ${mm} mm"); }
    }
    println(semaine.filter(m => m is Pluie or Neige).length);       // l'un ou l'autre
}
```

```text
true
Grosse pluie : 25 mm
2
```

## 12. Des objets qui se ressemblent

Une classe peut en prolonger une autre avec `extends`. Elle reçoit ses champs et ses méthodes, et peut en remplacer avec `override` :

```gallop
abstract class Animal {
    let nom: string;
    abstract method(string) cri();          // chaque animal a le sien
    method presente() { println("${nom} fait ${cri()}"); }
}

class Chat extends Animal { override method(string) cri() { return "miaou"; } }
class Chien extends Animal {
    var puces: int = 0;
    override method(string) cri() { return "ouaf"; }
}

method main() {
    let animaux: Animal[] = [Chat { nom: "Minou" }, Chien { nom: "Rex", puces: 3 }];
    for (let a in animaux) { a.presente(); }
}
```

```text
Minou fait miaou
Rex fait ouaf
```

`abstract` annonce ce que chaque animal doit savoir faire, sans dire comment. On ne crée donc jamais un `Animal` tout court, mais un `Chat` ou un `Chien`.

Pour retrouver le `Chien` qui se cache dans un `Animal`, `is` sert encore : `if (a is Chien(c)) { println(c.puces); }`.

Une `interface` dit seulement ce qu'un objet sait faire. Des classes sans aucun autre lien peuvent la remplir :

```gallop
interface Payant { method(int) prix(); }

class Livre implements Payant {
    let pages: int;
    method(int) prix() { return 5 + pages / 50; }
}
class Repas implements Payant {
    method(int) prix() { return 12; }
}

method(int) total(achats: Payant[]) { return achats.map(a => a.prix()).sum(); }

method main() { println(total([Livre { pages: 200 }, Repas { }])); }
```

```text
21
```

## 13. Donner une méthode à une autre

Une fonction est une valeur comme une autre : elle se range dans une variable, et se donne à une méthode. `x => x * 2` se lit « reçoit `x`, renvoie `x * 2` ».

```gallop
method repete(fois: int, action: (int) => void) {
    for (let i in 1..fois) { action(i); }
}

method(bool) estPair(n: int) { return n % 2 == 0; }

method main() {
    repete(2, i => println("tour ${i}"));

    var total = 0;
    repete(4, i => { total += i; });        // plusieurs instructions, ou un changement : des accolades
    println(total);

    println([1, 2, 3, 4].filter(estPair));  // une méthode, par son nom
}
```

```text
tour 1
tour 2
10
[2, 4]
```

Le type `(int) => void` est celui d'une fonction qui reçoit un `int` et ne renvoie rien.

## 14. Quand quelque chose se passe mal

Pour une réponse qui peut manquer, `null` suffit. Pour un échec qu'il faut expliquer, on lance une **exception**, et celui qui sait quoi en faire l'attrape :

```gallop
exception SoldeInsuffisant { manque: int; }

method(int) retire(solde: int, somme: int) {
    if (somme > solde) { throw SoldeInsuffisant { manque: somme - solde }; }
    return solde - somme;
}

method main() {
    try {
        println(retire(100, 30));
        println(retire(70, 90));
        println("jamais affiché");
    } catch (e: SoldeInsuffisant) {
        println("Il manque ${e.manque} €.");
    }
}
```

```text
70
Il manque 20 €.
```

Une exception que personne n'attrape arrête le programme et dit d'où elle vient. Les fautes de programmation, comme un indice trop grand, une division par
zéro, un nombre qui ne tient plus dans un `int` ou un `!` sur `null`, ne s'attrapent pas : elles se corrigent.

## 15. Garder des données dans un fichier

```gallop
writeFile("courses.txt", "pain\nlait\n");
appendFile("courses.txt", "pommes\n");
for (let i, ligne in readLines("courses.txt") ?? []) { println("${i + 1}. ${ligne}"); }
println(readFile("absent.txt") ?? "ce fichier n'existe pas");
```

```text
1. pain
2. lait
3. pommes
ce fichier n'existe pas
```

Un gros fichier ne remplit pas la mémoire : cette boucle le lit au fur et à mesure.

Pour des données plus riches, `toJson` et `fromJson` font passer une struct, une classe ou un tableau d'un programme à un fichier, sans rien d'autre à écrire :

```gallop
struct Livre { titre: string; pages: int; lu: bool = false; }

method main() {
    let livres = [Livre { titre: "Germinal", pages: 591, lu: true }, Livre { titre: "Candide", pages: 176 }];
    writeFile("livres.json", toJson(livres));

    try {
        for (let l in fromJson<Livre[]>(readFile("livres.json") ?? "[]")) {
            if (!l.lu) { println("À lire : ${l.titre}, ${l.pages} pages"); }
        }
    } catch (e: JsonError) {
        println("Fichier abîmé : ${e.message}");
    }
}
```

```text
À lire : Candide, 176 pages
```

Un dossier entier se copie, se parcourt et s'efface aussi simplement qu'un fichier :

```gallop
createFolder("photos/été");
writeFile("photos/moi.txt", "un portrait");
writeFile("photos/été/plage.txt", "du soleil");

copyFolder("photos", "sauvegarde");
for (let chemin in listAllFiles("sauvegarde") ?? []) { println(chemin); }

deleteWholeFolder("sauvegarde");        // le dossier et tout ce qu'il contient, pour toujours
println(folderExists("sauvegarde"));
```

```text
sauvegarde/moi.txt
sauvegarde/été/plage.txt
false
```

`moveToTrash("photos")` est plus prudent : on peut encore reprendre le dossier dans la corbeille. Et pour un brouillon, `createTempFolder()` crée un dossier
qui s'efface tout seul à la fin du programme.

Une image ou un son ne sont pas du texte. `readBytes` en donne les **octets**, des nombres de 0 à 255 dans un tableau, et `writeBytes` les écrit :

```gallop
writeBytes("essai.bin", [71, 80, 1, 2, 128]);
let octets = readBytes("essai.bin") ?? [];
println("${octets.length} octets, dont ${octets[0].toHex()} au début");
println(octets.slice(0, 2).toText() ?? "ce n'est pas du texte");
println(octets.intAt(3, 2));            // un nombre rangé sur 2 octets : 2 * 256 + 128
```

```text
5 octets, dont 47 au début
GP
640
```

## 16. Vérifier son programme

Un test s'écrit à côté des méthodes, en dehors d'elles. `check` attend quelque chose de vrai :

<!-- fichier: notes.gp -->
```gallop
method(double) moyenne(notes: int[]) { return notes.sum() / double(notes.length); }

test "fait une moyenne" {
    check(moyenne([10, 14]) == 12);
}

test "accepte de n'avoir aucune note" {
    check(moyenne([]) == 0);
}
```

```console
$ gallop test notes.gp
✓ fait une moyenne
✗ accepte de n'avoir aucune note
  ╭─ Erreur ── notes.gp:8:5
  │
  │  check(moyenne([]) == 0);
  │  ^^^^^^^^^^^^^^^^^^^^^^^
  │  Cette condition est fausse.
  │  À gauche : nan
  │  À droite : 0.0
  ╰─
1 test réussi, 1 échec
```

`nan`, « pas un nombre », est le résultat de zéro divisé par zéro : le second test a trouvé un vrai défaut. Corrigeons :

<!-- fichier: notes.gp -->
```gallop
method(double) moyenne(notes: int[]) {
    return if (notes.length == 0) 0 else notes.sum() / double(notes.length);
}

test "fait une moyenne" {
    check(moyenne([10, 14]) == 12);
}

test "accepte de n'avoir aucune note" {
    check(moyenne([]) == 0);
}
```

```console
$ gallop test notes.gp
✓ fait une moyenne
✓ accepte de n'avoir aucune note
2 tests réussis
```

Les tests ne vont pas dans le programme fini : on peut en écrire autant que l'on veut.

### Le regarder travailler

Quand un résultat est faux, le mieux est de voir où il le devient. Dans VS Code :

1. cliquez dans la marge, à gauche d'un numéro de ligne : un point rouge apparaît ;
2. cliquez sur « Déboguer », au-dessus de `main` : le programme démarre, et s'arrête juste avant cette ligne ;
3. le panneau de gauche montre chaque variable et sa valeur, écrite comme dans le code ;
4. F10 passe à la ligne suivante, F11 entre dans la méthode appelée, et F5 continue jusqu'au prochain point.

Sans aucun point, « Déboguer » sert aussi : si le programme s'arrête sur une erreur, l'éditeur montre la ligne, et ce que valaient les variables à ce moment-là.

## 17. Plusieurs fichiers et paquets

`import` donne accès à ce que contient un autre fichier `.gp` :

<!-- fichier: geometrie.gp -->
```gallop
method(double) aireDuDisque(rayon: double) { return PI * carre(rayon); }

private method(double) carre(x: double) { return x * x; }      // seulement pour ce fichier
```

<!-- fichier: main.gp -->
```gallop
import geometrie;

method main() { println(round(aireDuDisque(10))); }
```

```console
$ gallop run main.gp
314
```

Dès qu'un programme grandit, faites-en un **projet**. `gallop new` crée le dossier, et les commandes n'ont alors plus besoin d'un nom de fichier :

```bash
gallop new mon-jeu
cd mon-jeu
gallop run
gallop test
```

Un projet peut se servir du code de quelqu'un d'autre, un **paquet**. `gallop search` montre ceux que l'on connaît, `gallop add french` télécharge celui-là et le note dans
`gallop.toml`, et `import french;` l'utilise : `println(euros(123450));` affiche alors « 1 234,50 € ». Leur présentation est sur [gallop-packages.darklash.fr](https://gallop-packages.darklash.fr).
Un paquet qui n'y est pas s'ajoute par son adresse,
`gallop add https://github.com/zoe/couleurs` ; gallop prévient alors que ce n'est pas sécurisé. Et `gallop add french 1.0.0` prend cette version-là, plutôt que la plus récente. Tout est expliqué dans [Projets et paquets](decisions.md#projets-et-paquets).

## 18. Un programme complet

Une liste de choses à faire, gardée dans un fichier. `main` reçoit ici ce que l'on tape après le nom du programme :

<!-- fichier: afaire.gp -->
```gallop
// gallop run afaire.gp                     montre la liste
// gallop run afaire.gp ajoute "du pain"    ajoute une tâche
// gallop run afaire.gp fini 1              coche la première

struct Tache {
    texte: string;
    estFaite: bool = false;

    method(string) toString() { return "[${if (estFaite) "x" else " "}] ${texte}"; }
}

let FICHIER = "afaire.json";

method(int) main(args: string[]) {
    let taches = fromJson<Tache[]>(readFile(FICHIER) ?? "[]");
    if (args.length == 2 && args[0] == "ajoute") {
        taches.push(Tache { texte: args[1] });
    } else if (args.length == 2 && args[0] == "fini") {
        if (let i = position(args[1], taches.length)) {
            taches[i].estFaite = true;
        } else {
            eprintln("Il n'y a pas de tâche ${args[1]}.");
            return 1;
        }
    } else if (args.length > 0) {
        eprintln("Je ne connais que « ajoute » et « fini ».");
        return 1;
    }
    writeFile(FICHIER, toJson(taches, 4));
    for (let i, t in taches) { println("${i + 1}. ${t}"); }
    return 0;
}

// « 1 » désigne la première tâche, à la position 0 ; null si ce numéro n'existe pas.
method(int?) position(numero: string, nombre: int) {
    let n = numero.toInt() ?? 0;
    return if (n >= 1 && n <= nombre) n - 1 else null;
}

test "comprend un numéro de tâche" {
    check(position("1", 3)! == 0);
    check(position("4", 3) == null);
    check(position("pain", 3) == null);
}
```

```console
$ gallop run afaire.gp ajoute "Acheter du pain"
1. [ ] Acheter du pain
$ gallop run afaire.gp ajoute "Appeler Zoé"
1. [ ] Acheter du pain
2. [ ] Appeler Zoé
$ gallop run afaire.gp fini 1
1. [x] Acheter du pain
2. [ ] Appeler Zoé
$ gallop run afaire.gp fini 7
Il n'y a pas de tâche 7.
$ gallop test afaire.gp
✓ comprend un numéro de tâche
1 test réussi
```

Pour vous exercer : ajoutez `retire 2`, puis une date limite avec `date(2026, 12, 31)`, et triez la liste.

## 19. Une fenêtre

Une fenêtre fait partie du langage : il n'y a rien à importer. Il faut seulement SDL3 sur l'ordinateur ; si elle manque, le programme donne la commande qui
l'installe. Sous Windows, il ne faut rien. La fenêtre se redessine 60 fois par seconde, dans une boucle que vous écrivez :

<!-- à lire -->
```gallop
class Pomme {
    var x: double = random(20..620);
    var y: double = 0;
}

method main() {
    let w = Window("Attrape les pommes", 640, 480);
    var panier = 280.0;
    var score = 0;
    var pomme = Pomme { };

    while (w.isOpen()) {
        if (w.isDown(Key.Left)) { panier -= 400 * w.elapsed; }      // 400 pixels par seconde
        if (w.isDown(Key.Right)) { panier += 400 * w.elapsed; }
        pomme.y += 200 * w.elapsed;

        if (pomme.y > 440) {
            if (pomme.x > panier && pomme.x < panier + 80) { score++; }
            pomme = Pomme { };
        }

        w.clear(Color.LightBlue);
        w.circle(pomme.x, pomme.y, 12, Color.Red);
        w.rect(panier, 440, 80, 30, Color.Brown);
        w.text(10, 10, "Score : ${score}", 24, Color.Black);
        w.show();
    }
}
```

![Le panier, une pomme qui tombe et le score](guide-fenetre.png)

[Fenêtres et dessin](decisions.md#fenêtres-et-dessin) décrit la suite : images, sons, souris, boutons et champs de texte.

### Le donner à quelqu'un

```bash
gallop build pommes.gp
gallop build --windows pommes.gp
```

La première commande fait `pommes`, pour un ordinateur sous Linux ; la seconde `pommes.exe`, pour Windows 10 ou 11. Chacun est un seul fichier, qui se lance sans Gallop. Pour un Raspberry Pi, c'est [`--arm64`](decisions.md#pour-un-processeur-arm64).

Si le jeu se sert d'images ou de sons, `inside` les range dans ce même fichier. Le chemin part du dossier du programme `.gp`, et une image qui manque est signalée avant même de le
construire :

<!-- extrait -->
```gallop
let panier = loadImage(inside("images/panier.png"));
let regles = readFile(inside("regles.txt"))!;
```

La première fois, Windows affiche souvent « Windows a protégé votre ordinateur », car il ne connaît pas l'auteur du fichier : il faut cliquer sur « Informations
complémentaires », puis sur « Exécuter quand même ». [Pour Windows](decisions.md#pour-windows) dit le reste, et ce qui ne marche pas encore.

## 20. Et ensuite

| Pour | À lire | Un exemple |
|---|---|---|
| savoir ce que vaut Gallop, et pour quoi le choisir | [Forces et faiblesses](strengths.md) | |
| écrire un programme rapide | [Écrire un programme rapide](strengths.md#écrire-un-programme-rapide) | |
| choisir entre deux écritures qui se ressemblent | [Quand deux écritures conviennent](decisions.md#quand-deux-écritures-conviennent) | |
| un type qui convient à plusieurs autres, comme `Pile<int>` | [Types génériques](decisions.md#types-génériques) | [historique.gp](../examples/historique.gp) |
| ajouter une méthode à un type qui existe déjà | [Méthodes ajoutées](decisions.md#méthodes-ajoutées-à-un-type) | [agenda.gp](../examples/agenda.gp) |
| les dates, l'heure et les pauses | [Temps](decisions.md#temps) | [calendrier.gp](../examples/calendrier.gp) |
| lire une page web, ou en servir une | [Réseau](decisions.md#réseau) | [livre.gp](../examples/livre.gp) |
| faire plusieurs choses à la fois | [Tâches](decisions.md#tâches) | [cherche.gp](../examples/cherche.gp) |
| lire une image ou un son, écrire un fichier d'un autre logiciel | [Lire et écrire des octets](decisions.md#lire-et-écrire-des-octets) | [nature.gp](../examples/nature.gp) |
| calculer sur les bits d'un nombre | [Calcul sur les bits](decisions.md#calcul-sur-les-bits) | [pixels.gp](../examples/pixels.gp) |
| ranger des images ou des textes dans l'exécutable | [Emporter des fichiers](decisions.md#emporter-des-fichiers) | [navires.gp](../examples/navires.gp) |
| donner son programme à quelqu'un qui a Windows | [Pour Windows](decisions.md#pour-windows) | [briques.gp](../examples/briques.gp) |
| se servir d'une bibliothèque écrite en C | [Appeler du C](decisions.md#appeler-du-c) | [compresse.gp](../examples/compresse.gp) |
| faire un jeu | [Fenêtres et dessin](decisions.md#fenêtres-et-dessin) | [briques.gp](../examples/briques.gp) |
| une application entière | [De vrais programmes](decisions.md#de-vrais-programmes) | [Mon budget](../applications/budget), [Mes photos](../applications/photos), [Ma maison](../applications/maison), [Mes échecs](../applications/echecs), [Mon site](../applications/site), [le registre](https://github.com/D4EMONDEV/Gallop-Language/tree/main/applications/registre) |

Pour retrouver une méthode, ou voir tout ce qui existe : [la bibliothèque standard](library.md). Le dossier [examples](../examples) contient une cinquantaine de petits programmes, faits pour être lus et modifiés. [La référence](decisions.md) décrit chaque
partie du langage dans le détail.

## Si vous connaissez un autre langage

Quand une habitude d'ailleurs ne marche pas ici, [le message](decisions.md#les-habitudes-dun-autre-langage) donne ce qu'il faut écrire à la place. L'essentiel :

- Une fonction s'appelle une **méthode**, même en dehors d'une classe, et son type de retour suit le mot : `method(int) f(x: int)`.
- `let` et `var` valent partout : variables, champs, boucles. Les paramètres ne se modifient pas.
- `null` n'est possible qu'avec `T?`. On le traite avec `if (let x = ...)`, `??`, `?.` et `!`. Comme en C# et en JavaScript, `?.` saute toute la suite : `a?.b.c`.
- Une `struct` est copiée, une `class` est partagée. Les tableaux et les dictionnaires sont partagés aussi ; `t.copy()` en fait une copie.
- `==` compare le contenu des textes, des struct, des tableaux et des dictionnaires, mais l'identité des objets.
- `7 / 2` vaut `3`. Un `int` devient un `double` tout seul, jamais l'inverse. `+` n'assemble pas un texte et un nombre : écrivez `"${n} €"`.
- `n & 1 == 0` se lit `(n & 1) == 0`, contrairement au C et à Java. `>>` garde le signe, `>>>` met des 0.
- La mémoire est gérée par comptage de références : un objet disparaît aussitôt, à un moment prévisible, avec son `destructor`. Un cycle demande un `weak`.
- Les exceptions ne s'annoncent pas dans l'en-tête d'une méthode. Les fautes d'exécution ne s'attrapent pas.
- Le programme est compilé : `gallop build x.gp` en fait un exécutable qui se lance seul, sans rien installer d'autre. Avec `--windows`, il se lance sous Windows, où la commande `gallop` [marche aussi](decisions.md#la-commande-gallop-sous-windows).

## Aide-mémoire

L'essentiel de l'écriture. Toutes les méthodes sont dans [la bibliothèque standard](library.md).

| Pour | On écrit |
|---|---|
| une valeur fixe, une variable | `let x = 1;`, `var y: double = 2;` |
| une constante, en dehors des méthodes | `let TAILLE = 16;`, `let JOURS = ["lundi", "mardi"];`, `let NIVEAUX = [[1], [2, 3]];` |
| afficher | `println("${x} et ${y}");`, `printf(x);` sans aller à la ligne |
| lire une ligne | `readLine("Ton nom : ")`, un `string?` |
| choisir | `if (a) { } else if (b) { } else { }`, `if (a) x else y` comme valeur |
| choisir parmi des cas | `match (x) { 1 => ...; 2..5 => ...; else => ...; }` |
| la valeur d'un cas, en plusieurs lignes | `Liste(t) => { ...; give x; }` |
| reconnaître un seul cas | `if (f is Rond(r) && r > 3) { }`, `a is Chien`, `n is 1..9`, `!(f is Vide)` |
| ou l'un de plusieurs cas | `if (c is ' ' or '\t') { }`, `f is Rond or Carre` |
| compter | `for (let i in 1..10) { }`, `0..<n`, `10..0 by -2` |
| garder une suite | `let r = 0..9;`, de type `int..` ; `r.contains(n)`, `r.length`, `r.map(i => i * 2)`, `random(r)` |
| parcourir | `for (let x in t) { }`, `for (let i, x in t) { }`, `for (let cle, valeur in d) { }` |
| répéter | `while (a) { }`, `break;`, `continue;` |
| une méthode | `method(int) f(x: int, nom: string) { return x; }` |
| une fonction | `x => x * 2`, `(a: int, b: int) => a + b`, de type `(int, int) => int` |
| un tableau | `[1, 2, 3]`, `let t: int[] = [];`, `t.push(4)`, `t.pushAll(u)`, `t + u`, `t.pop()`, `t.last()`, `t.length`, `[0; 100]` |
| un dictionnaire | `["Zoé": 12]`, `let d: int[string] = [];`, `d["Zoé"] ?? 0`, `(d[mot] ?? 0) += 1`, `d.remove("Zoé")`, `d.setAll(autre)` |
| peut-être rien | `int?`, `if (let x = y) { }`, `y ?? 0`, `y ?? return`, `y ?? { ...; continue; }`, `y == 3`, `y?.nom.length`, `y?.nom = "a";`, `y!` |
| un type | `struct P { x: int; }`, `class C { let nom: string; var n: int = 0; }` |
| en créer un | `P { x: 1 }`, `C { nom: "Zoé" }`, ou `C("Zoé")` s'il a un `constructor` |
| une copie changée | `p with { x: 5 }` |
| convertir | `int(2.7)`, `double(3)`, `string(x)`, `"12".toInt()`, `"ff".toInt(16)` |
| calculer | `abs`, `min`, `max`, `round`, `floor`, `ceil`, `sqrt`, `pow`, `PI` |
| ranger des dossiers | `listFolder("d")`, `listAllFiles("d")`, `createFolder("d")`, `copyFolder("d", "e")`, `moveFolder("d", "e")`, `deleteWholeFolder("d")`, `moveToTrash("d")` |
| emporter un fichier, ouvrir une page | `inside("logo.png")`, `open("https://example.com")` |
| lire et écrire des octets | `readBytes("a.png")`, `writeBytes("a.bin", t)`, `t.intAt(0, 4)`, `t.pushInt(n, 4)`, `"é".toBytes()`, `t.toText()` |
| calculer sur les bits | `a & b`, `a \| b`, `a ^ b`, `~a`, `a << 2`, `a >> 2`, `n.toHex()`, `n.toBinary(8)` |
| au hasard | `random(1..6)`, `random()`, `t.pick()`, `t.shuffle()` |
| signaler un échec | `throw Rate { n: 1 };`, `try { } catch (e: Rate) { } finally { }` |
| un test | `test "ce qu'il vérifie" { check(f(2) == 4); }` |
