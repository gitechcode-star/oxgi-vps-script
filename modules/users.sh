#!/bin/bash
RED='\033[0;31m'; GREEN='\033[0;32m'; YELLOW='\033[1;33m'; CYAN='\033[0;36m'; NC='\033[0m'
SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/menu-ui.sh"
DB="/etc/oxgi/ssh_users.db"
ONLINE_AUTH_LOG_LOADED=0
ONLINE_AUTH_LOG=""
mkdir -p /etc/oxgi
touch "$DB"
DOMAIN=$(cat /etc/oxgi/domain.conf 2>/dev/null || true)

show_connection_formats() {
    local user="$1" password="$2" ip address label
    ip=$(getent ahostsv4 "$DOMAIN" 2>/dev/null | awk 'NR == 1 {print $1}')

    echo ""
    echo "Formato HTTP Custom (Host:Puerto@Usuario:ContraseÃ±a):"
    for address in "$DOMAIN" "$ip"; do
        [[ -n "$address" ]] || continue
        [[ "$address" == "$DOMAIN" ]] && label="Dominio" || label="IP"
        printf '%s:22@%s:%s  (%s, OpenSSH)\n' "$address" "$user" "$password" "$label"
        printf '%s:80@%s:%s  (%s, SSH WebSocket)\n' "$address" "$user" "$password" "$label"
    printf '%s:443@%s:%s  (%s, SSH SSL WebSocket)\n' "$address" "$user" "$password" "$label"
    done
}

service_state() {
    if systemctl is-active --quiet "$1"; then
        printf 'ACTIVO'
    else
        printf 'INACTIVO'
    fi
}

websocket_state() {
    local backend="${1:-ws-stunnel}"
    if systemctl is-active --quiet nginx && systemctl is-active --quiet "$backend"; then
        printf 'ACTIVO'
    else
        printf 'INACTIVO'
    fi
}

show_created_user() {
    local user="$1" password="$2" expiry="$3" devices="$4"
    local ip
    ip=$(getent ahostsv4 "$DOMAIN" 2>/dev/null | awk 'NR == 1 {print $1}')

    ui_menu_start "USUARIO CREADO"
    printf 'Dominio: %s\n' "${DOMAIN:-No configurado}"
    printf 'IP: %s\n' "${ip:-No disponible}"
    printf 'Usuario: %s\n' "$user"
    printf 'Contrasena: %s\n' "$password"
    printf 'Vence: %s\n' "$expiry"
    printf 'Maximo configurado de conexiones/dispositivos: %s\n' "$devices"

    echo ""
    echo "Credenciales HTTP Custom (Host:Puerto@Usuario:Contrasena):"
    printf '%s:22@%s:%s (OpenSSH)\n' "${DOMAIN:-DOMINIO}" "$user" "$password"
    printf '%s:80@%s:%s (SSH WebSocket)\n' "${DOMAIN:-DOMINIO}" "$user" "$password"
    printf '%s:443@%s:%s (SSH SSL WebSocket)\n' "${DOMAIN:-DOMINIO}" "$user" "$password"
    echo "SNI/SSL para el puerto 443: ${DOMAIN:-DOMINIO} (debe coincidir con el certificado)"
    echo "Payload HTTP Custom recomendado (puerto 80 o SSL 443):"
    printf 'PUT /HTTP/1.1[crlf]Host: %s[crlf][crlf]\n' "${DOMAIN:-DOMINIO}"
    echo "Payload WebSocket OpenSSH (puerto 80 o SSL 443):"
    printf 'GET /HTTP/1.1[crlf]Host: %s[crlf]Connection: Upgrade[crlf]Upgrade: websocket[crlf][crlf]\n' "${DOMAIN:-DOMINIO}"
    echo "En SSL WebSocket usa SNI/SSL con el dominio del certificado."
    echo "UDPGW para clientes compatibles: ${DOMAIN:-DOMINIO}, puerto 7100, 7200 o 7300."
    if [[ -n "$ip" && "$ip" != "$DOMAIN" ]]; then
        printf '%s:22@%s:%s (OpenSSH, IP)\n' "$ip" "$user" "$password"
        printf '%s:80@%s:%s (SSH WebSocket, IP)\n' "$ip" "$user" "$password"
        printf '%s:443@%s:%s (SSH SSL WebSocket, IP)\n' "$ip" "$user" "$password"
    fi

    echo ""
    echo "Servicios y puertos:"
    printf 'OpenSSH                 22/tcp       %s\n' "$(service_state ssh)"
    printf 'SSH WebSocket OpenSSH   80/tcp       %s\n' "$(websocket_state ws-stunnel)"
    printf 'SSH SSL WebSocket       443/tcp      %s\n' "$(websocket_state ws-stunnel)"
    printf 'Nginx                   81/tcp       %s\n' "$(service_state nginx)"
    local badvpn_state=ACTIVO badvpn_port
    for badvpn_port in 7100 7200 7300; do
        if ! systemctl is-active --quiet "badvpn-${badvpn_port}"; then
            badvpn_state="INACTIVO (${badvpn_port})"
        fi
    done
    printf 'BadVPN UDPGW           7100,7200,7300/tcp %s\n' "$badvpn_state"
}

