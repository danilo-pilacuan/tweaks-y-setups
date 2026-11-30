# docker-3770s: base del sistema (noatime, zram, hostname)

- **Fecha:** 2026-11-30
- **Máquina:** i7-3770S, 16GB RAM, Lubuntu 26.04.1 (`docker-3770s`, LAN 192.168.3.132)
- **Disco:** SSD 120GB Toshiba (raíz) + HDD 500GB pendiente de conectar (`/srv/blobs` a futuro)

## Problema

Instalación nueva de Lubuntu trae defaults no aptos para un servidor Docker 24/7:
raíz en `relatime` (escrituras de atime innecesarias), swap en archivo de 512MB
(zero zram) y hostname genérico `lubuntu-desktop`.

## Solución (aplicada y verificada)

```bash
# 1. noatime en raiz (fstab + remount en vivo, sin reboot)
sudo sed -i 's| / ext4    discard| / ext4    noatime,discard|' /etc/fstab
sudo mount -o remount,noatime /
findmnt -no OPTIONS /          # -> rw,noatime,discard

# 2. zram (25% de 16GB = ~4GB comprimido; el swapfile queda de respaldo inerte)
sudo apt install -y zram-tools
printf 'ALGO=zram\nPERCENT=25\n' | sudo tee /etc/default/zramswap
sudo systemctl restart zramswap
swapon --show                  # /dev/zram0 ~7.8G PRIO 100

# 3. hostname
sudo hostnamectl set-hostname docker-3770s
```

Script completo: `archivos/tweak-3770s.sh` (idempotente; requiere sudo).

## Estado pendiente

- HDD 500GB por conectar (no aparece en lsblk hasta conectar cables SATA).
  Al conectarlo: partición ext4 única, `noatime` en fstab, montaje en
  `/srv/blobs` (volumen directo del blob store; nunca dentro de /var/lib/docker),
  `smartd` activado.

## Verificación

- `findmnt -no OPTIONS /` contiene `noatime`
- `swapon --show` lista `/dev/zram0` con prioridad 100
- `hostname` = docker-3770s
