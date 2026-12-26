# Essais de code machine

Trois petits programmes du 26 décembre 2026, qui ont montré que Gallop peut se passer d'un compilateur C sur Linux x86-64. Ils ne font pas partie de `gallop`,
et servent de point de départ au [vrai générateur](../../docs/decisions.md#se-passer-du-c).

| Fichier | Rôle |
|---|---|
| `machine.gp` | les instructions du processeur, octet par octet, et le fichier exécutable qui les contient |
| `natif.gp` | traduit une petite partie de Gallop : `int`, `bool`, conditions, boucles, méthodes et textes écrits |
| `lien.gp` | fabrique un exécutable qui appelle SDL, zlib et la bibliothèque C déjà installées |

`natif.gp` se sert des fichiers de `compiler/` : pour l'essayer, le copier à côté d'eux, avec `machine.gp`.