read_user_record() {
    local target="$1" name created rest
    while IFS= read -r line; do
        IFS=: read -r name created rest <<< "$line"
        [[ "$name" == "$target" ]] || continue
        USER_CREATED="$created"
        USER_EXPIRY="${rest%:*}"
        USER_DEVICES="${rest##*:}"
        [[ -n "$USER_EXPIRY" && "$USER_DEVICES" =~ ^[0-9]+$ ]] && return 0
    done < "$DB"
    return 1
}

save_user_record() {
    local target="$1" expiry="$2" devices="$3" temp="${DB}.tmp.$$"
    local name created rest found=0
    while IFS= read -r line; do
        IFS=: read -r name created rest <<< "$line"
        if [[ "$name" == "$target" ]]; then
            printf '%s:%s:%s:%s\n' "$name" "$created" "$expiry" "$devices"
            found=1
        else
            printf '%s\n' "$line"
        fi
    done < "$DB" > "$temp"
    if [[ "$found" -ne 1 ]]; then
        rm -f "$temp"
        return 1
    fi
    chmod 600 "$temp"
    mv "$temp" "$DB"
}

ask_duration() {
    local days
    read -r -p "Dias de vigencia: " days
    if [[ ! "$days" =~ ^[1-9][0-9]*$ ]]; then
        echo -e "${RED}Ingresa una cantidad de dias mayor que cero.${NC}"
        return 1
    fi
    DURATION_SECONDS=$((days * 86400))
}
create_user() {
    ui_menu_start "CREAR USUARIO SSH"
    local user password devices expiry exp_day
    read -r -p "Usuario: " user
    if [[ ! "$user" =~ ^[a-zA-Z0-9_]{3,32}$ ]]; then
        echo -e "${RED}Usa de 3 a 32 letras, nÃºmeros o guiones bajos.${NC}"
        read -r -p "ENTER para continuar..."
        return
    fi
    if id "$user" >/dev/null 2>&1; then
        echo -e "${RED}Ese usuario ya existe.${NC}"
        read -r -p "ENTER para continuar..."
        return
    fi
    read -r -p "ContraseÃ±a (visible; vacÃ­a para generar una): " password
    [[ -z "$password" ]] && password=$(openssl rand -base64 12 | tr -dc 'a-zA-Z0-9' | head -c 12)
    ask_duration || { read -r -p "ENTER para continuar..."; return; }
    read -r -p "MÃ¡ximo de dispositivos: " devices
    if [[ ! "$devices" =~ ^[1-9][0-9]*$ ]]; then
        echo -e "${RED}Ingresa un lÃ­mite mayor que cero.${NC}"
        read -r -p "ENTER para continuar..."
        return
    fi

    expiry=$(date -d "+${DURATION_SECONDS} seconds" +%Y-%m-%d) || return
    exp_day="$expiry"
    if ! useradd -m -e "$exp_day" -s /bin/bash "$user"; then
        echo -e "${RED}No se pudo crear la cuenta.${NC}"
        read -r -p "ENTER para continuar..."
        return
    fi
    if ! printf '%s:%s\n' "$user" "$password" | chpasswd; then
        userdel -r "$user" >/dev/null 2>&1
        echo -e "${RED}No se pudo asignar la contraseÃ±a; se cancelÃ³ la cuenta.${NC}"
        read -r -p "ENTER para continuar..."
        return
    fi
    printf '%s:%s:%s:%s\n' "$user" "$(date +%s)" "$expiry" "$devices" >> "$DB"
    chmod 600 "$DB"
    echo -e "\n${GREEN}Usuario creado.${NC}"
    show_created_user "$user" "$password" "$expiry" "$devices"
    read -r -p "ENTER para continuar..."
}

