#!/usr/bin/env bash
# tweak-3770s.sh — base del sistema para el docker-server (Lubuntu 26.04, 16GB)
# Aplica: noatime en raiz, zram 25%, hostname docker-3770s
# Uso: sudo bash tweak-3770s.sh
set -euo pipefail

echo "== 1. noatime en raiz =="
ROOT_LINE=$(grep -E '^\S+\s+/\s+ext4' /etc/fstab)
if ! echo "$ROOT_LINE" | grep -q noatime; then
  NEW_LINE=$(echo "$ROOT_LINE" | sed 's/\bdefaults\b/defaults,noatime/; s/\bdiscard\b/noatime,discard/')
  sed -i "s|$ROOT_LINE|$NEW_LINE|" /etc/fstab
fi
mount -o remount,noatime /
findmnt -no OPTIONS /

echo "== 2. zram =="
apt-get install -y -qq zram-tools
printf 'ALGO=zram\nPERCENT=25\n' > /etc/default/zramswap
systemctl restart zramswap
swapon --show

echo "== 3. hostname =="
hostnamectl set-hostname docker-3770s
hostname
echo LISTO
