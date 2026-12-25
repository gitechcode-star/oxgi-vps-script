#!/bin/bash
SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/menu-ui.sh"

while true; do
    ui_menu_start "AJUSTES DE SERVICIOS"
    ui_menu_section "SERVICIOS"
    ui_menu_item 1 "Administrar Nginx"
    ui_menu_item 2 "Administrar WebSocket"
    ui_menu_item 3 "Reiniciar todos los servicios"
    ui_menu_exit 0 "Volver"
    ui_menu_prompt
    case "$REPLY" in
        1) bash "$SCRIPT_DIR/nginx.sh" ;;
        2) bash "$SCRIPT_DIR/websocket.sh" ;;
        3)
            systemctl restart ssh nginx ws-stunnel badvpn-7100 badvpn-7200 badvpn-7300 fail2ban
            echo "Servicios reiniciados."
            read -r -p "ENTER para continuar..."
            ;;
        0) break ;;
    esac
done
