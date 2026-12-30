# Mesures de vitesse

Dix petits programmes, écrits dans huit langages, et le programme Gallop qui les chronomètre. Les chiffres de la
[référence](../docs/decisions.md#vitesse) viennent d'ici : chacun peut les refaire, lire ce qui est comparé, et dire ce qui ne va pas.

```bash
make benchmarks
```

Il faut cinq minutes environ, sur un ordinateur où rien d'autre ne tourne. Un langage qui n'est pas installé est laissé de côté. Pour aller
plus vite, ou pour mesurer un autre `gallop` :

```bash
gallop run benchmarks/run.gp tri texte
gallop run benchmarks/run.gp gp,c,rs matrices
GALLOP=./gallop gallop run benchmarks/run.gp gp
```

## Les programmes

| Programme | Ce qu'il fait | Ce qu'il éprouve |
|---|---|---|
| [appels](appels) | `fib(40)`, sans rien retenir | 331 millions d'appels de méthodes |
| [arbres](arbres) | crée, parcourt et oublie quarante arbres de 262 143 objets | la mémoire : créer et rendre de petits objets |
| [dictionnaire](dictionnaire) | compte cinq millions de nombres tirés au hasard | un dictionnaire de près d'un million de clés |
| [fichier](fichier) | lit un million et demi de lignes et en découpe chacune | la lecture et les petits textes |
| [fonctions](fonctions) | `map`, `filter` et `sum` sur un million de nombres, vingt fois | les petites fonctions données à d'autres |
| [matrices](matrices) | multiplie deux tableaux de 500 sur 500 nombres à virgule | les tableaux de tableaux, et la vérification des indices |
| [planetes](planetes) | deux millions de pas du Soleil et de quatre planètes | le calcul à virgule et les champs d'un objet |
| [premiers](premiers) | cherche les nombres premiers jusqu'à vingt millions | un grand tableau et des boucles simples |
| [texte](texte) | compose un texte de deux millions de mots, le découpe et le transforme | les textes |
| [tri](tri) | trie trois millions d'entiers, puis cinq cent mille objets | le tri du langage |

Chacun affiche son résultat : si deux langages ne répondent pas la même chose, la mesure le dit et échoue.

## Les règles

- **La façon habituelle de chaque langage**, avec ce qu'il fournit : aucune bibliothèque de plus, aucune astuce. Un programme C ou Rust écrit pour
  aller vite ferait mieux que ceux-ci.
- **Un programme manque** quand le langage n'a pas de quoi l'écrire de cette façon : le C n'a ni `map` ni majuscules accentuées. `texte` demande à PHP
  son extension `mbstring`, qui n'est pas toujours installée.
- **Le meilleur de cinq essais**, démarrage compris. Un programme lent s'arrête avant, dès que ses essais prendraient plus de vingt secondes.
- **Un seul programme à la fois**, et les langages se relaient : si l'ordinateur ralentit, c'est pour tous.
- **La mémoire** est le plus que le programme ait eue, au pire de ses essais.
- **La moyenne** ne porte que sur les programmes écrits dans tous les langages mesurés. C'est la moyenne géométrique des rapports à Gallop : 2 veut dire
  « deux fois plus de temps que Gallop ».

| Langage | Fabriqué avec | Lancé avec |
|---|---|---|
| Gallop | `gallop build` | l'exécutable |
| C | `gcc -O2` | l'exécutable |
| Rust | `rustc -O` | l'exécutable |
| Java | `javac` | `java` |
| C# | `dotnet build -c Release` | l'exécutable, qui lance .NET |
| JavaScript | – | `node` |
| PHP | – | `php -d memory_limit=-1` |
| Python | – | `python3` |

## Ce que ces chiffres ne disent pas

Dix programmes courts ne disent pas lequel ira le plus vite pour le vôtre. Java, C# et JavaScript se compilent pendant qu'ils tournent : ils sont
désavantagés par un programme d'un dixième de seconde, et le seraient moins par un serveur qui tourne des jours. Et un ordinateur portable va
moins vite sur batterie ou quand il chauffe : comparez les colonnes entre elles, pas des secondes prises à deux moments. C'est pourquoi GitHub,
qui lance les tests à chaque envoi, ne mesure rien : ses machines sont partagées, et leurs temps changent d'une minute à l'autre.

Ce que Gallop fait bien et moins bien, et pourquoi, est dans [Forces et faiblesses](../docs/strengths.md).

Pour ajouter un langage ou un programme : un dossier par programme, un fichier du même nom par langage, et une ligne dans `allLanguages`, dans
[run.gp](run.gp).
