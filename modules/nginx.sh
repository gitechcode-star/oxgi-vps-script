#!/bin/bash
RED='\033[0;31m'; GREEN='\033[0;32m'; NC='\033[0m'
SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/menu-ui.sh"
while true; do
    ui_menu_start "NGINX MANAGER"
    ui_menu_item 1 "Restart"
    ui_menu_item 2 "Stop"
    ui_menu_item 3 "Start"
    ui_menu_item 4 "Status"
    ui_menu_item 5 "Test configuration"
    ui_menu_exit 0 "Back"
    ui_menu_prompt
    case $REPLY in
        1) systemctl restart nginx; echo "Done"; read -r -p "ENTER" ;;
        2) systemctl stop nginx; echo "Done"; read -r -p "ENTER" ;;
        3) systemctl start nginx; echo "Done"; read -r -p "ENTER" ;;
        4) systemctl status nginx --no-pager; read -r -p "ENTER" ;;
        5) nginx -t; read -r -p "ENTER" ;;
        0) exit 0 ;;
    esac
done
