#!/bin/bash
SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/menu-ui.sh"
# ==========================================
# Header Display Module
# ==========================================

show_header() {
    CONFIG="/etc/oxgi/config.conf"
    VERSION_FILE="/etc/oxgi/version.conf"
    
    [ -f "$CONFIG" ] && source "$CONFIG"
    [ -f "$VERSION_FILE" ] && source "$VERSION_FILE"
    
    clear
    echo "══════════════════════════════════════════════════════════════"
    echo " $APP_NAME - Versión : $VERSION - ($AUTHOR)"
    echo "══════════════════════════════════════════════════════════════"
    echo
}

show_menu_header() {
    echo "══════════════════════════════════════════════════════════════"
    echo
}
