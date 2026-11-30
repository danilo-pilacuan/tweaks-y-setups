# rEFInd como gestor de arranque (dual boot Windows / Pop!_OS 26.04)

Máquina: pop-os · Fecha: 2026-11-27

## Setup

- `refind` 0.14.2 (apt) instalado en el ESP de Pop (`sdb1`, PARTUUID 8fd0b7c4-...), primera opción en el BootOrder de la placa.
- Windows arranca desde su propio ESP en el otro disco (`bootmgfw.efi`, detectado automáticamente por rEFInd).
- El kernel de Pop vive en `/boot` (ext4, dentro del LUKS+LVM `cryptdata`); rEFInd lo detecta con el driver `ext4_x64.efi` y las opciones de `/boot/refind_linux.conf`:

  ```
  "Boot with standard options"  "root=UUID=a7d08d9b-... ro quiet loglevel=0 systemd.show_status=false splash threadirqs rd.luks.uuid=b0069021-..."
  ```

- LUKS se desbloquea solo vía TPM2 (`/etc/crypttab`: `luks,discard,tpm2-device=auto`), por lo que el splash de Plymouth (logo Pop) corre sin interrupciones.
- Tema: `refind-theme-regular` (incluido en `EFI/refind/themes/`).

## Ajuste: eliminar entrada Linux duplicada y boot verboso

Problema: rEFInd mostraba dos entradas Linux y la segunda (copia del kernel que Pop
instala en el ESP, `EFI/Pop_OS-<uuid>/vmlinuz.efi`) arrancaba sin opciones → texto
verboso del kernel.

Fix (una línea en `/boot/efi/EFI/refind/refind.conf`):

```
dont_scan_files systemd-bootx64.efi,BOOTX64.EFI,vmlinuz.efi,vmlinuz,vmlinuz.old,initrd.img,initrd.img.old
```

- Oculta la copia del ESP (`vmlinuz.efi`, presente en `EFI/Pop_OS-<uuid>` y
  `EFI/Recovery-*`), los symlinks de /boot (`vmlinuz`, `vmlinuz.old`, `initrd.img`,
  `initrd.img.old`) y el fallback `BOOTX64.EFI`/`systemd-bootx64.efi`; queda una
  sola entrada Linux que usa `refind_linux.conf` (quiet + splash).
- Sobrevive a actualizaciones de kernel: rEFInd sigue autodetectando nuevos kernels
  en `/boot`; la copia del ESP queda oculta igual (mismo nombre de archivo).

## Advertencia: refind-install borra este fix

Al re-ejecutar `refind-install` (o reinstalar el paquete refind) se regenera
`refind.conf` y la línea `dont_scan_files` vuelve a su valor por defecto
(`dont_scan_files BOOTX64.EFI`) → reaparecen 3 entradas Linux. Volver a aplicar
la línea de arriba y reiniciar.

## Restaurar

1. `sudo apt install refind` (o `refind-install` si el ESP ya existe) y copiar de nuevo `drivers_x64/ext4_x64.efi` + tema.
2. Crear `/boot/refind_linux.conf` con las opciones de arriba (ajustar UUID de root y LUKS).
3. Aplicar la línea `dont_scan_files` del fix.
