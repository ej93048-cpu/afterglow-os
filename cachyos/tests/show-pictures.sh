#!/usr/bin/bash
# Print small copies of the pictures in a folder into the build log, for when the log is
# all that can be opened: show-pictures.sh FOLDER. Each line: PICTURE name base64-jpeg-part
im=$(command -v magick || command -v convert)
for f in "$1"/*.png; do
    [ -s "$f" ] || continue
    "$im" "$f" -resize 1100x -quality 72 jpg:- | base64 -w 4000 | sed "s/^/PICTURE $(basename "$f" .png) /"
done
