#!/bin/sh
# Construit le registre sur cet ordinateur et le dépose sur le serveur, dans ~/registre. Les réglages de ssh passent tels quels :
#
#     sh serveur/envoie.sh -i ~/.ssh/ma_cle moi@178.0.0.1
#
# Si la clé a un mot de passe, le bureau le demande parfois dans une fenêtre, et ssh attend sans rien dire. Pour le taper dans le terminal :
#
#     sh serveur/envoie.sh -o IdentityAgent=none -i ~/.ssh/ma_cle moi@178.0.0.1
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
echo
echo "Envoi au serveur... Si rien ne vient, votre clé attend son mot de passe : regardez si votre bureau a ouvert une fenêtre."
echo "Pour le taper ici : Ctrl+C, puis la même commande avec « -o IdentityAgent=none » juste après envoie.sh."
tar -cz -C "$colis" . | ssh "$@" 'mkdir -p ~/registre && tar -xz -C ~/registre'
echo
echo "Déposé dans ~/registre. Connectez-vous au serveur, puis :"
echo
echo "    sudo sh ~/registre/installe.sh ADRESSE      la première fois, avec l'adresse du registre"
echo "    sudo sh ~/registre/installe.sh              pour une mise à jour"