renew_user() {
    ui_menu_start "RENOVAR USUARIO SSH"
    local user now base expiry exp_day
    read -r -p "Usuario: " user
    if ! read_user_record "$user" || ! id "$user" >/dev/null 2>&1; then
        echo -e "${RED}No encuentro una cuenta SSH administrada con ese nombre.${NC}"
        read -r -p "ENTER para continuar..."
        return
    fi
    ask_duration || { read -r -p "ENTER para continuar..."; return; }
    now=$(date +%s)
    base=$(date -d "$USER_EXPIRY" +%s 2>/dev/null || echo 0)
    (( base < now )) && base="$now"
    expiry=$(date -d "@$((base + DURATION_SECONDS))" +%Y-%m-%d) || return
    exp_day="$expiry"
    if ! chage -E "$exp_day" "$user"; then
        echo -e "${RED}No se pudo actualizar la expiraciÃ³n de la cuenta.${NC}"
    elif save_user_record "$user" "$expiry" "$USER_DEVICES"; then
        echo -e "${GREEN}Cuenta renovada hasta $expiry.${NC}"
    else
        echo -e "${RED}La cuenta se renovÃ³, pero no se pudo guardar el registro.${NC}"
    fi
    read -r -p "ENTER para continuar..."
}

online_sessions() {
    ps -eo user=,args= | awk -v target="$1" '$1 == target && $0 ~ /sshd: .*@/ { count++ } END { print count + 0 }'
}

online_ips() {
    local target="$1" remote map_file backend_port map_user
    local -A connected_ips=()
    while IFS= read -r remote; do
        [[ -n "$remote" && "$remote" != "127.0.0.1" && "$remote" != "::1" ]] && connected_ips["$remote"]=1
    done < <(who -u | awk -v target="$target" '$1 == target {remote=$NF; if (remote ~ /^\(.*\)$/) {sub(/^\(/,"",remote); sub(/\)$/,"",remote); if (remote != ":0" && remote != ":1") print remote}}')

    if [[ "$ONLINE_AUTH_LOG_LOADED" != 1 ]]; then
        ONLINE_AUTH_LOG=$(journalctl -u ssh -o cat --no-pager -n 5000 2>/dev/null || true)
        ONLINE_AUTH_LOG_LOADED=1
    fi
    for map_file in /run/oxgi/ws-sessions/*; do
        [[ -f "$map_file" ]] || continue
        backend_port="${map_file##*/}"
        map_user=$(awk -v port="$backend_port" '
            $1 == "Accepted" {
                for (i=1; i<NF; i++) {
                    if ($i == "port" && $(i+1) == port) accepted=$4
                }
            }
            END {print accepted}
        ' <<< "$ONLINE_AUTH_LOG")
        [[ "$map_user" == "$target" ]] || continue
        IFS= read -r remote < "$map_file" || true
        [[ -n "$remote" ]] && connected_ips["$remote"]=1
    done
    ONLINE_IP_COUNT=${#connected_ips[@]}
    if (( ONLINE_IP_COUNT > 0 )); then
        ONLINE_IPS=$(printf '%s\n' "${!connected_ips[@]}" | sort -V | paste -sd ', ' -)
    else
        ONLINE_IPS="-"
    fi
}

administer_user() {
    ui_menu_start "ADMINISTRAR USUARIO SSH"
    ui_menu_section "SEGURIDAD Y ACCESO"
    local user status choice password devices
    read -r -p "Usuario: " user
    if ! read_user_record "$user" || ! id "$user" >/dev/null 2>&1; then
        echo -e "${RED}No encuentro una cuenta SSH administrada con ese nombre.${NC}"
        read -r -p "ENTER para continuar..."
        return
    fi
    status=$(passwd -S "$user" 2>/dev/null | awk '{print $2}')
    printf '\nUsuario: %s\nExpira: %s\nMÃ¡ximo de dispositivos: %s\nEstado: %s\nSesiones SSH: %s\n\n' \
        "$user" "$USER_EXPIRY" "$USER_DEVICES" "$([[ "$status" == "L" ]] && echo bloqueado || echo activo)" "$(online_sessions "$user")"
    ui_menu_item 1 "Cambiar contraseÃ±a"
    ui_menu_item 2 "Cambiar mÃ¡ximo de dispositivos"
    ui_menu_item 3 "Bloquear cuenta"
    ui_menu_item 4 "Desbloquear cuenta"
    ui_menu_exit 0 "Volver"
    ui_menu_prompt "OpciÃ³n"
    choice="$REPLY"
    case "$choice" in
        1)
            read -r -p "Nueva contraseÃ±a (visible; vacÃ­a para generar): " password
            [[ -z "$password" ]] && password=$(openssl rand -base64 12 | tr -dc 'a-zA-Z0-9' | head -c 12)
            if printf '%s:%s\n' "$user" "$password" | chpasswd; then
                echo -e "${GREEN}ContraseÃ±a actualizada: $password${NC}"
            else
                echo -e "${RED}No se pudo cambiar la contraseÃ±a.${NC}"
            fi
            read -r -p "ENTER para continuar..."
            ;;
        2)
            read -r -p "Nuevo mÃ¡ximo de dispositivos: " devices
            if [[ "$devices" =~ ^[1-9][0-9]*$ ]] && save_user_record "$user" "$USER_EXPIRY" "$devices"; then
                echo -e "${GREEN}LÃ­mite actualizado.${NC}"
            else
                echo -e "${RED}No se pudo actualizar el lÃ­mite.${NC}"
            fi
            read -r -p "ENTER para continuar..."
            ;;
        3)
            passwd -l "$user" && echo -e "${GREEN}Cuenta bloqueada.${NC}"
            read -r -p "ENTER para continuar..."
            ;;
        4)
            passwd -u "$user" && echo -e "${GREEN}Cuenta desbloqueada.${NC}"
            read -r -p "ENTER para continuar..."
            ;;
        0) ;;
        *) echo -e "${RED}OpciÃ³n no vÃ¡lida.${NC}"; sleep 1 ;;
    esac
}

