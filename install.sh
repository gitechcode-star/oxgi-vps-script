#!/bin/bash
if [[ $EUID -ne 0 ]]; then echo "Ejecuta como root"; exit 1; fi
wait_for_tcp_service() {
    local unit="$1" endpoint="$2" attempt
    for attempt in {1..20}; do
        if systemctl is-active --quiet "$unit" && \
           ss -H -ltn 2>/dev/null | awk -v address="$endpoint" '$4 == address {found=1} END {exit !found}'; then
            return 0
        fi
        sleep 0.25
    done
    return 1
}
UPDATE_MODE=0
if [[ "${1:-}" == "--update" ]]; then
    UPDATE_MODE=1
    if [[ ! -s /etc/oxgi/domain.conf ]]; then
        echo "No se encontro el dominio guardado de OXGI. Ejecuta una instalacion normal primero."
        exit 1
    fi
fi
export DEBIAN_FRONTEND=noninteractive
SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
OXGI_LOGO="OXGI - VPS"
OXGI_LOGO_LINE_1='  ___   __    __    ____     ___       ___   ___   ____   _______'
OXGI_LOGO_LINE_2=' / _ \  \  \/  /  / ___|   |   |      \ \  /  /  |  _ \  |  ___|'
OXGI_LOGO_LINE_3='| | | |  \    /   |  |  _    | |   ___  \  V  /   | |_) | |___ \'
OXGI_LOGO_LINE_4='| |_| |  /    \   |  |_| |   | |  |___|  \   /    |  __/   ___) |'
OXGI_LOGO_LINE_5=' \___/  /_ /\__\   \_____|  |___|          V      |_|     |____/'
OXGI_COLOR_RESET=$'\033[0m'
OXGI_COLOR_BOLD=$'\033[1m'
OXGI_COLOR_LINE=$'\033[38;5;63m'
OXGI_COLOR_BRAND_BG=$'\033[41m'
OXGI_COLOR_BRAND_FG=$'\033[97m'
OXGI_COLOR_GREEN=$'\033[38;5;46m'
OXGI_COLOR_RED=$'\033[38;5;196m'
OXGI_COLOR_YELLOW=$'\033[38;5;226m'
OXGI_COLOR_CYAN=$'\033[38;5;51m'
OXGI_COLOR_BLUE=$'\033[38;5;63m'
OXGI_COLOR_WHITE=$'\033[38;5;255m'

ui_logo() {
    printf '%b%s%b\n' "$OXGI_COLOR_LINE" "$OXGI_LOGO_LINE_1" "$OXGI_COLOR_RESET"
    printf '%b%s%b\n' "$OXGI_COLOR_LINE" "$OXGI_LOGO_LINE_2" "$OXGI_COLOR_RESET"
    printf '%b%s%b\n' "$OXGI_COLOR_LINE" "$OXGI_LOGO_LINE_3" "$OXGI_COLOR_RESET"
    printf '%b%s%b\n' "$OXGI_COLOR_LINE" "$OXGI_LOGO_LINE_4" "$OXGI_COLOR_RESET"
    printf '%b%s%b\n' "$OXGI_COLOR_LINE" "$OXGI_LOGO_LINE_5" "$OXGI_COLOR_RESET"
    printf '%b%b %s %b\n\n' "$OXGI_COLOR_BRAND_BG" "$OXGI_COLOR_BRAND_FG$OXGI_COLOR_BOLD" "$OXGI_LOGO" "$OXGI_COLOR_RESET"
}

clear() { command clear; ui_logo; }

