#!/bin/bash
SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/menu-ui.sh"
while true; do
    ui_menu_start "ADMINISTRAR WEBSOCKET"
    ui_menu_section "ACCIONES DEL SERVICIO"
    ui_menu_item 1 "Reiniciar servicio"
    ui_menu_item 2 "Detener servicio"
    ui_menu_item 3 "Iniciar servicio"
    ui_menu_item 4 "Ver estado"
    ui_menu_item 5 "Ver registros recientes"
    ui_menu_exit 0 "Volver al menu anterior"
    ui_menu_prompt
    case $REPLY in
        1) systemctl restart ws-stunnel; echo "Done"; read -r -p "ENTER" ;;
        2) systemctl stop ws-stunnel; echo "Done"; read -r -p "ENTER" ;;
        3) systemctl start ws-stunnel; echo "Done"; read -r -p "ENTER" ;;
        4) systemctl status ws-stunnel --no-pager; read -r -p "ENTER" ;;
        5) journalctl -u ws-stunnel -n 30 --no-pager; read -r -p "ENTER" ;;
        0) exit 0 ;;
    esac
done
