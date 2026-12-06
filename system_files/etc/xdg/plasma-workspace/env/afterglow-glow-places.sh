# Glow (Afterglow OS file explorer): give new accounts the Afterglow sidebar before
# anything in the session reads it. Sourced by startplasma; does nothing once the
# account has a sidebar (~/.local/share/user-places.xbel), so users' changes stay.
[ -x /usr/libexec/afterglow-glow-places ] && /usr/libexec/afterglow-glow-places >/dev/null 2>&1
true
