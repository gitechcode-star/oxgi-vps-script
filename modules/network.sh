#!/usr/bin/env bash

NETWORK_SYSCTL_FILE="/etc/sysctl.d/99-oxgi-network.conf"

apply_network_optimization() {
    if [[ $EUID -ne 0 ]]; then
        echo "Se requieren permisos de root para aplicar los ajustes de red."
        return 1
    fi

    install -d -m 0755 /etc/sysctl.d || return 1
    cat > "$NETWORK_SYSCTL_FILE" <<'EOF'
# OXGI: buffers TCP/UDP, cola de conexiones y control de congestion.
net.core.default_qdisc=fq
net.core.somaxconn=4096
net.core.netdev_max_backlog=16384
net.core.rmem_max=16777216
net.core.wmem_max=16777216
net.ipv4.tcp_max_syn_backlog=8192
net.ipv4.tcp_rmem=4096 131072 16777216
net.ipv4.tcp_wmem=4096 131072 16777216
net.ipv4.tcp_mtu_probing=1
net.ipv4.tcp_slow_start_after_idle=0
net.ipv4.tcp_keepalive_time=60
net.ipv4.tcp_keepalive_intvl=15
net.ipv4.tcp_keepalive_probes=3
net.ipv4.udp_rmem_min=8192
net.ipv4.udp_wmem_min=8192
EOF

    # BBR is commonly shipped as a module, so load it before checking support.
    modprobe tcp_bbr 2>/dev/null || true
    if sysctl net.ipv4.tcp_available_congestion_control 2>/dev/null | grep -qw bbr; then
        printf '%s\n' 'net.ipv4.tcp_congestion_control=bbr' >> "$NETWORK_SYSCTL_FILE"
    fi

    if ! sysctl -p "$NETWORK_SYSCTL_FILE" >/dev/null; then
        echo "No se pudieron cargar todos los ajustes del perfil de red."
        return 1
    fi
    echo "Perfil de red OXGI aplicado."
    show_network_optimization
}

show_network_optimization() {
    local congestion qdisc
    congestion=$(sysctl -n net.ipv4.tcp_congestion_control 2>/dev/null || echo "no disponible")
    qdisc=$(sysctl -n net.core.default_qdisc 2>/dev/null || echo "no disponible")
    printf 'Control de congestion TCP: %s\n' "$congestion"
    printf 'Cola de red predeterminada: %s\n' "$qdisc"
    printf 'Buffers TCP (lectura/escritura): %s / %s bytes maximos\n' \
        "$(sysctl -n net.ipv4.tcp_rmem 2>/dev/null | awk '{print $3}')" \
        "$(sysctl -n net.ipv4.tcp_wmem 2>/dev/null | awk '{print $3}')"
    if [[ "$congestion" != "bbr" ]]; then
        echo "BBR no esta activo; el kernel o el proveedor puede no ofrecerlo."
    fi
}

check_video_egress() {
    local label url result
    if ! command -v curl >/dev/null 2>&1; then
        echo "No encuentro curl para probar la salida de Internet."
        return 1
    fi
    echo "Pruebas desde la VPS (no prueban el telefono ni miden el caudal del tunel):"
    for label in youtube facebook tiktok; do
        case "$label" in
            youtube) url="https://www.youtube.com/generate_204" ;;
            facebook) url="https://www.facebook.com/" ;;
            tiktok) url="https://www.tiktok.com/" ;;
        esac
        if result=$(curl -4 -L -sS -o /dev/null --connect-timeout 5 --max-time 15 \
            -w 'HTTP %{http_code}; conexion %{time_connect}s; total %{time_total}s' "$url" 2>&1); then
            printf '%-10s OK: %s\n' "$label" "$result"
        else
            printf '%-10s ERROR: %s\n' "$label" "$result"
        fi
    done
    echo "Si estas pruebas pasan y en el cliente no, revisa que la app use modo VPN/TUN y enrute todo el trafico por el proxy."
    echo "Para tuneles SSH, configura el cliente para enrutar el trafico de video por la conexion SSH y activa UDPGW si la app lo admite."
}

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    if [[ "${1:-}" == "--apply" ]]; then
        apply_network_optimization
        exit $?
    fi
    source "$(dirname -- "${BASH_SOURCE[0]}")/menu-ui.sh"
    while true; do
        ui_menu_start "OPTIMIZACION DE RED"
        show_network_optimization
        echo
        ui_menu_item 1 "Aplicar perfil de red TCP/UDP"
        ui_menu_item 2 "Probar salida a YouTube/Facebook/TikTok"
        ui_menu_exit 0 "Volver"
        ui_menu_prompt "Selecciona una opcion"
        case "$REPLY" in
            1) apply_network_optimization; read -r -p "Presiona ENTER para volver..." ;;
            2) check_video_egress; read -r -p "Presiona ENTER para volver..." ;;
            0) exit 0 ;;
        esac
    done
fi
