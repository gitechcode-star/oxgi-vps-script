#!/bin/bash
RED='\033[0;31m'; GREEN='\033[0;32m'; YELLOW='\033[1;33m'; CYAN='\033[0;36m'; NC='\033[0m'
SCRIPT_PATH="$(readlink -f -- "${BASH_SOURCE[0]}")"
SCRIPT_DIR="$(cd -- "$(dirname -- "$SCRIPT_PATH")" && pwd)"
if [[ -f "$SCRIPT_DIR/modules/menu-ui.sh" ]]; then
    MODULE_DIR="$SCRIPT_DIR/modules"
else
    MODULE_DIR="$SCRIPT_DIR"
fi
source "$MODULE_DIR/menu-ui.sh"

protocol_ready() {
    local unit endpoint proto port found_separator=0
    while (( $# > 0 )); do
        if [[ "$1" == "--" ]]; then
            found_separator=1
            shift
            break
        fi
        unit="$1"
        systemctl cat "$unit" >/dev/null 2>&1 && systemctl is-active --quiet "$unit" || return 1
        shift
    done
    (( found_separator == 1 )) || return 1
    for endpoint in "$@"; do
        proto="${endpoint%%:*}"
        port="${endpoint##*:}"
        case "$proto" in
            tcp) ss -H -ltn 2>/dev/null | awk -v port="$port" '$4 ~ (":" port "$") {found=1} END {exit !found}' || return 1 ;;
            udp) ss -H -lun 2>/dev/null | awk -v port="$port" '$4 ~ (":" port "$") {found=1} END {exit !found}' || return 1 ;;
            *) return 1 ;;
        esac
    done
}

protocol_row() {
    local label="$1" unit="$2" color state
    local -a units
    shift 2
    read -r -a units <<< "$unit"
    if protocol_ready "${units[@]}" "$@"; then
        color="$OXGI_COLOR_GREEN"
        state="SIN ERRORES"
    else
        color="$OXGI_COLOR_RED"
        state="CON ERRORES / NO INSTALADO"
    fi
    printf '  %-31s : %b%s%b\n' "$label" "$color" "$state" "$OXGI_COLOR_RESET"
}

show_service_status() {
    ui_menu_start "ESTADO DE PROTOCOLOS Y SERVICIOS"
    ui_menu_section "ACCESO SSH Y TUNELES"
    protocol_row "OpenSSH (TCP/22)" "ssh" -- tcp:22
    protocol_row "SSH WebSocket (TCP/80)" "nginx ws-stunnel" -- tcp:80 tcp:2090
    protocol_row "SSH WebSocket TLS (TCP/443)" "nginx ws-stunnel" -- tcp:443 tcp:2090
    protocol_row "Dropbear (TCP/109,143)" "dropbear" -- tcp:109 tcp:143
    protocol_row "Stunnel (TCP/447,777)" "stunnel4" -- tcp:447 tcp:777
    ui_menu_section "V2RAY / XRAY"
    protocol_row "VMess WebSocket (TCP/443)" "nginx xray" -- tcp:443 tcp:10000
    protocol_row "VLESS WebSocket (TCP/443)" "nginx xray" -- tcp:443 tcp:10001
    protocol_row "Trojan WebSocket (TCP/443)" "nginx xray" -- tcp:443 tcp:10002
    protocol_row "Shadowsocks WebSocket (TCP/443)" "nginx xray" -- tcp:443 tcp:10003
    ui_menu_section "UDP"
    protocol_row "BadVPN UDPGW (UDP/7100)" "badvpn-7100" -- udp:7100
    protocol_row "BadVPN UDPGW (UDP/7200)" "badvpn-7200" -- udp:7200
    protocol_row "BadVPN UDPGW (UDP/7300)" "badvpn-7300" -- udp:7300
    read -r -p "Presiona ENTER para volver al menu..."
}

