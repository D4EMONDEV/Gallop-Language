#!/bin/sh
# Construit le registre sur cet ordinateur et le dépose sur le serveur, dans ~/registre. Les réglages de ssh passent tels quels :
#
#     sh serveur/envoie.sh -i ~/.ssh/ma_cle moi@178.0.0.1
#
# Il ne change rien d'autre là-bas : c'est installe.sh, lancé ensuite avec sudo, qui installe.
set -eu
[ $# -gt 0 ] || { echo "usage : sh serveur/envoie.sh [réglages de ssh] moi@serveur" >&2; exit 1; }
cd "$(dirname "$0")/.."
gallop=../../gallop
[ -x "$gallop" ] || gallop=gallop
colis=../../build/registre
mkdir -p "$colis"
"$gallop" test
"$gallop" build -o "$colis/registre"
cp serveur/*.service serveur/*.timer serveur/*.conf serveur/copie.sh serveur/installe.sh "$colis"
tar -cz -C "$colis" . | ssh "$@" 'mkdir -p ~/registre && tar -xz -C ~/registre'
echo
echo "Déposé dans ~/registre. Connectez-vous au serveur, puis :"
echo
echo "    sudo sh ~/registre/installe.sh ADRESSE      la première fois, avec l'adresse du registre"
echo "    sudo sh ~/registre/installe.sh              pour une mise à jour"
