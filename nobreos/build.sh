#!/bin/bash
# Roda dentro de um container Arch (ver .github/workflows/iso.yml)
set -euo pipefail
ativar_multilib(){ sed -i '/^#\[multilib\]/{s/^#//;n;s/^#//}' "$1"; }
ativar_multilib /etc/pacman.conf
pacman -Syu --noconfirm --needed archiso base-devel git curl

# 1. compila o instalador (makepkg não roda como root)
useradd -m build
echo 'build ALL=(ALL) NOPASSWD: ALL' > /etc/sudoers.d/build
cp -r /w/calamares-pkg /home/build/pkg
chown -R build: /home/build/pkg
su build -c 'cd /home/build/pkg && makepkg -s --noconfirm'
mkdir -p /tmp/repo
cp /home/build/pkg/calamares-[0-9]*.pkg.tar.zst /tmp/repo/
repo-add /tmp/repo/nobre.db.tar.gz /tmp/repo/*.pkg.tar.zst

# 2. parte do perfil oficial do archiso e aplica a NobreOS
P=/tmp/perfil
cp -r /usr/share/archiso/configs/releng "$P"
A="$P/airootfs"
rm -rf "$A/etc/systemd" "$A/etc/ssh" "$A/etc/motd" "$A/etc/pacman.d" "$A/root" "$A/usr/local" "$A/etc/localtime"
cp -r /w/overlay/. "$A/"
tr -s ' ' '\n' < /w/pacotes.txt | sed '/^$/d' > "$P/packages.x86_64"

ativar_multilib "$P/pacman.conf"
cp "$P/pacman.conf" "$A/etc/pacman.conf"       # sistema instalado, sem o repositório local
printf '\n[nobre]\nSigLevel = Optional TrustAll\nServer = file:///tmp/repo\n' >> "$P/pacman.conf"
mkdir -p "$A/etc/pacman.d" "$A/etc/flatpak/remotes.d"
cp /etc/pacman.d/mirrorlist "$A/etc/pacman.d/mirrorlist"
curl -fL https://dl.flathub.org/repo/flathub.flatpakrepo -o "$A/etc/flatpak/remotes.d/flathub.flatpakrepo"

echo 'HOOKS=(base udev microcode modconf kms memdisk archiso archiso_loop_mnt block filesystems keyboard)' \
  > "$A/etc/mkinitcpio.conf.d/archiso.conf"
ln -s /usr/share/zoneinfo/America/Sao_Paulo "$A/etc/localtime"

S="$A/etc/systemd/system"
mkdir -p "$S/multi-user.target.wants" "$S/sysinit.target.wants"
for u in NetworkManager bluetooth lactd; do ln -s "/usr/lib/systemd/system/$u.service" "$S/multi-user.target.wants/"; done
ln -s /usr/lib/systemd/system/sddm.service "$S/display-manager.service"
ln -s /usr/lib/systemd/system/graphical.target "$S/default.target"
ln -s ../nobre-live.service "$S/multi-user.target.wants/"

ln -s /usr/lib/systemd/system/lactd.service "$S/multi-user.target.wants/"
sed -i 's/Arch Linux install medium/NobreOS - testar sem instalar/g' "$P"/efiboot/loader/entries/*.conf "$P"/syslinux/*.cfg
cat >> "$P/profiledef.sh" <<'FIM'
iso_name="nobreos"
iso_label="NOBREOS_$(date +%Y%m)"
iso_publisher="NobreOS"
iso_application="NobreOS"
airootfs_image_tool_options=('-comp' 'zstd' '-Xcompression-level' '15' '-b' '1M')
file_permissions=(
  ["/etc/shadow"]="0:0:400"
  ["/usr/local/bin/nobre-central"]="0:0:755"
  ["/usr/local/bin/nobre-visual"]="0:0:755"
  ["/usr/local/bin/nobre-jogo"]="0:0:755"
  ["/usr/local/sbin/nobre-helper"]="0:0:755"
  ["/usr/local/sbin/nobre-live"]="0:0:755"
  ["/usr/local/sbin/nobre-pos"]="0:0:755"
  ["/usr/local/bin/nobre-visual"]="0:0:755"
  ["/usr/local/bin/nobre-primeiro"]="0:0:755"
  ["/usr/local/bin/nobre-vigia"]="0:0:755"
  ["/usr/local/sbin/nobre-turbo"]="0:0:755"
)
FIM
mkarchiso -v -r -w /tmp/work -o /w/saida "$P"