ui_menu_start() {
    trap 'printf "\nInterrupciÃƒÂ³n cancelada; regreso al menÃƒÂº.\n"; REPLY=""' INT
    local title="$1" width=52 title_length=${#1}
    local left=$(( (width - title_length) / 2 ))
    local right=$(( width - title_length - left ))
    clear
    local rule
    rule=$(printf '%*s' "$width" '' | tr ' ' '-')
    printf '%b+%s+%b\n' "$OXGI_COLOR_CYAN" "$rule" "$OXGI_COLOR_RESET"
    printf '%b|%*s%b%s%b%*s|%b\n' "$OXGI_COLOR_CYAN" "$left" '' "$OXGI_COLOR_BRAND_BG$OXGI_COLOR_BRAND_FG$OXGI_COLOR_BOLD" "$title" "$OXGI_COLOR_RESET$OXGI_COLOR_CYAN" "$right" '' "$OXGI_COLOR_RESET"
    printf '%b+%s+%b\n\n' "$OXGI_COLOR_CYAN" "$rule" "$OXGI_COLOR_RESET"
}

ui_menu_section() { printf '\n%b  %s%b\n' "\033[38;5;46m\033[1m" "$1" "$OXGI_COLOR_RESET"; }
ui_menu_item() { printf '  %b[%02d]%b  \033[38;5;63mâ€¢%b  %s\n' "$OXGI_COLOR_CYAN$OXGI_COLOR_BOLD" "$1" "$OXGI_COLOR_RESET" "$OXGI_COLOR_RESET" "$2"; }
ui_menu_exit() { printf '\n  %b[%02d]%b  %s\n' "$OXGI_COLOR_RED$OXGI_COLOR_BOLD" "$1" "$OXGI_COLOR_RESET" "$2"; }
ui_menu_prompt() { printf '\n%b%s â€º%b ' "$OXGI_COLOR_YELLOW$OXGI_COLOR_BOLD" "${1:-Selecciona una opcion}" "$OXGI_COLOR_RESET"; read -r REPLY; }

RED='\033[0;31m'; GREEN='\033[0;32m'; YELLOW='\033[1;33m'; CYAN='\033[0;36m'; NC='\033[0m'

clear
printf '%b+------------------------------------------+%b\n' "$CYAN" "$NC"
printf '%b|        %bOXGI VPS INSTALLER%b               |%b\n' "$CYAN" "$GREEN" "$CYAN" "$NC"
printf '%b+------------------------------------------+%b\n' "$CYAN" "$NC"

# Supported base systems: requested Ubuntu releases and existing Debian support.
if [[ ! -r /etc/os-release ]]; then
    echo -e "${RED}[ERROR] No se pudo identificar el sistema operativo.${NC}"
    exit 1
fi
. /etc/os-release
if [[ "${ID:-}" == "ubuntu" ]]; then
    case "${VERSION_ID:-}" in
        20.04|22.04|24.04|26.04) ;;
        *)
            echo -e "${RED}[ERROR] Ubuntu ${VERSION_ID:-desconocido} no estÃƒÂ¡ soportado. Usa Ubuntu 20.04, 22.04, 24.04 o 26.04.${NC}"
            exit 1
            ;;
    esac
elif [[ "${ID:-}" != "debian" ]]; then
    echo -e "${RED}[ERROR] Sistema no soportado: ${PRETTY_NAME:-desconocido}. Usa Ubuntu 20.04, 22.04, 24.04, 26.04 o Debian.${NC}"
    exit 1
fi

get_vps_ipv4() {
    local address=""
    if command -v curl >/dev/null 2>&1; then
        address=$(curl -4fsS --connect-timeout 5 --max-time 12 https://api.ipify.org 2>/dev/null)
        [[ "$address" =~ ^([0-9]{1,3}\.){3}[0-9]{1,3}$ ]] || address=$(curl -4fsS --connect-timeout 5 --max-time 12 https://ipv4.icanhazip.com 2>/dev/null)
    fi
    if [[ ! "$address" =~ ^([0-9]{1,3}\.){3}[0-9]{1,3}$ ]] && command -v wget >/dev/null 2>&1; then
        address=$(wget -4qO- --timeout=12 https://api.ipify.org 2>/dev/null)
    fi
    if [[ ! "$address" =~ ^([0-9]{1,3}\.){3}[0-9]{1,3}$ ]] && command -v python3 >/dev/null 2>&1; then
        address=$(python3 -c 'import urllib.request; print(urllib.request.urlopen("https://api.ipify.org", timeout=12).read().decode().strip())' 2>/dev/null)
    fi
    [[ "$address" =~ ^([0-9]{1,3}\.){3}[0-9]{1,3}$ ]] || return 1
    printf '%s' "$address"
}

check_for_update() {
    ui_menu_start "UPDATE CHECK"
    local current_version="unknown" latest_version=""
    if [[ -f "$SCRIPT_DIR/version.conf" ]]; then
        current_version=$(sed -n 's/^SCRIPT_VERSION="\([^"]*\)"/\1/p' "$SCRIPT_DIR/version.conf" | head -n 1)
    fi
    if command -v curl >/dev/null 2>&1; then
        latest_version=$(curl -fsSL --connect-timeout 5 --max-time 15 "https://raw.githubusercontent.com/gitechcode-star/oxgi-vps-script/main/version.conf" 2>/dev/null | sed -n 's/^SCRIPT_VERSION="\([^"]*\)"/\1/p' | head -n 1)
    elif command -v wget >/dev/null 2>&1; then
        latest_version=$(wget -qO- --timeout=15 "https://raw.githubusercontent.com/gitechcode-star/oxgi-vps-script/main/version.conf" 2>/dev/null | sed -n 's/^SCRIPT_VERSION="\([^"]*\)"/\1/p' | head -n 1)
    fi
    if [[ -z "$latest_version" ]]; then
        echo -e "${RED}[ERROR] No pude consultar la version remota.${NC}"
    elif [[ "$current_version" == "$latest_version" ]]; then
        echo -e "${GREEN}La versiÃƒÂ³n $current_version ya es la mÃƒÂ¡s reciente.${NC}"
    else
        echo -e "VersiÃƒÂ³n de este instalador: ${YELLOW}${current_version}${NC}"
        echo -e "VersiÃƒÂ³n publicada: ${GREEN}${latest_version}${NC}"
        echo "Hay una versiÃƒÂ³n distinta en GitHub. Descarga el repositorio actualizado antes de instalar."
    fi
    read -r -p "Presiona ENTER para volver..."
}

if [[ "$UPDATE_MODE" -eq 0 ]]; then
while true; do
    ui_menu_start "OXGI VPS INSTALLER"
    ui_menu_section "INSTALACION"
    ui_menu_item 1 "Instalar OXGI en este servidor"
    ui_menu_item 2 "Verificar actualizaciÃƒÂ³n"
    ui_menu_exit 3 "Cancelar instalaciÃƒÂ³n"
    ui_menu_prompt "Selecciona una opcion"
    case "$REPLY" in
        1) break ;;
        2) check_for_update ;;
        3) exit 0 ;;
        *) echo -e "${RED}OpciÃƒÂ³n no vÃƒÂ¡lida.${NC}"; sleep 1 ;;
    esac
