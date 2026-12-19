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
        6) systemctl status nginx ws-stunnel dropbear stunnel4 xray --no-pager -l; read -r -p "ENTER..." ;;
        7) netstat -tlnp | grep -E ':(22|80|109|143|443|447|777|7100|7200|7300|2090|81)'; read -r -p "ENTER..." ;;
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
