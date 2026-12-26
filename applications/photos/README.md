# Mes photos

Range un dossier de photos par année et par mois, et trouve celles qui sont en double. Écrit en [Gallop](../../README.md).

```bash
gallop run
```

Rien ne quitte l'ordinateur, et aucune photo n'est déplacée ni jetée sans que vous le demandiez.

| Commande | Effet |
|---|---|
| `gallop run` | rouvre le dernier dossier |
| `gallop run ~/Images` | ouvre celui-ci, avec tous ceux qu'il contient |
| `gallop run exemple` | des photos inventées, pour essayer : elles sont effacées à la fin |
| `gallop run doublons ~/Images` | écrit la liste des photos en double, sans rien changer |
| `gallop run ranger ~/Images ~/Album` | copie les photos dans `~/Album`, un dossier par mois |
| `gallop build` | en fait un programme, `photos`, que l'on peut copier où l'on veut |
| `gallop build --windows` | de même pour Windows : `photos.exe` |

| Au clavier | Effet |
|---|---|
| ←, ↑, →, ↓, Page, Début, Fin | va d'une photo à l'autre |
| Entrée, ou un double clic | la montre en grand ; ← et → passent aux suivantes, Échap revient |
| Ctrl+O | ouvre un autre dossier |
| Ctrl+Z | remet où elles étaient les photos que l'on vient de déplacer |
| F5 | relit le dossier |

- La date vient de la photo elle-même, là où l'appareil l'a écrite, sinon de son nom, comme `IMG_20261225_183005.jpg`. Sans l'un ni l'autre, la photo va dans
  « Sans date » : la date du fichier est souvent celle d'une copie, et serait fausse.
- « Ranger » **copie** les photos dans `2026/2026-12`, sauf si l'on coche « Déplacer ». Une photo n'en remplace jamais une autre : si le nom est pris, elle devient
  `photo (2).jpg`, et si la même y est déjà, elle n'est pas recopiée.
- « Doublons » ne montre que des photos exactement identiques, octet pour octet. Celle qui est proposée a une date, ne s'appelle pas « copie », et a
  le chemin le plus court. Un clic en choisit une autre, et « Tout garder » laisse le groupe tranquille.
  Les autres vont à la corbeille du bureau, qui peut les rendre. Une photo retouchée ou réduite n'est pas un doublon.
- Les liens vers des photos, et les fichiers et dossiers cachés, sont ignorés.
- Les images JPEG, PNG, WebP, GIF, HEIC, TIFF et les fichiers bruts des appareils sont reconnus. Ceux que l'ordinateur ne sait pas afficher se rangent quand même.
- Le dernier dossier ouvert est retenu dans `~/.local/share/photos/reglages.json`.