done
fi

VPS_IPV4=$(get_vps_ipv4) || {
    echo -e "${RED}[ERROR] No pude determinar la IPv4 pÃƒÂºblica de esta VPS. Revisa su conexiÃƒÂ³n a Internet e intÃƒÂ©ntalo de nuevo.${NC}"
    exit 1
}

if [[ "$UPDATE_MODE" -eq 1 ]]; then
    DOMAIN=$(tr -d '\r\n' < /etc/oxgi/domain.conf)
    DOMAIN_IPV4=$(getent ahostsv4 "$DOMAIN" 2>/dev/null | awk '{print $1}' | sort -u)
    DOMAIN_IPV6=$(getent ahostsv6 "$DOMAIN" 2>/dev/null | awk '$1 !~ /^::ffff:/ {print $1}' | sort -u)
    if [[ "$DOMAIN_IPV4" != "$VPS_IPV4" || -n "$DOMAIN_IPV6" ]]; then
        echo -e "${RED}[ERROR] El dominio guardado ya no apunta exclusivamente a la IPv4 de esta VPS.${NC}"
        exit 1
    fi
    echo -e "${GREEN}[INFO] Reutilizando el dominio guardado: ${DOMAIN}${NC}"
else
while true; do
    read -r -p "Dominio: " DOMAIN
    if [[ ! "$DOMAIN" =~ ^([a-zA-Z0-9]([a-zA-Z0-9-]{0,61}[a-zA-Z0-9])?\.)+[a-zA-Z]{2,63}$ ]]; then
        echo -e "${RED}[ERROR] Escribe un dominio vÃƒÂ¡lido, por ejemplo: vpn.ejemplo.com${NC}"
        continue
    fi

    DOMAIN_IPV4=$(getent ahostsv4 "$DOMAIN" 2>/dev/null | awk '{print $1}' | sort -u)
    DOMAIN_IPV6=$(getent ahostsv6 "$DOMAIN" 2>/dev/null | awk '$1 !~ /^::ffff:/ {print $1}' | sort -u)
    if [[ -n "$DOMAIN_IPV6" ]]; then
        echo -e "${RED}[ERROR] $DOMAIN tambiÃƒÂ©n tiene registros IPv6 (AAAA). Este instalador requiere que los elimines para usar el dominio solo por IPv4.${NC}"
        continue
    fi
    if [[ "$DOMAIN_IPV4" == "$VPS_IPV4" ]]; then
        echo -e "${GREEN}[OK] $DOMAIN apunta a esta VPS ($VPS_IPV4). ContinÃƒÂºa la instalaciÃƒÂ³n.${NC}"
        break
    fi

    if [[ -z "$DOMAIN_IPV4" ]]; then
        echo -e "${RED}[ERROR] No encuentro un registro DNS A para $DOMAIN.${NC}"
    else
        echo -e "${RED}[ERROR] $DOMAIN resuelve a: $(echo "$DOMAIN_IPV4" | tr '\n' ' '). Esta VPS usa $VPS_IPV4.${NC}"
    fi
    echo "Configura el registro A para que apunte a $VPS_IPV4; cuando se propague, vuelve a escribir el dominio."
done
fi

mkdir -p /etc/oxgi /usr/local/oxgi/modules
install -m 0644 "$SCRIPT_DIR/config/config.conf" /etc/oxgi/config.conf
install -m 0644 "$SCRIPT_DIR/version.conf" /usr/local/oxgi/version.conf
echo "$DOMAIN" > /etc/oxgi/domain.conf

echo -e "${YELLOW}[1/9] Actualizando sistema...${NC}"
apt update -y && apt upgrade -y