port_is_listening() {
    local transport="$1" port="$2"
    case "$transport" in
        TCP) ss -H -ltn 2>/dev/null | awk -v port="$port" '$4 ~ (":" port "$") {found=1} END {exit !found}' ;;
        UDP) ss -H -lun 2>/dev/null | awk -v port="$port" '$4 ~ (":" port "$") {found=1} END {exit !found}' ;;
        *) return 1 ;;
    esac
}

show_active_ports() {
    local found=0
    ui_menu_start "PROTOCOLOS Y PUERTOS ACTIVOS"
    ui_menu_section "PROTOCOLO                         PUERTO"
    print_port_row() {
        local protocol="$1" transport="$2" port="$3"
        if port_is_listening "$transport" "$port"; then
            printf '  %-33s %s/%s\n' "$protocol" "$port" "$transport"
            found=1
        fi
    }

    print_port_row "OpenSSH" TCP 22
    print_port_row "SSH WebSocket" TCP 80
    print_port_row "VMess WebSocket TLS (/vmess)" TCP 443
    print_port_row "VLESS WebSocket TLS (/vless)" TCP 443
    print_port_row "Trojan WebSocket TLS (/trojan)" TCP 443
    print_port_row "Shadowsocks WebSocket TLS (/ss)" TCP 443
    print_port_row "SSH WebSocket TLS" TCP 443
    print_port_row "Nginx Panel" TCP 81
    print_port_row "Dropbear" TCP 109
    print_port_row "Dropbear" TCP 143
    print_port_row "Stunnel SSH" TCP 447
    print_port_row "Stunnel OpenSSH" TCP 777
    print_port_row "BadVPN UDPGW" UDP 7100
    print_port_row "BadVPN UDPGW" UDP 7200
    print_port_row "BadVPN UDPGW" UDP 7300
    (( found == 1 )) || echo "No se detectaron puertos de OXGI en escucha."
    read -r -p "Presiona ENTER para volver al menu..."
}

while true; do
    ui_menu_start "PANEL DE ADMINISTRACION OXGI"
    ui_menu_section "CUENTAS Y TUNELES"
    ui_menu_item 1 "Usuarios SSH / WebSocket"
    ui_menu_item 2 "Usuarios V2Ray / Xray"
    ui_menu_section "SERVICIOS"
    ui_menu_item 3 "Administrar Nginx"
    ui_menu_item 4 "Administrar WebSocket"
    ui_menu_item 5 "Reiniciar todos los servicios"
    ui_menu_section "ESTADO DEL SERVIDOR"
    ui_menu_item 6 "Estado de servicios"
    ui_menu_item 7 "Puertos activos"
    ui_menu_item 8 "Informacion del sistema"
    ui_menu_exit 9 "Reiniciar VPS"
    ui_menu_exit 0 "Salir"
    ui_menu_prompt "Selecciona una opcion"
    opt="$REPLY"
    case $opt in
        1) bash "$MODULE_DIR/users.sh" ;;
        2) bash "$MODULE_DIR/v2ray.sh" ;;
        3) bash "$MODULE_DIR/nginx.sh" ;;
        4) bash "$MODULE_DIR/websocket.sh" ;;
        5) systemctl restart nginx ws-stunnel dropbear stunnel4 xray fail2ban; echo -e "${GREEN}Done${NC}"; read -r -p "ENTER..." ;;
        6) show_service_status ;;
        7) show_active_ports ;;
        8) echo "Uptime:"; uptime; echo; free -h; echo; df -h; read -r -p "ENTER..." ;;
        9)
            read -r -p "¿Confirmas que quieres reiniciar la VPS ahora? (s/n): " confirm
            case "$confirm" in
                s|S) reboot ;;
                *) echo "Reinicio cancelado."; read -r -p "ENTER..." ;;
            esac
            ;;
        0) clear; exit 0 ;;
        *) echo -e "${RED}Invalid${NC}"; sleep 1 ;;
    esac
done
