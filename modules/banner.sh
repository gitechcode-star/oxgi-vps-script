#!/bin/bash
SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/menu-ui.sh"
SSH_CONFIG="/etc/ssh/sshd_config.d/00-oxgi.conf"
SSH_BANNER_FILE="/etc/oxgi/ssh_banner.txt"
STATE_FILE="/etc/oxgi/banner_enabled.conf"

banner_enabled() {
    [[ "$(cat "$STATE_FILE" 2>/dev/null)" == "on" ]]
}

set_banner_state() {
    local state="$1" backup_config setting temp
    backup_config=$(mktemp) || return 1
    temp=$(mktemp /etc/oxgi/banner_enabled.conf.XXXXXX) || { rm -f "$backup_config"; return 1; }
    cp "$SSH_CONFIG" "$backup_config" || { rm -f "$backup_config" "$temp"; return 1; }
    setting="none"
    [[ "$state" == "on" ]] && setting="$SSH_BANNER_FILE"
    sed -i '/^[[:space:]]*Banner[[:space:]]/d' "$SSH_CONFIG"
    printf '\nBanner %s\n' "$setting" >> "$SSH_CONFIG"
    if ! sshd -t; then
        cp "$backup_config" "$SSH_CONFIG"
        rm -f "$backup_config" "$temp"
        echo "OpenSSH rechazó la configuración; se restauró la anterior."
        return 1
    fi
    if ! systemctl reload ssh; then
        cp "$backup_config" "$SSH_CONFIG"
        systemctl reload ssh >/dev/null 2>&1 || true
        rm -f "$backup_config" "$temp"
        echo "No se pudo recargar OpenSSH; se restauró la configuración anterior."
        return 1
    fi
    printf '%s\n' "$state" > "$temp"
    chmod 644 "$temp"
    mv "$temp" "$STATE_FILE"
    rm -f "$backup_config"
}

edit_banner() {
    local title subtitle backup
    ui_menu_start "EDITAR BANNER SSH"
    printf 'Banner actual:\n'
    cat "$SSH_BANNER_FILE" 2>/dev/null || true
    read -r -p "Texto principal [OXGI]: " title
    read -r -p "Subtitulo [SERVICIOS - CONEXION]: " subtitle
    [[ -n "$title" ]] || title="OXGI"
    [[ -n "$subtitle" ]] || subtitle="SERVICIOS - CONEXION"
    backup=$(mktemp) || return 1
    [[ -f "$SSH_BANNER_FILE" ]] && cp "$SSH_BANNER_FILE" "$backup"
    if ! printf '%s\n%s\n' "$title" "$subtitle" > "$SSH_BANNER_FILE"; then
        [[ -f "$backup" ]] && cp "$backup" "$SSH_BANNER_FILE"
        rm -f "$backup"
        return 1
    fi
    if banner_enabled && ! systemctl reload ssh; then
        [[ -f "$backup" ]] && cp "$backup" "$SSH_BANNER_FILE"
        systemctl reload ssh >/dev/null 2>&1 || true
        rm -f "$backup"
        echo "No se pudo recargar OpenSSH para aplicar el banner."
    else
        rm -f "$backup"
        echo "Banner actualizado."
    fi
    read -r -p "ENTER para volver..."
}

while true; do
    ui_menu_start "ADMINISTRAR BANNER"
    ui_menu_section "VISTA PREVIA"
    cat "$SSH_BANNER_FILE" 2>/dev/null || printf 'OXGI\nSERVICIOS - CONEXION\n'
    ui_menu_section "ESTADO"
    if banner_enabled; then
        ui_menu_item 1 "Banner SSH: ${OXGI_COLOR_GREEN}ON${OXGI_COLOR_RESET}"
        ui_menu_item 2 "Desactivar banner"
    else
        ui_menu_item 1 "Activar banner"
        ui_menu_item 2 "Banner SSH: ${OXGI_COLOR_RED}OFF${OXGI_COLOR_RESET}"
    fi
    ui_menu_item 3 "Cambiar texto del banner"
    ui_menu_exit 0 "Volver"
    ui_menu_prompt
    case "$REPLY" in
        1) set_banner_state on; read -r -p "ENTER para continuar..." ;;
        2) set_banner_state off; read -r -p "ENTER para continuar..." ;;
        3) edit_banner ;;
        0) break ;;
    esac
done