delete_user() {
    ui_menu_start "ELIMINAR USUARIO SSH"
    local user confirm
    read -r -p "Usuario: " user
    if ! read_user_record "$user"; then
        echo -e "${RED}No encuentro una cuenta SSH administrada con ese nombre.${NC}"
        read -r -p "ENTER para continuar..."
        return
    fi
    read -r -p "Â¿Eliminar $user y su directorio personal? [s/N]: " confirm
    if [[ "$confirm" =~ ^[sS]$ ]]; then
        if id "$user" >/dev/null 2>&1 && ! userdel -r "$user" >/dev/null 2>&1; then
            echo -e "${RED}No se pudo eliminar la cuenta. El registro se conservÃ³.${NC}"
            read -r -p "ENTER para continuar..."
            return
        fi
        sed -i "/^${user}:/d" "$DB"
        echo -e "${GREEN}Usuario eliminado.${NC}"
    else
        echo "OperaciÃ³n cancelada."
    fi
    read -r -p "ENTER para continuar..."
}

list_users() {
    ui_menu_start "USUARIOS SSH"
    ONLINE_AUTH_LOG_LOADED=0
    ONLINE_AUTH_LOG=""
    if [[ ! -s "$DB" ]]; then
        echo "No hay usuarios registrados."
        read -r -p "ENTER para continuar..."
        return
    fi
    printf '%-24s : %-12s : %s\n' "USUARIO" "ESTADO" "IPS CONECTADAS"
    while IFS= read -r line; do
        IFS=: read -r user created rest <<< "$line"
        [[ -n "$user" ]] || continue
        expiry="${rest%:*}"
        expiry_ts=$(date -d "$expiry" +%s 2>/dev/null || echo 0)
        state="ACTIVO"
        (( expiry_ts < $(date +%s) )) && state="EXPIRADO"
        id "$user" >/dev/null 2>&1 || state="NO EXISTE"
        online_ips "$user"
        printf '%-24s : %-12s : %s (%s)\n' "$user" "$state" "$ONLINE_IP_COUNT" "$ONLINE_IPS"
    done < "$DB"
    read -r -p "ENTER para continuar..."
}

show_online_users() {
    ui_menu_start "USUARIOS SSH ONLINE"
    local count=0 user created rest expiry devices sessions
    printf '%-18s %-12s %-22s\n' "USUARIO" "SESIONES" "EXPIRA"
    while IFS= read -r line; do
        IFS=: read -r user created rest <<< "$line"
        [[ -n "$user" ]] || continue
        expiry="${rest%:*}"
        devices="${rest##*:}"
        sessions=$(online_sessions "$user")
        if (( sessions > 0 )); then
            printf '%-18s %-12s %-22s\n' "$user" "$sessions" "$expiry"
            ((count += 1))
        fi
    done < "$DB"
    (( count > 0 )) || echo "No hay usuarios SSH conectados."
    read -r -p "ENTER para continuar..."
}

while true; do
    ui_menu_start "USUARIOS SSH Y WEBSOCKET"
    ui_menu_section "GESTION DE CUENTAS"
    ui_menu_item 1 "Crear usuario SSH"
    ui_menu_item 2 "Renovar usuario"
    ui_menu_item 3 "Administrar usuario"
    ui_menu_item 4 "Eliminar usuario"
    ui_menu_item 5 "Listar usuarios"
    ui_menu_item 6 "Ver usuarios online"
    ui_menu_exit 0 "Regresar al menÃº principal"
    ui_menu_prompt "Selecciona una opcion"
    case "$REPLY" in
        1) create_user ;;
        2) renew_user ;;
        3) administer_user ;;
        4) delete_user ;;
        5) list_users ;;
        6) show_online_users ;;
        0) exit 0 ;;
        *) echo -e "${RED}OpciÃ³n no vÃ¡lida.${NC}"; sleep 1 ;;
    esac
done
