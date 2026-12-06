# Lock screen in the same "side panel" style as the login screen. Patches Plasma's own
# lock screen layout and leaves its unlocking logic alone; if a new Plasma changed the
# file, the script keeps the stock lock screen (see afterglow-lockscreen.py).
python3 /ctx/afterglow-lockscreen.py \
    /usr/share/plasma/shells/org.kde.plasma.desktop/contents/lockscreen/LockScreenUi.qml
