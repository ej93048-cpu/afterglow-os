#!/usr/bin/bash
# Bump build_files/release.conf to the next Afterglow OS release (see that file).
#   scripts/bump-release.sh          new version number, same codename
#   scripts/bump-release.sh major    new version number and the next codename
# Version numbers: YY.MM for the first release of a month, then YY.MM.1, YY.MM.2, ...
set -euo pipefail
cd "$(dirname "$0")/.."
. build_files/release.conf

month=$(date +%y.%m)
base=$(echo "$RELEASE" | cut -d. -f1,2)   # YY.MM without any point number
if [ "$base" = "$month" ]; then
    point=$(echo "$RELEASE" | cut -s -d. -f3); point=${point:-0}
    new="$month.$((point + 1))"
else
    new=$month
fi

newname=$CODENAME
if [ "${1:-}" = major ]; then
    mapfile -t names < <(grep -v '^#' build_files/codenames | sed '/^$/d')
    newname=${names[0]}
    for i in "${!names[@]}"; do
        if [ "${names[$i]}" = "$CODENAME" ]; then
            newname=${names[$(( (i + 1) % ${#names[@]} ))]}
        fi
    done
fi

sed -i -e "s/^RELEASE=.*/RELEASE=\"$new\"/" -e "s/^CODENAME=.*/CODENAME=\"$newname\"/" build_files/release.conf
echo "Afterglow OS $RELEASE \"$CODENAME\" -> $new \"$newname\""
