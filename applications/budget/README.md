# Mon budget

Ce que l'on gagne, ce que l'on dépense, et où part l'argent. Écrit en [Gallop](../../README.md).

```bash
gallop run
```

Le budget est gardé dans `~/.local/share/budget/budget.json` ; sous Windows, `~` est `C:\Users\Zoé`. Rien ne quitte l'ordinateur.

| Commande | Effet |
|---|---|
| `gallop run` | ouvre son budget |
| `gallop run exemple` | une année inventée, pour essayer : rien n'est gardé |
| `gallop run importer releve.csv` | ajoute les lignes `date;libellé;montant` d'un relevé, une seule fois chacune |
| `gallop run exporter tout.csv` | écrit toutes les opérations, pour un tableur |
| `gallop run autre.json` | ouvre un autre fichier |
| `gallop build` | en fait un programme, `budget`, que l'on peut copier où l'on veut |
| `gallop build --windows` | de même pour Windows : `budget.exe` |

| Au clavier | Effet |
|---|---|
| Ctrl+N | une nouvelle opération ; Tab passe d'un champ à l'autre, Entrée enregistre, Échap abandonne |
| ← et → | le mois ou l'année d'avant et d'après |
| ↑, ↓, Page, Début, Fin | parcourt la liste ; Entrée modifie, Suppr supprime |
| Maj+flèches, Ctrl+A, Ctrl+C, Ctrl+X, Ctrl+V | dans un champ : choisit, copie, coupe et colle du texte |
| Ctrl+Z, Ctrl+Y | annule, refait |

- « Importer » ajoute un relevé `.csv` que l'on choisit, et « Exporter » écrit toutes les opérations.
- Une date s'écrit `24/12/2026`, `24/12`, `24` ou `hier`, et un montant `42,50` ou `42.5`.
- La catégorie se devine à partir du libellé, d'après la dernière opération qui portait le même.
- « Revient chaque mois » réécrit l'opération tous les mois, à l'ouverture. Décocher la plus récente l'arrête.
- Une limite par mois se fixe dans « Catégories » ; sa barre devient rouge quand elle est dépassée.
- Un clic sur une catégorie du mois ne montre que ses opérations, et un clic sur un mois de l'année l'ouvre.
- Le budget d'avant la dernière séance reste dans `budget.json.ancien`.
