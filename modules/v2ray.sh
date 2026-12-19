#!/bin/bash
RED='\033[0;31m'; GREEN='\033[0;32m'; YELLOW='\033[1;33m'; CYAN='\033[0;36m'; NC='\033[0m'
SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/menu-ui.sh"
DOMAIN=$(cat /etc/oxgi/domain.conf)
UUID=$(cat /etc/oxgi/xray_uuid)
DB="/etc/oxgi/v2ray.db"
mkdir -p /etc/oxgi && touch "$DB"

add_vmess() {
    ui_menu_start "VMESS"
    read -p "Nombre: " name; [[ -z "$name" ]] && return
    read -p "Días: " days; [[ ! "$days" =~ ^[0-9]+$ ]] && return
    exp=$(date -d "+$days days" +"%Y-%m-%d")
    echo "${name}:${UUID}:vmess:${exp}" >> "$DB"
    echo -e "\n${GREEN}$name${NC} - Exp: $exp"
    echo "vmess://$(echo '{"v":"2","ps":"'$name'","add":"'$DOMAIN'","port":"443","id":"'$UUID'","net":"ws","path":"/vmess","tls":"tls"}' | base64 -w0)"
    read -p "ENTER"
}

add_vless() {
    ui_menu_start "VLESS"
    read -p "Nombre: " name; [[ -z "$name" ]] && return
    read -p "Días: " days; [[ ! "$days" =~ ^[0-9]+$ ]] && return
    exp=$(date -d "+$days days" +"%Y-%m-%d")
    echo "${name}:${UUID}:vless:${exp}" >> "$DB"
    echo -e "\n${GREEN}$name${NC} - Exp: $exp"
    echo "vless://${UUID}@${DOMAIN}:443?encryption=none&security=tls&type=ws&path=/vless#${name}"
    read -p "ENTER"
}

add_trojan() {
    ui_menu_start "TROJAN"
    read -p "Nombre: " name; [[ -z "$name" ]] && return
    read -p "Días: " days; [[ ! "$days" =~ ^[0-9]+$ ]] && return
    exp=$(date -d "+$days days" +"%Y-%m-%d")
    echo "${name}:${UUID}:trojan:${exp}" >> "$DB"
    echo -e "\n${GREEN}$name${NC} - Exp: $exp"
    echo "trojan://${UUID}@${DOMAIN}:443?security=tls&type=ws&path=/trojan#${name}"
    read -p "ENTER"
}

add_ss() {
    ui_menu_start "SHADOWSOCKS"
    read -r -p "Nombre: " name
    [[ -z "$name" ]] && return
    read -r -p "DÃ­as: " days
    [[ ! "$days" =~ ^[0-9]+$ ]] && return
    exp=$(date -d "+$days days" +"%Y-%m-%d")
    echo "${name}:${UUID}:shadowsocks:${exp}" >> "$DB"
    SS_PASS=$(printf 'aes-256-gcm:%s' "$UUID" | base64 -w0)
    echo -e "\n${GREEN}$name${NC} - Exp: $exp"
    echo "ss://${SS_PASS}@${DOMAIN}:443#${name}"
    read -r -p "ENTER"
}

lista() {
    ui_menu_start "V2RAY USERS"
    [[ ! -s "$DB" ]] && { echo "Sin usuarios"; read -p "ENTER"; return; }
    printf "%-15s %-10s %-20s\n" "USER" "TYPE" "EXPIRA"
    while IFS=':' read -r n u t e; do printf "%-15s %-10s %-20s\n" "$n" "$t" "$e"; done < "$DB"
    read -p "ENTER"
}

while true; do
    ui_menu_start "ADMINISTRAR V2RAY / XRAY"
    ui_menu_section "CREAR CONFIGURACIONES"
    ui_menu_item 1 "Crear VMESS"
    ui_menu_item 2 "Crear VLESS"
    ui_menu_item 3 "Crear TROJAN"
    ui_menu_item 4 "Crear Shadowsocks"
    ui_menu_section "CUENTAS"
    ui_menu_item 5 "Lista de usuarios"
    ui_menu_exit 0 "Back"
    ui_menu_prompt
    o="$REPLY"
    case $o in 1) add_vmess;; 2) add_vless;; 3) add_trojan;; 4) add_ss;; 5) lista;; 0) exit 0;; esac
done
