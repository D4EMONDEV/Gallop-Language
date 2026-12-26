#!/bin/sh
# Installe @NAME@ :  sh @FILE@
# Toutes les options :  sh @FILE@ --help
#
# Après la dernière ligne de ce script vient une archive. Il la déballe dans un dossier provisoire, puis lance le programme qu'elle
# contient, écrit en Gallop : installer/setup.gp.

fail() { echo "gallop : $1" >&2; exit 1; }

main() {
    [ -f "$0" ] || fail "enregistrez d'abord ce fichier, puis lancez-le avec « sh »"
    [ "$(uname -s)" = Linux ] || fail "cet installateur est fait pour Linux"
    case "$(uname -m)" in
        x86_64 | amd64) ;;
        *) fail "cet installateur est fait pour les processeurs x86-64, et celui-ci est « $(uname -m) »" ;;
    esac
    for tool in tail tar gzip mktemp rm; do
        command -v "$tool" > /dev/null 2>&1 || fail "il manque la commande « $tool »"
    done
    tail -n +@LINE@ "$0" | gzip -t 2> /dev/null || fail "ce fichier est abîmé ou incomplet ; téléchargez-le à nouveau"

    place=$(mktemp -d) || fail "impossible de créer un dossier provisoire"
    trap 'rm -rf "$place"' EXIT
    trap 'exit 130' INT
    trap 'exit 143' TERM HUP
    tail -n +@LINE@ "$0" | gzip -dc | tar -xf - -C "$place" || fail "impossible de déballer l'archive dans $place"
    "$place/setup" --check || fail "impossible de lancer un programme depuis $place ; choisissez un autre dossier : TMPDIR=\$HOME sh $0"
    "$place/setup" "--from=$place" "$@"
}

main "$@"
exit
