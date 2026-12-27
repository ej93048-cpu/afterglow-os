# Move from Afterglow OS to Halflight OS

Moving is optional. Afterglow OS keeps getting updates.

There are two ways. **Upgrading in place** keeps your files where they are and keeps Afterglow
on the PC until you delete it. **Starting fresh** from a USB stick erases the PC.

## Upgrade in place

`upgrade/halflight-upgrade` puts Halflight beside Afterglow on the same drive. Your account,
password, files, Flathub apps, networks and other drives come along. It needs 25 GB free, Secure
Boot off, and an unencrypted drive laid out the way Afterglow's installer does it.

1. **Back up** anything you can't lose, on another drive.
2. `sudo cachyos/upgrade/halflight-upgrade check` says whether your PC can do it, and changes nothing.
3. If Secure Boot is on and the PC has an NVIDIA card, run
   `sudo rpm-ostree kargs --delete-if-present=lockdown=integrity` before you turn Secure Boot off.
   Otherwise Afterglow refuses its NVIDIA driver and shows a low resolution. Then turn it off in the BIOS.
4. `sudo cachyos/upgrade/halflight-upgrade install`, then restart and sign in. If Halflight doesn't
   start, turn the PC off and on again: that starts Afterglow.
5. To go back, choose Afterglow in the start menu, or run
   `sudo /var/lib/halflight-upgrade/halflight-upgrade go-back`. To take Halflight off again, run it
   with `remove` in Afterglow.
6. When you're happy, run it with `finish` in Halflight. That deletes Afterglow and frees its space.

Apps you added to Afterglow outside Flathub, and firewall settings, don't come along. The desktop
gets Halflight's look, so taskbar pins start fresh.

## Start fresh

This **erases the PC**, then puts your things back from a backup. Set aside an evening, mostly
for game downloads.

You need a USB stick for the installer (8 GB or more) and a **different** drive or a
server for the backup.

1. **Back up.** Open Afterglow Backup, pick your drive or server, leave files, game saves
   and settings ticked, and press Back up now. Open the drive in Files and check that
   your documents are there.
2. **Check what a backup leaves out.** Installed games download again. Files outside
   Desktop, Documents, Pictures, Music, Videos and Downloads aren't included, and
   Downloads only if you ticked it. Copy anything else you want to keep yourself.
3. **Install.** Write the Halflight installer to the USB stick, start the PC from it and
   follow the steps. Unplug the backup drive first, so it can't be picked by mistake.
4. **Restore.** Sign in, plug the backup drive in, and Halflight Welcome offers to
   restore. Sign out and in again when it's done.

Your files, game saves, app settings and list of servers come back. The desktop gets
Halflight's look, so taskbar pins start fresh.
