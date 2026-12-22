# Halflight's KDE defaults come first, then CachyOS's and the system's.
case ":${XDG_CONFIG_DIRS:-/etc/xdg}:" in
    *:/usr/share/afterglow/xdg:*) ;;
    *) export XDG_CONFIG_DIRS="/usr/share/afterglow/xdg:${XDG_CONFIG_DIRS:-/etc/xdg}" ;;
esac
# Our names for a few KDE apps, such as App Store for Discover.
case ":${XDG_DATA_DIRS:-}:" in
    *:/usr/share/afterglow/data:*) ;;
    *) export XDG_DATA_DIRS="/usr/share/afterglow/data:${XDG_DATA_DIRS:-/usr/local/share:/usr/share}" ;;
esac
