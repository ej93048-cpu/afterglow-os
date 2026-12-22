# Halflight's KDE defaults come first, then CachyOS's and the system's.
case ":${XDG_CONFIG_DIRS:-/etc/xdg}:" in
    *:/usr/share/afterglow/xdg:*) ;;
    *) export XDG_CONFIG_DIRS="/usr/share/afterglow/xdg:${XDG_CONFIG_DIRS:-/etc/xdg}" ;;
esac
