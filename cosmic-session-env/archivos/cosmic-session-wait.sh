#!/bin/sh
# Espera a que el DRM se estabilice antes de lanzar la sesión COSMIC.
# Evita la carrera simpledrm(card0) vs amdgpu: card0 efímero desaparece
# cuando amdgpu toma el framebuffer y cosmic-comp muere si abre card0.
#
# DESTINO: /usr/local/bin/cosmic-session-wait.sh
# IMPORTANTE: el final es `exec start-cosmic`, NO `exec cosmic-session`.
# start-cosmic arma el entorno completo de la sesión (XDG_CURRENT_DESKTOP,
# DCONF_PROFILE, QT_QPA_PLATFORM, keyring, import-environment al user manager).
# Lanzar cosmic-session directo rompe Alt+Tab y los portales
# (ver cosmic-portal-screenshot/ y pop-os/cosmic-epoch#972).
i=0
prev=""
stable=0
while [ $i -lt 150 ]; do
    if [ -e /sys/module/amdgpu ]; then
        cur=$(ls /dev/dri/card* 2>/dev/null | sort | tr '\n' ' ')
        if [ -n "$cur" ] && [ "$cur" = "$prev" ]; then
            stable=$((stable+1))
            if [ $stable -ge 10 ]; then
                break
            fi
        else
            stable=0
            prev="$cur"
        fi
    fi
    i=$((i+1))
    sleep 0.2
done
exec start-cosmic
