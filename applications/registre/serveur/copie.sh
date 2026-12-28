#!/bin/sh
# Lancé chaque nuit par gallop-registre-copie.timer. Garde aussi une copie de la base par jour, pendant un mois : une erreur se remarque parfois tard.
# Les archives, elles, ne changent jamais.
set -eu
registre=/opt/gallop-registre/registre
cd /var/backups/gallop-registre
"$registre" copier .
cp registre.db "registre-$(date +%F).db"
find . -maxdepth 1 -name 'registre-*.db' -mtime +30 -delete
"$registre" verifier
