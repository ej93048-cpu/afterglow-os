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
point=$(echo "$RELEASE" | cut -s -d. -f3); point=${point:-0}
# The month after YY.MM, e.g. 26.12 -> 27.01.
next_month() { local y=${1%.*} m=${1#*.}; m=$((10#$m + 1)); [ $m -gt 12 ] && { m=1; y=$((10#$y + 1)); }; printf '%02d.%02d' "$y" "$m"; }
if [ "${1:-}" = major ]; then
    # A major release gets its own YY.MM: next month's, or the month after the current
    # release if that's already ahead of the calendar (27.01 "Byzantium" in December).
    if [[ "$base" < "$month" ]]; then new=$month; else new=$(next_month "$base"); fi
elif [[ "$base" < "$month" ]]; then
    new=$month                               # first release of a new month
else
    new="$base.$((point + 1))"               # same month, or a release ahead of the calendar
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
