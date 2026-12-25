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
    ui_menu_section "ACCESO SSH Y WEBSOCKET"
    protocol_row "OpenSSH (TCP/22)" "ssh" -- tcp:22
    protocol_row "Nginx panel local (TCP/81)" "nginx" -- tcp:81
    protocol_row "SSH WebSocket HTTP Custom (TCP/80)" "nginx ws-stunnel" -- tcp:80 tcp:2090
    protocol_row "SSH SSL WebSocket HTTP Custom (TCP/443)" "nginx ws-stunnel" -- tcp:443 tcp:2090
    ui_menu_section "BADVPN UDPGW PUBLICO"
    protocol_row "BadVPN UDPGW publico (TCP/7100,7200,7300)" "badvpn-7100 badvpn-7200 badvpn-7300" -- tcp:7100 tcp:7200 tcp:7300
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
    ui_menu_start "PUERTOS ACTIVOS DEL PERFIL OXGI"
    print_port_row() {
        local protocol="$1" port="$2"
        if port_is_listening TCP "$port"; then
            printf '  %-33s %s/TCP\n' "$protocol" "$port"
            found=1
        fi
    }
    print_port_row "OpenSSH" 22
    print_port_row "Nginx panel local" 81
    print_port_row "SSH WebSocket HTTP Custom" 80
    print_port_row "SSH SSL WebSocket HTTP Custom" 443
    print_port_row "BadVPN UDPGW" 7100
    print_port_row "BadVPN UDPGW" 7200
    print_port_row "BadVPN UDPGW" 7300
    (( found == 1 )) || echo "No se detectaron puertos del perfil OXGI."
    read -r -p "Presiona ENTER para volver al menu..."
}
auto_panel_enabled() {
    [[ ! -r /etc/oxgi/auto_panel.conf ]] || [[ "$(cat /etc/oxgi/auto_panel.conf 2>/dev/null)" == "on" ]]
}

toggle_auto_panel() {
    local state temp
    if auto_panel_enabled; then
        state="off"
    else
        state="on"
    fi
    temp=$(mktemp /etc/oxgi/auto_panel.conf.XXXXXX) || return 1
    printf '%s\n' "$state" > "$temp" || { rm -f "$temp"; return 1; }
    chmod 644 "$temp"
    mv "$temp" /etc/oxgi/auto_panel.conf || { rm -f "$temp"; return 1; }
    ui_menu_start "PREFERENCIAS DEL PANEL"
    if [[ "$state" == "on" ]]; then
        printf '%bEl panel se abrirÃ¡ automÃ¡ticamente al iniciar una terminal nueva.%b\n' "$OXGI_COLOR_GREEN" "$OXGI_COLOR_RESET"
    else
        printf '%bEl panel automÃ¡tico estÃ¡ desactivado.%b\n' "$OXGI_COLOR_RED" "$OXGI_COLOR_RESET"
    fi
    read -r -p "ENTER para volver al menÃº..."
}

while true; do
    ui_menu_start "PANEL DE ADMINISTRACION OXGI"
    ui_menu_section "CUENTAS SSH Y WEBSOCKET"
    ui_menu_item 1 "Usuarios SSH / WebSocket"
    ui_menu_section "SERVICIOS"
    ui_menu_item 2 "Banner"
    ui_menu_item 3 "Ajustes de servicios"
    ui_menu_section "ESTADO DEL SERVIDOR"
    ui_menu_item 4 "Estado de servicios"
    ui_menu_item 5 "Puertos activos"
    ui_menu_item 6 "Informacion del sistema"
    ui_menu_exit 7 "Reiniciar VPS"
    ui_menu_section "PREFERENCIAS"
    if auto_panel_enabled; then
        ui_menu_item 8 "Panel al abrir terminal: ${OXGI_COLOR_GREEN}ON${OXGI_COLOR_RESET}"
    else
        ui_menu_item 8 "Panel al abrir terminal: ${OXGI_COLOR_RED}OFF${OXGI_COLOR_RESET}"
    fi
    ui_menu_item 9 "Aplicar/ver optimizacion de red"
    ui_menu_item 10 "Actualizar OXGI y aplicar SSL/puertos"
    ui_menu_exit 0 "Salir"
    ui_menu_prompt "Selecciona una opcion"
    opt="$REPLY"
    case $opt in
        1) bash "$MODULE_DIR/users.sh" ;;
        2) bash "$MODULE_DIR/banner.sh" ;;
        3) bash "$MODULE_DIR/services.sh" ;;
        4) show_service_status ;;
        5) show_active_ports ;;
        6) echo "Uptime:"; uptime; echo; free -h; echo; df -h; read -r -p "ENTER..." ;;
        7)
            read -r -p "Â¿Confirmas que quieres reiniciar la VPS ahora? (s/n): " confirm
            case "$confirm" in
                s|S) reboot ;;
                *) echo "Reinicio cancelado."; read -r -p "ENTER..." ;;
            esac
            ;;
        8) toggle_auto_panel ;;
        9) bash "$MODULE_DIR/network.sh" ;;
        10) bash "$MODULE_DIR/updater.sh" ;;
        0) clear; exit 0 ;;
        *) echo -e "${RED}Opcion no valida.${NC}"; sleep 1 ;;
    esac
done
