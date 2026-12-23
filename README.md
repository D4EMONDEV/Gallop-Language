# Gallop

Langage compilé, typé statiquement, avec gestion automatique de la mémoire.
Le compilateur est écrit en Gallop et produit des exécutables natifs.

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

## Démarrer

Il faut Linux, `make` et GCC ou Clang (Python 3 pour les tests).

```bash
make
./gallop run examples/tour.gp
./gallop run examples/tableaux.gp
./gallop run examples/calculatrice.gp
./gallop run examples/aventure.gp
./gallop run examples/mots.gp
./gallop run examples/fonctions.gp
./gallop run examples/fichiers.gp README.md
./gallop run examples/boutique.gp
./gallop run examples/verifie.gp commandes.txt
```

| Commande | Effet |
|---|---|
| `gallop run x.gp [arguments]` | compile et exécute |
| `gallop build x.gp -o nom` | produit un exécutable |
| `gallop check x.gp` | vérifie sans compiler |
| `gallop tokens x.gp` | affiche le découpage en mots et symboles |
| `gallop tree x.gp` | affiche l'arbre syntaxique du fichier |
| `gallop types x.gp` | affiche le programme avec le type de chaque expression |
| `gallop emit-c x.gp` | affiche le C généré |

Avec `run`, les options se placent avant le fichier. `--debug` permet de déboguer le source `.gp`
dans gdb. `--leak-check` signale les objets jamais libérés. `make install` copie `gallop` dans
`~/.local/bin`.

## Organisation

| Dossier | Rôle |
|---|---|
| `compiler/` | le compilateur, écrit en Gallop : [ses étapes](docs/decisions.md#un-compilateur-écrit-en-gallop) |
| `runtime/gallop_rt.h` | mémoire, chaînes, affichage, fichiers, lancement de programmes ; intégré à chaque programme |
| `bootstrap/gallop.c` | le compilateur déjà traduit en C, pour construire le premier `gallop` |
| `examples/`, `tests/` | exemples et tests |
| `tools/` | outils de construction |
| `archive/compilateur-c/` | le premier compilateur, écrit en C, qui n'évolue plus |

## Tests

```bash
make test
make sanitize
```

`make test` vérifie que le compilateur se reconstruit à l'identique, lance les programmes de `tests/`, puis met
le compilateur à l'épreuve avec des programmes tirés au hasard. `make sanitize` relance les mêmes tests avec
AddressSanitizer et UBSan, sur le compilateur et sur les programmes générés. Le détail est en tête de
[tests/run.py](tests/run.py) et de [tests/compiler.py](tests/compiler.py).

Après un changement du langage, `make bootstrap` adopte la nouvelle version pour les prochaines constructions.

## Documentation

- [Spécification 0.1](docs/specification-0.1.md)
- [Décisions d'implémentation](docs/decisions.md) : ce que la spécification laissait ouvert
