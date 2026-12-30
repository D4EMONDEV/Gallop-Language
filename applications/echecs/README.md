# Mes échecs

Une partie d'échecs contre l'ordinateur, à la force que l'on veut, ou contre quelqu'un assis à côté. Écrit en [Gallop](../../README.md), sans une ligne de C.

```bash
gallop run              # rouvre votre partie
gallop run exemple      # une partie célèbre, à finir en deux coups : rien n'est gardé
```

![Une partie espagnole contre l'ordinateur](../../docs/echecs.png)

| Commande | Effet |
|---|---|
| `gallop run` | rouvre la partie en cours, ou en commence une |
| `gallop run partie.pgn` | revoit une partie enregistrée, d'ici ou d'un autre logiciel |
| `gallop run exemple` | une partie célèbre, à finir en deux coups : rien n'est gardé |
| `gallop run cherche "POSITION" --secondes 10` | le meilleur coup d'une position écrite en FEN, et ce à quoi l'ordinateur s'attend |
| `gallop run duel 3 5 --parties 20` | l'ordinateur contre lui-même, à deux niveaux |
| `gallop build` | en fait un programme, `echecs`, que l'on peut copier où l'on veut |
| `gallop build --windows` | en fait un pour Windows, `echecs.exe` |

## Jouer

Tirez une pièce, ou cliquez dessus, puis là où elle doit aller : les points montrent où elle a le droit de se poser. Un pion qui arrive au bout demande ce qu'il devient.

| Bouton | Touche | Effet |
|---|---|---|
| Reprendre | Ctrl+Z | reprend votre dernier coup, et la réponse de l'ordinateur |
| Un conseil | C | l'ordinateur cherche pour vous, et une flèche montre le coup |
| Retourner | F | met les Noirs en bas, ou les Blancs |
| Nouvelle partie | N | choisit l'adversaire, sa force et votre couleur |
| | ←, →, Début, Fin | revoit la partie, coup par coup ; un clic dans la liste aussi |

## Sa force

| Niveau | Ce qu'il fait |
|---|---|
| Débutant, Facile, Moyen | regarde un, deux ou trois coups d'avance, et se trompe exprès, de moins en moins |
| Bon | regarde cinq coups d'avance, presque sans se tromper |
| Fort, Très fort, Maître | réfléchit au plus une demi-seconde, deux secondes ou huit, aussi loin qu'il le peut |

Ces coups d'avance sont ceux des deux joueurs, comptés un par un. Quand une prise est encore possible au bout, il continue jusqu'à ce que tout soit calme.

## À savoir

- Toutes les règles y sont : le roque, la prise en passant, la promotion, le pat, la même position trois fois, cinquante coups sans prise ni pion, et trop peu de pièces pour un mat.
- La partie est gardée toute seule après chaque coup, dans `~/.local/share/echecs/partie.json`. Rien ne quitte l'ordinateur.
- « Enregistrer… » écrit un fichier `.pgn`, que tous les logiciels d'échecs savent lire.
- Le nom de l'ouverture s'affiche tant que la partie en suit une connue. À partir du niveau Moyen, l'ordinateur pioche ses premiers coups
  dans une cinquantaine d'ouvertures : ses parties ne se ressemblent pas.
