# Afterglow Update Server support (client side): re-pick the update source hourly, so a
# PC falls back to GitHub when the server is away and returns when it's back.
systemctl enable afterglow-update-source.timer