echo -e "${YELLOW}[2/9] Instalando paquetes base...${NC}"
apt install -y nginx python3 curl wget unzip jq bc openssl net-tools \
    screen cmake g++ make cron fail2ban vnstat certbot python3-certbot-nginx git ufw iptables openssh-server

  bash "$SCRIPT_DIR/modules/network.sh" --apply || {
      echo -e "${RED}[ERROR] No se pudo aplicar la optimizacion de red.${NC}"
      exit 1
  }

  # Raise Nginx's per-worker socket capacity while keeping its packaged config.
  if [[ -f /etc/nginx/nginx.conf ]]; then
      sed -i -E 's/^[[:space:]]*worker_connections[[:space:]]+[0-9]+;/    worker_connections 4096;/' /etc/nginx/nginx.conf
      if ! grep -q '^[[:space:]]*worker_rlimit_nofile' /etc/nginx/nginx.conf; then
          sed -i '/^[[:space:]]*worker_processes[[:space:]]/a worker_rlimit_nofile 8192;' /etc/nginx/nginx.conf
      fi
  fi
mkdir -p /etc/ssh/sshd_config.d
if [[ ! -s /etc/oxgi/banner_enabled.conf ]]; then
    printf 'on\n' > /etc/oxgi/banner_enabled.conf
fi
if [[ ! -s /etc/oxgi/ssh_banner.txt ]]; then
    printf 'OXGI\nSERVICIOS - CONEXION\n' > /etc/oxgi/ssh_banner.txt
fi
if [[ "$(cat /etc/oxgi/banner_enabled.conf 2>/dev/null)" == "on" ]]; then
    SSH_BANNER_SETTING="/etc/oxgi/ssh_banner.txt"
else
    SSH_BANNER_SETTING="none"
fi
cat > /etc/ssh/sshd_config.d/00-oxgi.conf << 'EOFSSH'
Port 22
PasswordAuthentication yes
KbdInteractiveAuthentication yes
UsePAM yes
AllowTcpForwarding yes
PermitOpen any
DisableForwarding no
TCPKeepAlive yes
ClientAliveInterval 60
ClientAliveCountMax 3
EOFSSH
printf 'Banner %s\n' "$SSH_BANNER_SETTING" >> /etc/ssh/sshd_config.d/00-oxgi.conf
sshd -t || { echo -e "${RED}[ERROR] ConfiguraciÃƒÂ³n SSH invÃƒÂ¡lida.${NC}"; exit 1; }
if ! sshd -T | grep -q '^passwordauthentication yes$'; then
    echo -e "${RED}[ERROR] OpenSSH no quedÃƒÂ³ configurado para aceptar contraseÃƒÂ±as.${NC}"
    exit 1
fi
if ! sshd -T | grep -q '^allowtcpforwarding yes$' || \
   ! sshd -T | grep -q '^permitopen any$' || \
   ! sshd -T | grep -q '^disableforwarding no$'; then
    echo -e "${RED}[ERROR] OpenSSH no quedÃƒÂ³ configurado para permitir reenvÃƒÂ­o TCP.${NC}"
    exit 1
fi
systemctl enable ssh && systemctl restart ssh || {
    echo -e "${RED}[ERROR] No se pudo reiniciar OpenSSH con la configuraciÃƒÂ³n nueva.${NC}"
    exit 1
}

# Firewall de OXGI
echo -e "${YELLOW}[3/9] Configurando Firewall (IPtables/UFW)...${NC}"
if [[ "$UPDATE_MODE" -eq 1 ]]; then
    # Preserve existing custom rules while reapplying OXGI's required ports.
    :
else
    ufw --force reset > /dev/null 2>&1
fi
ufw default deny incoming > /dev/null 2>&1
ufw default allow outgoing > /dev/null 2>&1
ufw allow 22/tcp
ufw allow 80/tcp
ufw allow 443/tcp
ufw allow 7100/tcp
ufw allow 7200/tcp
ufw allow 7300/tcp
ufw --force delete allow 81/tcp >/dev/null 2>&1 || true
ufw --force delete allow 81/udp >/dev/null 2>&1 || true
# Remove legacy service rules on updates; UDPGW TCP ports are public for compatible clients.
for PORT in 109 143 447 777 3303 8080 2083 8388 8443 7400 7500 7600 7700 7800 7900; do
    ufw --force delete allow "${PORT}/tcp" >/dev/null 2>&1 || true
    ufw --force delete allow "${PORT}/udp" >/dev/null 2>&1 || true
done
ufw --force delete allow 1:65535/udp >/dev/null 2>&1 || true
ufw --force delete allow 36712/udp >/dev/null 2>&1 || true
echo "y" | ufw enable > /dev/null 2>&1

