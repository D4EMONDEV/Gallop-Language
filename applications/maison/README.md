# Ma maison

Dessinez le plan de votre maison vu de dessus, promenez-vous dedans en 3D à l'heure que vous voulez, et prenez-en une photo réaliste. Écrit en [Gallop](../../README.md).

```bash
gallop run exemple      # une maison meublée, pour essayer : rien n'est gardé
gallop run              # la vôtre
```

![Le plan de la maison d'exemple](../../docs/maison.png)

| Commande | Effet |
|---|---|
| `gallop run` | rouvre votre maison |
| `gallop run chalet.json` | en ouvre une autre, ou la commence |
| `gallop run exemple` | une maison meublée, pour essayer : rien n'est gardé |
| `gallop run plan plan.png` | écrit le plan, avec ses mesures, dans une image |
| `gallop run photo salon.png --piece Salon --heure 21h30` | photographie une pièce ; sans `--piece`, la plus grande |
| `gallop build` | en fait un programme, `maison`, que l'on peut copier où l'on veut |

`plan` et `photo` acceptent aussi `--maison chalet.json`, ou `--maison exemple`.

## Dessiner

| Outil | Ce qu'il fait |
|---|---|
| Choisir | montre à droite les mesures de ce que l'on clique, à changer à la main ; tirer un mur, une porte ou un meuble le déplace |
| Pièce | tirez un rectangle : ses murs se collent à ceux qui sont déjà là |
| Mur | cliquez d'un coin à l'autre ; tapez une longueur, comme `3,5`, puis Entrée, pour un mur exact |
| Porte, Fenêtre | cliquez sur un mur ; une porte s'ouvre du côté de la souris |
| Meuble | choisissez-le à droite ; près d'un mur, il se tourne tout seul vers la pièce |

| Au clavier et à la souris | Effet |
|---|---|
| Ctrl+Z, Ctrl+Y | annule, refait |
| R, Majuscule+R | tourne le meuble d'un quart de tour, ou de 15 degrés |
| Ctrl+D, Suppr | copie le meuble, supprime ce qui est choisi |
| ←, ↑, →, ↓ | déplace le meuble de 5 cm, ou de 1 cm avec Majuscule |
| Majuscule en tirant | rien ne se colle, et les murs peuvent pencher |
| la molette, Début | approche ou éloigne le plan, le montre en entier |
| Échap | abandonne le geste en cours, puis l'outil |

Une pièce n'est jamais dessinée à part : c'est tout endroit entouré de murs. Déplacez un mur, et la surface des deux pièces qu'il sépare change aussitôt.

## Se promener

- « Visiter en 3D » : les flèches ou ZQSD pour marcher, la souris pour regarder, Majuscule pour aller vite. Les murs et les meubles arrêtent ; les portes sont ouvertes.
- « D'en haut » montre la maison sans son toit : tirez pour tourner autour.
- Le curseur du bas change l'heure, et les boutons à côté, la saison. Le soleil est à sa vraie place pour la ville choisie et le nord de la boussole ; le soir, les lampes
  s'allument.
- « Photo » suit la lumière elle-même, d'un mur à l'autre. L'image se précise sous vos yeux : belle en une à trois minutes sur un ordinateur portable, un peu plus le soir.

## À savoir

- La maison est gardée toute seule dans `~/.local/share/maison/maison.json`, avec la version d'avant à côté. Rien ne quitte l'ordinateur.
- La 3D demande Linux et une carte graphique qui connaît Vulkan 1.3, comme le paquet [scene](https://gallop-packages.darklash.fr/scene) qui la dessine. Sans elle, le plan
  marche quand même, et le dit. Pour la même raison, `gallop build --windows` ne peut pas encore en faire un programme pour Windows.
- Une maison n'a qu'un étage, et son toit est plat.
