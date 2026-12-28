#!/bin/sh
# Installe le registre sur ce serveur, ou le met à jour. À lancer avec sudo, dans le dossier que envoie.sh a déposé :
#
#     sudo sh installe.sh paquets.exemple.fr      la première fois : son adresse, ou plusieurs
#     sudo sh installe.sh                         ensuite
#
# Il peut être relancé autant de fois que l'on veut, et n'efface jamais rien de ce que garde le registre. Si la nouvelle version ne démarre pas, il remet
# l'ancienne.
set -eu
umask 022

R="${RACINE:-}"             # pour les essais : un autre dossier que « / »
ici=$(cd "$(dirname "$0")" && pwd)
nom=gallop-registre
programme=$R/opt/gallop-registre
donnees=$R/var/lib/gallop-registre
copies=$R/var/backups/gallop-registre
reglages=$R/etc/gallop-registre
unites=$R/etc/systemd/system
site=$R/etc/nginx/sites-available/gallop-registre
actif=$R/etc/nginx/sites-enabled/gallop-registre
certificat=$R/etc/letsencrypt/live/gallop-registre/fullchain.pem

dis() { printf '\n%s\n' "$1"; }
rate() { printf '\nÉchec : %s\n' "$1" >&2; exit 1; }

[ "$(id -u)" = 0 ] || rate "ce script se lance avec sudo"
[ -f "$ici/registre" ] || rate "le programme « registre » n'est pas à côté de ce script ; envoyez-le avec envoie.sh"

# --- L'adresse ---
if [ $# -gt 0 ]; then
    for d in "$@"; do
        case $d in
            *[!a-z0-9.-]*|.*|-*|*.) rate "« $d » n'est pas une adresse comme paquets.exemple.fr" ;;
            *.*) ;;
            *) rate "« $d » n'est pas une adresse comme paquets.exemple.fr" ;;
        esac
    done
    mkdir -p "$reglages"
    echo "$*" > "$reglages/adresses"
fi
[ -s "$reglages/adresses" ] || rate "donnez l'adresse du registre : sudo sh installe.sh paquets.exemple.fr"
adresses=$(cat "$reglages/adresses")

# --- Ce dont il a besoin ---
manque=
for p in nginx certbot libsqlite3-0 curl; do dpkg -s "$p" > /dev/null 2>&1 || manque="$manque $p"; done
if [ -n "$manque" ]; then
    dis "Installation de$manque"
    apt-get update -q
    # shellcheck disable=SC2086
    DEBIAN_FRONTEND=noninteractive apt-get install -y -q --no-install-recommends $manque
fi

# --- Son compte, ses dossiers ---
id "$nom" > /dev/null 2>&1 || adduser --system --group --no-create-home --home /var/lib/gallop-registre --shell /usr/sbin/nologin "$nom"
mkdir -p "$programme" "$donnees" "$copies" "$unites/$nom.service.d" "$R/usr/local/bin" "$R/var/www/gallop-registre"
chown "$nom:$nom" "$donnees"
chmod 700 "$donnees"
chown "$nom:sudo" "$copies"
chmod 2750 "$copies"            # le groupe sudo peut les lire, pour en garder une ailleurs

# --- Le programme ---
[ ! -f "$programme/registre" ] || cp -p "$programme/registre" "$programme/registre.avant"
install -m 755 "$ici/registre" "$programme/registre.nouveau"
mv -f "$programme/registre.nouveau" "$programme/registre"
install -m 755 "$ici/copie.sh" "$programme/copie.sh"
for f in gallop-registre.service gallop-registre-copie.service gallop-registre-copie.timer; do install -m 644 "$ici/$f" "$unites/$f"; done

# « sudo registre paquets » : les commandes de la personne qui s'en occupe.
cat > "$R/usr/local/bin/registre" <<'FIN'
#!/bin/sh
[ "$(id -u)" = 0 ] || { echo "cette commande se lance avec sudo : sudo registre $*" >&2; exit 1; }
cd /var/lib/gallop-registre
exec runuser -u gallop-registre -- env REGISTRE_DONNEES=/var/lib/gallop-registre /opt/gallop-registre/registre "$@"
FIN
chmod 755 "$R/usr/local/bin/registre"

repond() {
    for _ in 1 2 3 4 5 6 7 8 9 10; do
        if curl -fsS -o /dev/null http://127.0.0.1:8420/api/packages 2> /dev/null; then return 0; fi
        sleep 1
    done
    return 1
}
relance() {
    systemctl daemon-reload
    systemctl reset-failed "$nom" 2> /dev/null || true
    systemctl restart "$nom" && repond
}

dis "Démarrage du registre"
systemctl enable -q "$nom"
enferme=$unites/$nom.service.d/bac-a-sable
install -m 644 "$ici/bac-a-sable.conf" "$enferme.conf"
if ! relance; then
    # Est-ce le bac à sable, ou le programme ? systemd ne lit que les fichiers en .conf.
    mv -f "$enferme.conf" "$enferme.refuse"
    if relance; then
        echo "Ce serveur ne permet pas d'enfermer davantage le registre : il tourne sans les réglages de bac-a-sable.conf, mais toujours sous son propre compte."
    else
        journalctl -u "$nom" -n 20 --no-pager || true
        if [ -f "$programme/registre.avant" ]; then
            cp -p "$programme/registre.avant" "$programme/registre"
            if relance; then rate "la nouvelle version ne démarre pas ; l'ancienne a été remise, et répond"; fi
        fi
        rate "le registre ne démarre pas ; les lignes ci-dessus disent pourquoi"
    fi
fi
echo "Il répond."
systemctl enable -q --now gallop-registre-copie.timer

# --- Nginx ---
{
    cat "$ici/nginx-commun.conf"
    if [ -f "$certificat" ]; then cat "$ici/nginx-https.conf"; fi
} | sed "s/DOMAINES/$adresses/" > "$site.nouveau"
[ -f "$R/proc/net/if_inet6" ] || sed -i '/listen \[::\]/d' "$site.nouveau"      # un serveur sans IPv6 refuserait ces lignes
[ ! -f "$site" ] || cp -p "$site" "$site.avant"
mv -f "$site.nouveau" "$site"
ln -sf "$site" "$actif"
if ! nginx -t; then
    # L'ancienne configuration revient. Sans elle, le site n'est plus actif : une configuration fausse empêcherait Nginx de redémarrer.
    mv -f "$site" "$site.refuse"
    if [ -f "$site.avant" ]; then cp -p "$site.avant" "$site"; else rm -f "${actif:?}"; fi
    rate "Nginx refuse sa configuration, gardée dans $site.refuse ; ce qu'il servait avant n'a pas changé"
fi
systemctl enable -q nginx
systemctl reload-or-restart nginx

if [ -f "$certificat" ]; then
    dis "Le registre est en ligne : https://${adresses%% *}"
    echo "Pour donner une clé à quelqu'un : sudo registre cle NOM"
else
    options=
    for d in $adresses; do options="$options -d $d"; done
    dis "Il manque le certificat, qui protège ce qui circule. Lancez ces deux commandes ; Let's Encrypt demande une adresse e-mail et d'accepter ses conditions :"
    echo
    echo "    sudo certbot certonly --webroot -w /var/www/gallop-registre --cert-name gallop-registre$options --deploy-hook 'systemctl reload nginx'"
    echo "    sudo sh $ici/installe.sh"
fi