echo -e "${YELLOW}[4/9] Desactivando servicios y puertos fuera del perfil OXGI...${NC}"
systemctl disable --now dropbear ws-dropbear stunnel4 xray udp-custom udpgw 2>/dev/null || true
pkill -TERM -x dropbear 2>/dev/null || true
systemctl stop badvpn-7400 badvpn-7500 badvpn-7600 badvpn-7700 badvpn-7800 badvpn-7900 2>/dev/null || true
systemctl disable --now badvpn-7400 badvpn-7500 badvpn-7600 badvpn-7700 badvpn-7800 badvpn-7900 2>/dev/null || true
rm -f /etc/systemd/system/ws-dropbear.service /etc/systemd/system/udp-custom.service /etc/systemd/system/udpgw.service
rm -f /etc/systemd/system/dropbear.service /etc/systemd/system/xray.service /etc/systemd/system/xray@.service
rm -f /etc/systemd/system/badvpn-7400.service /etc/systemd/system/badvpn-7500.service /etc/systemd/system/badvpn-7600.service
rm -f /etc/systemd/system/badvpn-7700.service /etc/systemd/system/badvpn-7800.service /etc/systemd/system/badvpn-7900.service
systemctl daemon-reload
echo -e "${YELLOW}[5/9] Instalando BadVPN UDPGW publico (7100, 7200, 7300)...${NC}"
mkdir -p /root/badvpn && cd /root/badvpn
if [[ ! -f "/usr/bin/badvpn-udpgw" ]]; then
    git clone https://github.com/ambrop72/badvpn.git . > /dev/null 2>&1
    mkdir -p build && cd build
    cmake .. -DBUILD_NOTHING_BY_DEFAULT=ON -DBUILD_UDPGW=ON > /dev/null 2>&1
    make -j"$(nproc)" > /dev/null 2>&1
    install -m 0755 udpgw/badvpn-udpgw /usr/bin/badvpn-udpgw
fi
for PORT in 7100 7200 7300; do
    cat > "/etc/systemd/system/badvpn-${PORT}.service" << EOF
[Unit]
Description=BadVPN UDPGW ${PORT}
After=network.target
[Service]
Type=simple
User=root
LimitNOFILE=65535
ExecStart=/usr/bin/badvpn-udpgw --listen-addr 0.0.0.0:${PORT} --max-clients 500
Restart=always
RestartSec=2
[Install]
WantedBy=multi-user.target
EOF
    systemctl enable "badvpn-${PORT}" && systemctl restart "badvpn-${PORT}" || {
        echo -e "${RED}[ERROR] BadVPN UDPGW no pudo iniciar en 0.0.0.0:${PORT}.${NC}"
        exit 1
    }
    if ! wait_for_tcp_service "badvpn-${PORT}" "0.0.0.0:${PORT}"; then
        echo -e "${RED}[ERROR] BadVPN UDPGW no quedo escuchando en 0.0.0.0:${PORT}/tcp.${NC}"
        journalctl -u "badvpn-${PORT}" -n 20 --no-pager
        exit 1
    fi
done
echo -e "${YELLOW}[6/9] Configurando WebSocket para OpenSSH...${NC}"
systemctl stop ws-stunnel ws-dropbear 2>/dev/null || true
WS_BACKEND_CONFLICT=$(ss -H -ltnp 2>/dev/null | awk '$4 ~ /:2090$/ {print}')
if [[ -n "$WS_BACKEND_CONFLICT" ]]; then
    echo -e "${RED}[ERROR] Hay otro proceso ocupando 127.0.0.1:2090.${NC}"
    echo "$WS_BACKEND_CONFLICT"
    exit 1
fi
install -d -m 0755 /usr/local/lib/oxgi
install -m 0644 "$SCRIPT_DIR/modules/ws-tunnel.py" /usr/local/lib/oxgi/ws-tunnel.py
install -m 0755 "$SCRIPT_DIR/modules/ws-stunnel" /usr/local/bin/ws-stunnel
rm -f /usr/local/bin/ws-dropbear

cat > /etc/systemd/system/ws-stunnel.service << 'EOF'
[Unit]
Description=OXGI SSH WebSocket gateway
After=network.target ssh.service
Wants=ssh.service
[Service]
Type=simple
User=root
LimitNOFILE=65535
ExecStart=/usr/local/bin/ws-stunnel
Restart=on-failure
RestartSec=5
[Install]
WantedBy=multi-user.target
EOF
systemctl daemon-reload && systemctl enable ws-stunnel && systemctl restart ws-stunnel || {
    echo -e "${RED}[ERROR] No se pudo iniciar el WebSocket de OpenSSH.${NC}"
    exit 1
}
if ! wait_for_tcp_service "ws-stunnel" "127.0.0.1:2090"; then
    echo -e "${RED}[ERROR] El backend WebSocket no escucha en 127.0.0.1:2090/tcp.${NC}"
    journalctl -u ws-stunnel -n 30 --no-pager
    exit 1
