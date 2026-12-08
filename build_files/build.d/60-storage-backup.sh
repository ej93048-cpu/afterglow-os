# Afterglow Storage (storage cleaner) and Afterglow Backup (/usr/lib/afterglow-storage,
# /usr/lib/afterglow-backup). Backup copies with rsync, over SSH for a server.
dnf5 install -y rsync openssh-clients
chmod 0755 /usr/libexec/afterglow-storage-admin
# Hourly check; it only backs up as often as the user chose, and only once set up.
systemctl --global enable afterglow-backup.timer
