#!/usr/bin/bash
# Installs the published Afterglow OS onto disk images, laid out the way its own installer does it
# (EFI, /boot, and Btrfs with root, home and var), for upgrade-test.py:
#   upgrade-disk.sh IMAGE OUT       as root, on GitHub's runner
set -euxo pipefail
[ -n "${GITHUB_ACTIONS:-}" ] || { echo "only for GitHub Actions"; exit 1; }
image="$1"; out="$(mkdir -p "$2" && realpath "$2")"
truncate -s 70G "$out/disk.img"; truncate -s 2G "$out/second.img"
sgdisk -n1:0:+600M -t1:ef00 -n2:0:+2G -n3:0:0 "$out/disk.img"
dev=$(losetup -Pf --show "$out/disk.img"); udevadm settle
mkfs.vfat -F32 "${dev}p1"; mkfs.ext4 -q "${dev}p2"; mkfs.btrfs -q -L ao_fedora "${dev}p3"
mkfs.ext4 -q -L build "$out/second.img"
id() { blkid -s UUID -o value "$1"; }
root=$(id "${dev}p3") boot=$(id "${dev}p2") efi=$(id "${dev}p1") second=$(id "$out/second.img")
m=/mnt/afterglow; mkdir -p $m /mnt/top
mount "${dev}p3" /mnt/top; for s in var home root; do btrfs subvolume create /mnt/top/$s; done
mount -o subvol=root,compress=zstd:1 "${dev}p3" $m; mkdir $m/boot; mount "${dev}p2" $m/boot; mkdir $m/boot/efi; mount "${dev}p1" $m/boot/efi
podman pull -q "$image"
podman run --rm --privileged --pid=host --security-opt label=disable -v /dev:/dev -v /var/lib/containers:/var/lib/containers \
    -v $m:/target:rshared "$image" bootc install to-filesystem --skip-fetch-check --root-mount-spec "UUID=$root" --boot-mount-spec "UUID=$boot" \
    --karg rootflags=subvol=root --karg rw --karg rhgb --karg quiet --karg vconsole.keymap=gb --karg console=tty0 --karg console=ttyS0 /target
# It leaves the filesystems read-only.
for f in /mnt/top $m $m/boot $m/boot/efi; do mount -o remount,rw $f; done
deploy=$(echo $m/ostree/deploy/default/deploy/*.0); etc="$deploy/etc"
cp -a "$m/ostree/deploy/default/var/." /mnt/top/var/

# What a used PC has: an account, files, a saved network and a second drive.
chattr -i "$deploy" || true
label() { local l="$1"; shift; setfattr -h -n security.selinux -v "system_u:object_r:$l:s0" "$@"; }
cat >> "$etc/fstab" <<F
UUID=$root / btrfs subvol=root,compress=zstd:1 0 0
UUID=$boot /boot ext4 defaults 1 2
UUID=$efi /boot/efi vfat umask=0077,shortname=winnt 0 2
UUID=$root /home btrfs subvol=home,compress=zstd:1 0 0
UUID=$root /var btrfs subvol=var,compress=zstd:1 0 0
UUID=$second /var/mnt/build ext4 defaults,nofail 0 2
F
label etc_t "$etc/fstab"
echo 'sam:x:1000:1000:Sam:/var/home/sam:/bin/bash' >> "$etc/passwd"
echo "sam:$(openssl passwd -6 dusk-4821-pass):20000:0:99999:7:::" >> "$etc/shadow"
echo 'sam:x:1000:' >> "$etc/group"; echo 'sam:!::' >> "$etc/gshadow"
if grep -q '^wheel:' "$etc/group"; then sed -i -E '/^wheel:/{s/([^:])$/\1,/; s/$/sam/}' "$etc/group"; else echo 'wheel:x:10:sam' >> "$etc/group"; fi
label passwd_file_t "$etc/passwd" "$etc/group"; label shadow_t "$etc/shadow" "$etc/gshadow"
grep sam "$etc/passwd" "$etc/group"
echo sofa > "$etc/hostname"; label hostname_etc_t "$etc/hostname"
echo 'sam ALL=(ALL) NOPASSWD: ALL' > "$etc/sudoers.d/test"; label etc_t "$etc/sudoers.d/test"
ln -sf /usr/lib/systemd/system/sshd.service "$etc/systemd/system/multi-user.target.wants/sshd.service"
printf '[connection]\nid=Kept network\nuuid=6b1e2a52-37a7-4a52-9d6c-6b2f7a3f9f01\ntype=ethernet\nautoconnect=true\n[ipv4]\nmethod=auto\n' > "$etc/NetworkManager/system-connections/kept.nmconnection"
chmod 600 "$etc/NetworkManager/system-connections/kept.nmconnection"; label NetworkManager_etc_rw_t "$etc/NetworkManager/system-connections/kept.nmconnection"
# The account exists already, so no first-start setup.
touch "$etc/plasma-setup-done"; label etc_t "$etc/plasma-setup-done"
# Only one of the apps from Flathub, to save time.
mkdir -p /mnt/top/var/lib/afterglow
sed 's/#.*//; s/ *$//; /^$/d; /Flatseal/d' "$deploy/usr/share/afterglow/flatpaks.list" > /mnt/top/var/lib/afterglow/flatpaks-offered
h=/mnt/top/home/sam; mkdir -p $h/.ssh "$h/Documents/Unreal Projects/FastFoodSim/Content"
ssh-keygen -q -t ed25519 -N '' -f "$out/key"; cp "$out/key.pub" $h/.ssh/authorized_keys; chmod 700 $h $h/.ssh; chmod 600 $h/.ssh/authorized_keys
(cd "$h/Documents/Unreal Projects/FastFoodSim"; git init -q; echo '{}' > FastFoodSim.uproject
 for i in $(seq 40); do head -c 5M /dev/urandom > "Content/Asset $i.uasset"; done
 git add FastFoodSim.uproject; git -c user.name=Sam -c user.email=sam@example.com commit -qm "Day 8")
chown -R 1000:1000 $h; label user_home_dir_t $h; find $h -mindepth 1 -exec setfattr -h -n security.selinux -v system_u:object_r:user_home_t:s0 {} +
label ssh_home_t $h/.ssh $h/.ssh/authorized_keys; label home_root_t /mnt/top/home
(cd $h && find Documents -type f -print0 | sort -z | xargs -0 sha256sum) > "$out/files.sha256"
umount -R $m; umount /mnt/top; losetup -d "$dev"; podman rmi -af >/dev/null; chmod -R a+rw "$out"; chmod 600 "$out/key"; du -sh "$out"/*