fi
echo -e "${YELLOW}[7/9] Configurando Nginx...${NC}"
cat > /etc/nginx/sites-available/oxgi << EOF
map \$http_upgrade \$connection_upgrade { default upgrade; '' close; }
server {
    listen 80 so_keepalive=30s:10s:3; server_name ${DOMAIN};
    location / { proxy_pass http://127.0.0.1:2090; proxy_http_version 1.1; proxy_set_header Upgrade \$http_upgrade; proxy_set_header Connection \$connection_upgrade; proxy_set_header Host \$host; proxy_set_header X-Real-IP \$remote_addr; proxy_buffering off; proxy_request_buffering off; chunked_transfer_encoding off; proxy_socket_keepalive on; proxy_connect_timeout 10s; proxy_read_timeout 1d; proxy_send_timeout 1d; }
}
server {
    listen 443 ssl so_keepalive=30s:10s:3; server_name ${DOMAIN};
    ssl_certificate /etc/letsencrypt/live/${DOMAIN}/fullchain.pem;
    ssl_certificate_key /etc/letsencrypt/live/${DOMAIN}/privkey.pem;
    ssl_protocols TLSv1.2 TLSv1.3;
    location / { proxy_pass http://127.0.0.1:2090; proxy_http_version 1.1; proxy_set_header Upgrade \$http_upgrade; proxy_set_header Connection \$connection_upgrade; proxy_set_header Host \$host; proxy_set_header X-Real-IP \$remote_addr; proxy_buffering off; proxy_request_buffering off; chunked_transfer_encoding off; proxy_socket_keepalive on; proxy_connect_timeout 10s; proxy_read_timeout 1d; proxy_send_timeout 1d; }
}
server { listen 127.0.0.1:81; server_name 127.0.0.1 localhost; root /home/vps/public_html; location / { index index.html index.htm index.php; try_files \$uri \$uri/ /index.php?\$args; } location ~ \.php\$ { include /etc/nginx/fastcgi_params; fastcgi_pass 127.0.0.1:9000; fastcgi_index index.php; fastcgi_param SCRIPT_FILENAME \$document_root\$fastcgi_script_name; } }
EOF
ln -sf /etc/nginx/sites-available/oxgi /etc/nginx/sites-enabled/
rm -f /etc/nginx/sites-enabled/default

echo -e "${YELLOW}[8/9] Instalando SSL...${NC}"
CERTIFICATE="/etc/letsencrypt/live/${DOMAIN}/fullchain.pem"
CERTIFICATE_KEY="/etc/letsencrypt/live/${DOMAIN}/privkey.pem"
certificate_chain_is_trusted() {
    openssl verify -CApath /etc/ssl/certs -untrusted "$CERTIFICATE" "$CERTIFICATE" >/dev/null 2>&1
}
certificate_matches_domain() {
    openssl x509 -in "$CERTIFICATE" -noout -checkhost "$DOMAIN" >/dev/null 2>&1 &&
        openssl x509 -in "$CERTIFICATE" -noout -checkend 0 >/dev/null 2>&1 &&
        certificate_chain_is_trusted
}
if [[ -s "$CERTIFICATE" && -s "$CERTIFICATE_KEY" ]]; then
    if certificate_matches_domain && openssl x509 -in "$CERTIFICATE" -noout -checkend 2592000 >/dev/null 2>&1; then
        echo "Certificado publico confiable, valido para ${DOMAIN} y vigente por mas de 30 dias; se conserva."
    else
        echo "El certificado falta, no coincide con ${DOMAIN}, no es confiable o vence pronto; se renovara o emitira uno valido."
        systemctl stop nginx || { echo -e "${RED}[ERROR] No se pudo detener Nginx para renovar SSL.${NC}"; exit 1; }
        if certificate_matches_domain; then
            if ! certbot renew --cert-name "$DOMAIN" --non-interactive; then
                systemctl start nginx >/dev/null 2>&1 || true
                echo -e "${RED}[ERROR] No se pudo renovar el certificado de ${DOMAIN}.${NC}"
                exit 1
            fi
        else
            if ! certbot certonly --standalone --force-renewal --cert-name "$DOMAIN" -d "$DOMAIN" --non-interactive --agree-tos --email "admin@${DOMAIN}"; then
                systemctl start nginx >/dev/null 2>&1 || true
                echo -e "${RED}[ERROR] Let's Encrypt no pudo emitir un certificado valido para ${DOMAIN}.${NC}"
                exit 1
            fi
        fi
    fi
else
    echo "Solicitando a Let's Encrypt un certificado publico para ${DOMAIN}."
    systemctl stop nginx || { echo -e "${RED}[ERROR] No se pudo detener Nginx para solicitar SSL.${NC}"; exit 1; }
    if ! certbot certonly --standalone --cert-name "$DOMAIN" -d "$DOMAIN" --non-interactive --agree-tos --email "admin@${DOMAIN}"; then
        systemctl start nginx >/dev/null 2>&1 || true
        echo -e "${RED}[ERROR] No se pudo emitir el certificado para ${DOMAIN}. Verifica DNS y puertos 80/443.${NC}"
        exit 1
    fi
fi
if [[ ! -s "$CERTIFICATE" || ! -s "$CERTIFICATE_KEY" ]] || \
   ! certificate_matches_domain || \
   ! openssl x509 -in "$CERTIFICATE" -noout -checkend 2592000 >/dev/null 2>&1; then
    systemctl start nginx >/dev/null 2>&1 || true
    echo -e "${RED}[ERROR] El certificado final no es confiable, no corresponde a ${DOMAIN} o vence en menos de 30 dias.${NC}"
    exit 1
fi
systemctl enable --now certbot.timer >/dev/null 2>&1 || true
nginx -t || { echo -e "${RED}[ERROR] ConfiguraciÃƒÂ³n Nginx invÃƒÂ¡lida.${NC}"; exit 1; }
systemctl enable nginx && systemctl restart nginx || {
    echo -e "${RED}[ERROR] El certificado se emitiÃƒÂ³, pero Nginx no pudo iniciar.${NC}"
    exit 1
}

echo -e "${YELLOW}[9/9] Creando mÃƒÂ³dulos OXGI...${NC}"
cat > /etc/fail2ban/jail.local << 'EOF'
[DEFAULT]
bantime = 3600
maxretry = 5
[sshd]
enabled = true
port = 22
EOF
systemctl enable fail2ban && systemctl restart fail2ban
# Remove the old automatic VPS reboot entry while preserving other cron jobs.
(crontab -l 2>/dev/null | sed '\|^0 5 \* \* \* /sbin/reboot$|d' || true) | crontab -

cat > /usr/local/oxgi/modules/menu-ui.sh << 'EOFUI'
#!/bin/bash
OXGI_LOGO="OXGI - VPS"
OXGI_LOGO_LINE_1='  ___  __  __  ____ ___       ___   ___   ____  _______'
OXGI_LOGO_LINE_2=' / _ \ \/ / / ___|_ \_|       \ \  /  /  |  _ \ |  ___|'
OXGI_LOGO_LINE_3='| | | | \  / | |  _ | |   ___  \  V  /   | |_)  |___ \'
OXGI_LOGO_LINE_4='| |_| | /  \ | |_| || |  |___|   | |  |  __/ ___) |'
OXGI_LOGO_LINE_5=' \___/ /_/ \_\ \____|___|          |_|  |_|   |____/'
OXGI_COLOR_RESET=$'\033[0m'
OXGI_COLOR_BOLD=$'\033[1m'
OXGI_COLOR_LINE=$'\033[38;5;63m'
OXGI_COLOR_BRAND_BG=$'\033[41m'
OXGI_COLOR_BRAND_FG=$'\033[97m'
OXGI_COLOR_GREEN=$'\033[38;5;46m'
OXGI_COLOR_RED=$'\033[38;5;196m'
OXGI_COLOR_YELLOW=$'\033[38;5;226m'
OXGI_COLOR_CYAN=$'\033[38;5;51m'
OXGI_COLOR_BLUE=$'\033[38;5;63m'
OXGI_COLOR_WHITE=$'\033[38;5;255m'
ui_logo() {
    printf '%b%s%b\n' "$OXGI_COLOR_LINE" "$OXGI_LOGO_LINE_1" "$OXGI_COLOR_RESET"
    printf '%b%s%b\n' "$OXGI_COLOR_LINE" "$OXGI_LOGO_LINE_2" "$OXGI_COLOR_RESET"
    printf '%b%s%b\n' "$OXGI_COLOR_LINE" "$OXGI_LOGO_LINE_3" "$OXGI_COLOR_RESET"
    printf '%b%s%b\n' "$OXGI_COLOR_LINE" "$OXGI_LOGO_LINE_4" "$OXGI_COLOR_RESET"
    printf '%b%s%b\n' "$OXGI_COLOR_LINE" "$OXGI_LOGO_LINE_5" "$OXGI_COLOR_RESET"
    printf '%b%b %s %b\n\n' "$OXGI_COLOR_BRAND_BG" "$OXGI_COLOR_BRAND_FG$OXGI_COLOR_BOLD" "$OXGI_LOGO" "$OXGI_COLOR_RESET"
}
clear() { command clear; ui_logo; }
ui_menu_start() {
    trap 'printf "\nInterrupciÃƒÂ³n cancelada; regreso al menÃƒÂº.\n"; REPLY=""' INT
    local title="$1" width=38 title_length=${#1}
    local left=$(( (width - title_length) / 2 ))
    local right=$(( width - title_length - left ))
    clear
    printf '%b+%*s+%b\n' "$OXGI_COLOR_CYAN" "$width" '' "$OXGI_COLOR_RESET" | tr ' ' '-'
    printf '%b|%*s%s%*s|%b\n' "$OXGI_COLOR_CYAN" "$left" '' "$title" "$right" '' "$OXGI_COLOR_RESET"
    printf '%b+%*s+%b\n\n' "$OXGI_COLOR_CYAN" "$width" '' "$OXGI_COLOR_RESET" | tr ' ' '-'
}
ui_menu_item() { printf '%b[%02d]%b  %s\n' "$OXGI_COLOR_CYAN" "$1" "$OXGI_COLOR_RESET" "$2"; }
ui_menu_exit() { printf '\n%b[%02d]%b  %s\n' "$OXGI_COLOR_RED" "$1" "$OXGI_COLOR_RESET" "$2"; }
ui_menu_prompt() { read -r -p "${1:-Option}: " REPLY; }
EOFUI
install -m 0644 "$SCRIPT_DIR/modules/menu-ui.sh" /usr/local/oxgi/modules/menu-ui.sh
chmod 0644 /usr/local/oxgi/modules/menu-ui.sh

install -m 0755 "$SCRIPT_DIR/oxgi.sh" /usr/local/oxgi/modules/oxgi.sh
ln -sf /usr/local/oxgi/modules/oxgi.sh /usr/local/bin/oxgi
if [[ ! -s /etc/oxgi/auto_panel.conf ]]; then
    printf 'on\n' > /etc/oxgi/auto_panel.conf
    chmod 644 /etc/oxgi/auto_panel.conf
fi
if ! grep -Fqx '# OXGI AUTO PANEL BEGIN' /root/.bashrc 2>/dev/null; then
    cat >> /root/.bashrc <<'EOFAUTOPANEL'

# OXGI AUTO PANEL BEGIN
case $- in
    *i*)
        if [[ -t 0 && -t 1 && -z "${OXGI_AUTO_PANEL_RUNNING:-}" ]] &&
           [[ ! -r /etc/oxgi/auto_panel.conf || "$(cat /etc/oxgi/auto_panel.conf 2>/dev/null)" == "on" ]] &&
           [[ -x /usr/local/bin/oxgi ]]; then
            export OXGI_AUTO_PANEL_RUNNING=1
            /usr/local/bin/oxgi
            unset OXGI_AUTO_PANEL_RUNNING
        fi
        ;;
esac
# OXGI AUTO PANEL END
EOFAUTOPANEL
fi

install -m 0755 "$SCRIPT_DIR/modules/users.sh" /usr/local/oxgi/modules/users.sh

cat > /usr/local/oxgi/modules/nginx.sh << 'EOFNGINX'
#!/bin/bash
RED='\033[0;31m'; GREEN='\033[0;32m'; NC='\033[0m'
source /usr/local/oxgi/modules/menu-ui.sh
while true; do
    ui_menu_start "ADMINISTRAR NGINX"
    ui_menu_item 1 "Reiniciar servicio"
    ui_menu_item 2 "Detener servicio"
    ui_menu_item 3 "Iniciar servicio"
    ui_menu_item 4 "Ver estado"
    ui_menu_item 5 "Validar configuraciÃƒÂ³n"
    ui_menu_exit 0 "Volver"
    read -p "Option: " o
    case $o in
        1) systemctl restart nginx; echo "Done"; read -p "ENTER";;
        2) systemctl stop nginx; echo "Done"; read -p "ENTER";;
        3) systemctl start nginx; echo "Done"; read -p "ENTER";;
        4) systemctl status nginx --no-pager; read -p "ENTER";;
        5) nginx -t; read -p "ENTER";;
        0) exit 0;;
    esac
done
EOFNGINX
chmod +x /usr/local/oxgi/modules/nginx.sh
install -m 0755 "$SCRIPT_DIR/modules/nginx.sh" /usr/local/oxgi/modules/nginx.sh

install -m 0755 "$SCRIPT_DIR/modules/websocket.sh" /usr/local/oxgi/modules/websocket.sh
install -m 0755 "$SCRIPT_DIR/modules/banner.sh" /usr/local/oxgi/modules/banner.sh
install -m 0755 "$SCRIPT_DIR/modules/services.sh" /usr/local/oxgi/modules/services.sh
install -m 0755 "$SCRIPT_DIR/modules/network.sh" /usr/local/oxgi/modules/network.sh
install -m 0755 "$SCRIPT_DIR/modules/updater.sh" /usr/local/oxgi/modules/updater.sh

clear
printf '%b+------------------------------------------+%b\n' "$GREEN" "$NC"
echo -e "${GREEN}   INSTALACION COMPLETADA${NC}"
printf '%b+------------------------------------------+%b\n' "$GREEN" "$NC"
echo -e "OpenSSH: ${GREEN}22/tcp${NC} | HTTP Custom WebSocket: ${GREEN}80/tcp${NC} | HTTP Custom SSL WebSocket: ${GREEN}443/tcp${NC}"
echo -e "Nginx: ${GREEN}81/tcp${NC} | BadVPN UDPGW: ${GREEN}7100,7200,7300/tcp${NC}"
echo -e "Certificado Let's Encrypt valido para ${GREEN}${DOMAIN}${NC} | renovacion automatica con Certbot"
echo ""
echo -e "${YELLOW}Ejecuta:${NC} ${GREEN}oxgi${NC}"
echo -e "${YELLOW}Puedes reiniciar la VPS desde la opciÃƒÂ³n 9 del menÃƒÂº principal.${NC}"
echo ""
exec /usr/local/bin/oxgi
