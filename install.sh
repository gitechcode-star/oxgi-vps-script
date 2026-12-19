#!/bin/bash
if [[ $EUID -ne 0 ]]; then echo "Ejecuta como root"; exit 1; fi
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
OXGI_LOGO_LINE_1='  ___  __  __  ____ ___       ___   ___   ____  _______'
OXGI_LOGO_LINE_2=' / _ \ \/ / / ___|_ \_|       \ \  /  /  |  _ \ |  ___|'
OXGI_LOGO_LINE_3='| | | | \  / | |  _ | |   ___  \  V  /   | |_)  |___ \'
OXGI_LOGO_LINE_4='| |_| | /  \ | |_| || |  |___|  \   /    |  __/  ___) |'
OXGI_LOGO_LINE_5=' \___/ /_/ \_\ \____|___|         V      |_|    |____/'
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
    trap 'printf "\nInterrupciÃ³n cancelada; regreso al menÃº.\n"; REPLY=""' INT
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
ui_menu_item() { printf '  %b[%02d]%b  \033[38;5;63m•%b  %s\n' "$OXGI_COLOR_CYAN$OXGI_COLOR_BOLD" "$1" "$OXGI_COLOR_RESET" "$OXGI_COLOR_RESET" "$2"; }
ui_menu_exit() { printf '\n  %b[%02d]%b  %s\n' "$OXGI_COLOR_RED$OXGI_COLOR_BOLD" "$1" "$OXGI_COLOR_RESET" "$2"; }
ui_menu_prompt() { printf '\n%b%s ›%b ' "$OXGI_COLOR_YELLOW$OXGI_COLOR_BOLD" "${1:-Selecciona una opcion}" "$OXGI_COLOR_RESET"; read -r REPLY; }

RED='\033[0;31m'; GREEN='\033[0;32m'; YELLOW='\033[1;33m'; CYAN='\033[0;36m'; NC='\033[0m'

clear
echo -e "${CYAN}â•”â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•—${NC}"
echo -e "${CYAN}â•‘      ${GREEN}OXGI VPS INSTALLER${NC}${CYAN}                  ${NC}"
echo -e "${CYAN}â•šâ•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•${NC}"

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
            echo -e "${RED}[ERROR] Ubuntu ${VERSION_ID:-desconocido} no estÃ¡ soportado. Usa Ubuntu 20.04, 22.04, 24.04 o 26.04.${NC}"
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
        echo -e "${RED}[ERROR] No pude consultar la versiÃ³n remota.${NC}"
    elif [[ "$current_version" == "$latest_version" ]]; then
        echo -e "${GREEN}La versiÃ³n $current_version ya es la mÃ¡s reciente.${NC}"
    else
        echo -e "VersiÃ³n de este instalador: ${YELLOW}${current_version}${NC}"
        echo -e "VersiÃ³n publicada: ${GREEN}${latest_version}${NC}"
        echo "Hay una versiÃ³n distinta en GitHub. Descarga el repositorio actualizado antes de instalar."
    fi
    read -r -p "Presiona ENTER para volver..."
}

if [[ "$UPDATE_MODE" -eq 0 ]]; then
while true; do
    ui_menu_start "OXGI VPS INSTALLER"
    ui_menu_section "INSTALACION"
    ui_menu_item 1 "Instalar OXGI en este servidor"
    ui_menu_item 2 "Verificar actualizaciÃ³n"
    ui_menu_exit 3 "Cancelar instalaciÃ³n"
    ui_menu_prompt "Selecciona una opcion"
    case "$REPLY" in
        1) break ;;
        2) check_for_update ;;
        3) exit 0 ;;
        *) echo -e "${RED}OpciÃ³n no vÃ¡lida.${NC}"; sleep 1 ;;
    esac
done
fi

VPS_IPV4=$(get_vps_ipv4) || {
    echo -e "${RED}[ERROR] No pude determinar la IPv4 pÃºblica de esta VPS. Revisa su conexiÃ³n a Internet e intÃ©ntalo de nuevo.${NC}"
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
        echo -e "${RED}[ERROR] Escribe un dominio vÃ¡lido, por ejemplo: vpn.ejemplo.com${NC}"
        continue
    fi

    DOMAIN_IPV4=$(getent ahostsv4 "$DOMAIN" 2>/dev/null | awk '{print $1}' | sort -u)
    DOMAIN_IPV6=$(getent ahostsv6 "$DOMAIN" 2>/dev/null | awk '$1 !~ /^::ffff:/ {print $1}' | sort -u)
    if [[ -n "$DOMAIN_IPV6" ]]; then
        echo -e "${RED}[ERROR] $DOMAIN tambiÃ©n tiene registros IPv6 (AAAA). Este instalador requiere que los elimines para usar el dominio solo por IPv4.${NC}"
        continue
    fi
    if [[ "$DOMAIN_IPV4" == "$VPS_IPV4" ]]; then
        echo -e "${GREEN}[OK] $DOMAIN apunta a esta VPS ($VPS_IPV4). ContinÃºa la instalaciÃ³n.${NC}"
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

mkdir -p /etc/oxgi /usr/local/oxgi/modules /etc/xray /usr/local/etc/xray
echo "$DOMAIN" > /etc/oxgi/domain.conf

echo -e "${YELLOW}[1/10] Actualizando sistema...${NC}"
apt update -y && apt upgrade -y

echo -e "${YELLOW}[2/10] Instalando paquetes base...${NC}"
apt install -y nginx python3 curl wget unzip jq bc openssl net-tools \
    screen cmake g++ make bzip2 zlib1g-dev cron fail2ban vnstat certbot python3-certbot-nginx git ufw openssh-server

  # Network defaults for high-throughput TCP/UDP tunnels and many concurrent clients.
  cat > /etc/sysctl.d/99-oxgi-network.conf << 'EOFSYSCTL'
net.core.default_qdisc=fq
net.core.somaxconn=4096
net.core.netdev_max_backlog=16384
net.core.rmem_max=16777216
net.core.wmem_max=16777216
net.ipv4.tcp_max_syn_backlog=8192
net.ipv4.tcp_rmem=4096 131072 16777216
net.ipv4.tcp_wmem=4096 131072 16777216
net.ipv4.tcp_mtu_probing=1
net.ipv4.tcp_slow_start_after_idle=0
net.ipv4.tcp_keepalive_time=300
net.ipv4.tcp_keepalive_intvl=30
net.ipv4.tcp_keepalive_probes=5
net.ipv4.udp_rmem_min=8192
net.ipv4.udp_wmem_min=8192
EOFSYSCTL
  if sysctl net.ipv4.tcp_available_congestion_control 2>/dev/null | grep -qw bbr; then
      echo 'net.ipv4.tcp_congestion_control=bbr' >> /etc/sysctl.d/99-oxgi-network.conf
  fi
  sysctl -p /etc/sysctl.d/99-oxgi-network.conf >/dev/null

  # Raise Nginx's per-worker socket capacity while keeping its packaged config.
  if [[ -f /etc/nginx/nginx.conf ]]; then
      sed -i -E 's/^[[:space:]]*worker_connections[[:space:]]+[0-9]+;/    worker_connections 4096;/' /etc/nginx/nginx.conf
      if ! grep -q '^[[:space:]]*worker_rlimit_nofile' /etc/nginx/nginx.conf; then
          sed -i '/^[[:space:]]*worker_processes[[:space:]]/a worker_rlimit_nofile 8192;' /etc/nginx/nginx.conf
      fi
  fi
mkdir -p /etc/ssh/sshd_config.d
cat > /etc/ssh/sshd_config.d/00-oxgi.conf << 'EOFSSH'
Port 22
PasswordAuthentication yes
KbdInteractiveAuthentication yes
UsePAM yes
EOFSSH
sshd -t || { echo -e "${RED}[ERROR] ConfiguraciÃ³n SSH invÃ¡lida.${NC}"; exit 1; }
if ! sshd -T | grep -q '^passwordauthentication yes$'; then
    echo -e "${RED}[ERROR] OpenSSH no quedÃ³ configurado para aceptar contraseÃ±as.${NC}"
    exit 1
fi
systemctl enable ssh && systemctl restart ssh || {
    echo -e "${RED}[ERROR] No se pudo reiniciar OpenSSH con la configuraciÃ³n nueva.${NC}"
    exit 1
}

# Firewall (LÃ³gica Blueblue: Puertos especÃ­ficos + UDP Custom abierto)
echo -e "${YELLOW}[2.5/10] Configurando Firewall (IPtables/UFW)...${NC}"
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
ufw allow 109/tcp
ufw allow 143/tcp
ufw allow 447/tcp
ufw allow 777/tcp
ufw allow 81/tcp
ufw allow 7100/udp
ufw allow 7200/udp
ufw allow 7300/udp
# UDP Custom: Rango completo abierto para que la app cliente pueda enviar UDP crudo
echo "y" | ufw enable > /dev/null 2>&1

echo -e "${YELLOW}[3/10] Compilando Dropbear 2019.78...${NC}"
cd /root
if ! wget -q https://matt.ucc.asn.au/dropbear/releases/dropbear-2019.78.tar.bz2; then
    echo -e "${RED}[ERROR] No se pudo descargar Dropbear.${NC}"
    exit 1
fi
if ! tar -xjf dropbear-2019.78.tar.bz2 || ! cd dropbear-2019.78; then
    echo -e "${RED}[ERROR] No se pudo extraer Dropbear. Comprueba que bzip2 estÃ© instalado.${NC}"
    exit 1
fi
if ! ./configure || ! make -j"$(nproc)" || ! make install; then
    echo -e "${RED}[ERROR] FallÃ³ la compilaciÃ³n o instalaciÃ³n de Dropbear.${NC}"
    exit 1
fi
if [[ ! -x /usr/local/sbin/dropbear || ! -x /usr/local/bin/dropbearkey ]]; then
    echo -e "${RED}[ERROR] No se encontraron los ejecutables instalados de Dropbear.${NC}"
    exit 1
fi
ln -sf /usr/local/sbin/dropbear /usr/sbin/dropbear

mkdir -p /etc/dropbear
/usr/local/bin/dropbearkey -t rsa -f /etc/dropbear/dropbear_rsa_host_key > /dev/null 2>&1
/usr/local/bin/dropbearkey -t dss -f /etc/dropbear/dropbear_dss_host_key > /dev/null 2>&1

cat > /etc/systemd/system/dropbear.service << 'EOF'
[Unit]
Description=Dropbear SSH Server
After=network.target
[Service]
Type=forking
ExecStart=/usr/local/sbin/dropbear -p 109 -W 65536
Restart=on-failure
[Install]
WantedBy=multi-user.target
EOF
systemctl daemon-reload && systemctl enable dropbear && systemctl restart dropbear || {
    echo -e "${RED}[ERROR] Dropbear no pudo iniciar. Revisa: systemctl status dropbear${NC}"
    exit 1
}
/usr/local/sbin/dropbear -p 143 -W 65536

echo -e "${YELLOW}[4/10] Instalando Stunnel4...${NC}"
apt install -y stunnel4
systemctl stop stunnel4 2>/dev/null || true
pkill -TERM -x stunnel4 2>/dev/null || true
pkill -TERM -x stunnel 2>/dev/null || true
sleep 1
if ss -H -ltnp 2>/dev/null | awk '$4 ~ /:(447|777)$/ {print; found=1} END {exit !found}'; then
    echo -e "${RED}[ERROR] Los puertos 447 o 777 siguen ocupados despues de detener Stunnel:${NC}"
    ss -ltnp 2>/dev/null | awk 'NR == 1 || $4 ~ /:(447|777)$/ {print}'
    exit 1
fi
mkdir -p /etc/stunnel
if [[ ! -s /etc/stunnel/stunnel.pem ]]; then
    openssl req -new -newkey rsa:2048 -days 3650 -nodes -x509 \
        -subj "/C=ID/ST=Jakarta/O=OXGI/CN=localhost" \
        -keyout /etc/stunnel/stunnel.key -out /etc/stunnel/stunnel.crt 2>/dev/null
    cat /etc/stunnel/stunnel.crt /etc/stunnel/stunnel.key > /etc/stunnel/stunnel.pem
    chmod 600 /etc/stunnel/stunnel.pem
fi

cat > /etc/stunnel/oxgi.conf << EOF
cert = /etc/stunnel/stunnel.pem
client = no
socket = l:TCP_NODELAY=1
socket = r:TCP_NODELAY=1
[dropbear]
accept = 447
connect = 127.0.0.1:109
[openssh]
accept = 777
connect = 127.0.0.1:22
EOF
cat > /etc/default/stunnel4 << 'EOF'
ENABLED=1
FILES="/etc/stunnel/oxgi.conf"
EOF
systemctl enable stunnel4 && systemctl restart stunnel4 || {
    echo -e "${RED}[ERROR] Stunnel4 no pudo iniciar. Comprueba si los puertos 447 y 777 ya estÃ¡n ocupados.${NC}"
    exit 1
}

for PORT in 447 777; do
    if ! ss -H -ltn 2>/dev/null | awk -v port=":${PORT}$" '$4 ~ port {found=1} END {exit !found}'; then
        echo -e "${RED}[ERROR] Stunnel4 esta activo, pero no escucha en el puerto ${PORT}/tcp.${NC}"
        journalctl -u stunnel4 -n 20 --no-pager
        exit 1
    fi
done

echo -e "${YELLOW}[5/10] Instalando BadVPN UDPGW (7100, 7200, 7300)...${NC}"
mkdir -p /root/badvpn && cd /root/badvpn
if [[ ! -f "/usr/bin/badvpn-udpgw" ]]; then
    git clone https://github.com/ambrop72/badvpn.git . > /dev/null 2>&1
    mkdir -p build && cd build
    cmake .. -DBUILD_NOTHING_BY_DEFAULT=ON -DBUILD_UDPGW=ON > /dev/null 2>&1
    make > /dev/null 2>&1
    cp udpgw/badvpn-udpgw /usr/bin/
fi
for PORT in 7100 7200 7300; do
    cat > /etc/systemd/system/badvpn-${PORT}.service << EOF
[Unit]
Description=BadVPN UDPGW ${PORT}
[Service]
    ExecStart=/usr/bin/badvpn-udpgw --listen-addr 0.0.0.0:${PORT} --max-clients 1000 --max-connections-for-client 10
Restart=on-failure
[Install]
WantedBy=multi-user.target
EOF
    systemctl enable badvpn-${PORT} && systemctl restart badvpn-${PORT}
done

echo -e "${YELLOW}[6/10] Instalando WebSocket...${NC}"
install -m 0755 "$SCRIPT_DIR/modules/ws-tunnel.py" /usr/local/bin/ws-stunnel

cat > /etc/systemd/system/ws-stunnel.service << 'EOF'
[Unit]
Description=WebSocket Stunnel
After=network.target ssh.service
Wants=ssh.service
[Service]
Type=simple
User=root
LimitNOFILE=65535
ExecStart=/usr/bin/python3 /usr/local/bin/ws-stunnel 2090
Restart=on-failure
RestartSec=5
[Install]
WantedBy=multi-user.target
EOF
systemctl daemon-reload && systemctl enable ws-stunnel && systemctl restart ws-stunnel

echo -e "${YELLOW}[7/10] Instalando Xray (LÃ³gica Blueblue)...${NC}"
bash -c "$(curl -L https://github.com/XTLS/Xray-install/raw/main/install-release.sh)" @ install > /dev/null 2>&1
if [[ -s /etc/oxgi/xray_uuid ]]; then
    UUID=$(tr -d '\r\n' < /etc/oxgi/xray_uuid)
else
    UUID=$(cat /proc/sys/kernel/random/uuid)
    echo "$UUID" > /etc/oxgi/xray_uuid
fi

# Config.json estÃ¡ndar de Blueblue con routing por Nginx
cat > /usr/local/etc/xray/config.json << EOFXRAY
{
  "log": {"loglevel": "warning"},
  "inbounds": [
    {"port": 10000, "protocol": "vmess", "settings": {"clients": [{"id": "${UUID}", "level": 0, "alterId": 0}]}, "streamSettings": {"network": "ws", "wsSettings": {"path": "/vmess"}}},
    {"port": 10001, "protocol": "vless", "settings": {"clients": [{"id": "${UUID}", "level": 0}], "decryption": "none"}, "streamSettings": {"network": "ws", "wsSettings": {"path": "/vless"}}},
    {"port": 10002, "protocol": "trojan", "settings": {"clients": [{"password": "${UUID}", "level": 0}]}, "streamSettings": {"network": "ws", "wsSettings": {"path": "/trojan"}}},
    {"port": 10003, "protocol": "shadowsocks", "settings": {"clients": [{"password": "${UUID}", "method": "aes-256-gcm"}]}, "streamSettings": {"network": "ws", "wsSettings": {"path": "/ss"}}}
  ],
  "outbounds": [{"protocol": "freedom"}]
}
EOFXRAY
systemctl enable xray && systemctl restart xray

echo -e "${YELLOW}[8/10] Configurando Nginx...${NC}"
cat > /etc/nginx/sites-available/oxgi << EOF
map \$http_upgrade \$connection_upgrade { default upgrade; '' close; }
server {
    listen 80 so_keepalive=on; server_name ${DOMAIN};
    location / { proxy_pass http://127.0.0.1:2090; proxy_http_version 1.1; proxy_set_header Upgrade \$http_upgrade; proxy_set_header Connection \$connection_upgrade; proxy_set_header Host \$host; proxy_buffering off; proxy_socket_keepalive on; proxy_read_timeout 1d; proxy_send_timeout 1d; }
    location /vmess { proxy_pass http://127.0.0.1:10000; proxy_http_version 1.1; proxy_set_header Upgrade \$http_upgrade; proxy_set_header Connection \$connection_upgrade; proxy_buffering off; proxy_socket_keepalive on; proxy_read_timeout 1d; proxy_send_timeout 1d; }
    location /vless { proxy_pass http://127.0.0.1:10001; proxy_http_version 1.1; proxy_set_header Upgrade \$http_upgrade; proxy_set_header Connection \$connection_upgrade; proxy_buffering off; proxy_socket_keepalive on; proxy_read_timeout 1d; proxy_send_timeout 1d; }
    location /trojan { proxy_pass http://127.0.0.1:10002; proxy_http_version 1.1; proxy_set_header Upgrade \$http_upgrade; proxy_set_header Connection \$connection_upgrade; proxy_buffering off; proxy_socket_keepalive on; proxy_read_timeout 1d; proxy_send_timeout 1d; }
    location /ss { proxy_pass http://127.0.0.1:10003; proxy_http_version 1.1; proxy_set_header Upgrade \$http_upgrade; proxy_set_header Connection \$connection_upgrade; proxy_buffering off; proxy_socket_keepalive on; proxy_read_timeout 1d; proxy_send_timeout 1d; }
}
server {
    listen 443 ssl so_keepalive=on; server_name ${DOMAIN};
    ssl_certificate /etc/letsencrypt/live/${DOMAIN}/fullchain.pem;
    ssl_certificate_key /etc/letsencrypt/live/${DOMAIN}/privkey.pem;
    ssl_protocols TLSv1.2 TLSv1.3;
    location / { proxy_pass http://127.0.0.1:2090; proxy_http_version 1.1; proxy_set_header Upgrade \$http_upgrade; proxy_set_header Connection \$connection_upgrade; proxy_set_header Host \$host; proxy_buffering off; proxy_socket_keepalive on; proxy_read_timeout 1d; proxy_send_timeout 1d; }
    location /vmess { proxy_pass http://127.0.0.1:10000; proxy_http_version 1.1; proxy_set_header Upgrade \$http_upgrade; proxy_set_header Connection \$connection_upgrade; proxy_buffering off; proxy_socket_keepalive on; proxy_read_timeout 1d; proxy_send_timeout 1d; }
    location /vless { proxy_pass http://127.0.0.1:10001; proxy_http_version 1.1; proxy_set_header Upgrade \$http_upgrade; proxy_set_header Connection \$connection_upgrade; proxy_buffering off; proxy_socket_keepalive on; proxy_read_timeout 1d; proxy_send_timeout 1d; }
    location /trojan { proxy_pass http://127.0.0.1:10002; proxy_http_version 1.1; proxy_set_header Upgrade \$http_upgrade; proxy_set_header Connection \$connection_upgrade; proxy_buffering off; proxy_socket_keepalive on; proxy_read_timeout 1d; proxy_send_timeout 1d; }
    location /ss { proxy_pass http://127.0.0.1:10003; proxy_http_version 1.1; proxy_set_header Upgrade \$http_upgrade; proxy_set_header Connection \$connection_upgrade; proxy_buffering off; proxy_socket_keepalive on; proxy_read_timeout 1d; proxy_send_timeout 1d; }
}
server { listen 81; server_name 127.0.0.1 localhost; root /home/vps/public_html; location / { index index.html index.htm index.php; try_files \$uri \$uri/ /index.php?\$args; } location ~ \.php\$ { include /etc/nginx/fastcgi_params; fastcgi_pass 127.0.0.1:9000; fastcgi_index index.php; fastcgi_param SCRIPT_FILENAME \$document_root\$fastcgi_script_name; } }
EOF
ln -sf /etc/nginx/sites-available/oxgi /etc/nginx/sites-enabled/
rm -f /etc/nginx/sites-enabled/default

echo -e "${YELLOW}[9/10] Instalando SSL...${NC}"
CERTIFICATE="/etc/letsencrypt/live/${DOMAIN}/fullchain.pem"
CERTIFICATE_KEY="/etc/letsencrypt/live/${DOMAIN}/privkey.pem"
if [[ -s "$CERTIFICATE" && -s "$CERTIFICATE_KEY" ]]; then
    if openssl x509 -in "$CERTIFICATE" -noout -checkend 2592000 >/dev/null 2>&1; then
        echo "Certificado SSL vigente por mas de 30 dias; se conserva."
    else
        echo "El certificado SSL vence en menos de 30 dias; se renovara."
        systemctl stop nginx || { echo -e "${RED}[ERROR] No se pudo detener Nginx para renovar SSL.${NC}"; exit 1; }
        if ! certbot renew --cert-name "$DOMAIN" --non-interactive; then
            systemctl start nginx >/dev/null 2>&1 || true
            echo -e "${RED}[ERROR] No se pudo renovar el certificado de ${DOMAIN}.${NC}"
            exit 1
        fi
    fi
else
    echo "No existe un certificado SSL completo para $DOMAIN; se solicitara uno."
    systemctl stop nginx || { echo -e "${RED}[ERROR] No se pudo detener Nginx para solicitar SSL.${NC}"; exit 1; }
    if ! certbot certonly --standalone --cert-name "$DOMAIN" -d "$DOMAIN" --non-interactive --agree-tos --email "admin@${DOMAIN}"; then
        systemctl start nginx >/dev/null 2>&1 || true
        echo -e "${RED}[ERROR] No se pudo emitir el certificado para ${DOMAIN}. Verifica DNS y puertos 80/443.${NC}"
        exit 1
    fi
fi
nginx -t || { echo -e "${RED}[ERROR] ConfiguraciÃ³n Nginx invÃ¡lida.${NC}"; exit 1; }
systemctl enable nginx && systemctl restart nginx || {
    echo -e "${RED}[ERROR] El certificado se emitiÃ³, pero Nginx no pudo iniciar.${NC}"
    exit 1
}

echo -e "${YELLOW}[10/10] Creando mÃ³dulos OXGI...${NC}"
cat > /etc/fail2ban/jail.local << 'EOF'
[DEFAULT]
bantime = 3600
maxretry = 5
[sshd]
enabled = true
port = 22,109,143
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
    trap 'printf "\nInterrupciÃ³n cancelada; regreso al menÃº.\n"; REPLY=""' INT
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

install -m 0755 "$SCRIPT_DIR/modules/users.sh" /usr/local/oxgi/modules/users.sh

# MÃ“DULO V2RAY CON LÃ“GICA EXACTA DE BLUEBLUE (Sin saltos de lÃ­nea en base64)
cat > /usr/local/oxgi/modules/v2ray.sh << 'EOFV2RAY'
#!/bin/bash
RED='\033[0;31m'; GREEN='\033[0;32m'; YELLOW='\033[1;33m'; CYAN='\033[0;36m'; NC='\033[0m'
source /usr/local/oxgi/modules/menu-ui.sh
DOMAIN=$(cat /etc/oxgi/domain.conf)
UUID=$(cat /etc/oxgi/xray_uuid)
DB="/etc/oxgi/v2ray.db"
mkdir -p /etc/oxgi && touch "$DB"

add_vmess() {
    ui_menu_start "CREAR VMESS"
    read -p "Nombre: " name; [[ -z "$name" ]] && return
    read -p "DÃ­as: " days; [[ ! "$days" =~ ^[0-9]+$ ]] && return
    exp=$(date -d "+$days days" +"%Y-%m-%d")
    echo "${name}:${UUID}:vmess:${exp}" >> "$DB"
    
    # JSON exacto de Blueblue. tr -d '\n' elimina el salto de lÃ­nea final del base64
    JSON="{\"v\":\"2\",\"ps\":\"$name\",\"add\":\"$DOMAIN\",\"port\":\"443\",\"id\":\"$UUID\",\"aid\":\"0\",\"net\":\"ws\",\"type\":\"none\",\"host\":\"$DOMAIN\",\"path\":\"/vmess\",\"tls\":\"tls\"}"
    B64=$(echo -n "$JSON" | base64 | tr -d '\n')
    
    echo -e "\n${GREEN}$name${NC} - Exp: $exp"
    echo "vmess://$B64"
    read -p "ENTER"
}

add_vless() {
    ui_menu_start "CREAR VLESS"
    read -p "Nombre: " name; [[ -z "$name" ]] && return
    read -p "DÃ­as: " days; [[ ! "$days" =~ ^[0-9]+$ ]] && return
    exp=$(date -d "+$days days" +"%Y-%m-%d")
    echo "${name}:${UUID}:vless:${exp}" >> "$DB"
    echo -e "\n${GREEN}$name${NC} - Exp: $exp"
    echo "vless://${UUID}@${DOMAIN}:443?encryption=none&security=tls&type=ws&path=/vless&host=${DOMAIN}#${name}"
    read -p "ENTER"
}

add_trojan() {
    ui_menu_start "CREAR TROJAN"
    read -p "Nombre: " name; [[ -z "$name" ]] && return
    read -p "DÃ­as: " days; [[ ! "$days" =~ ^[0-9]+$ ]] && return
    exp=$(date -d "+$days days" +"%Y-%m-%d")
    echo "${name}:${UUID}:trojan:${exp}" >> "$DB"
    echo -e "\n${GREEN}$name${NC} - Exp: $exp"
    echo "trojan://${UUID}@${DOMAIN}:443?security=tls&type=ws&path=/trojan&sni=${DOMAIN}#${name}"
    read -p "ENTER"
}

add_ss() {
    ui_menu_start "CREAR SHADOWSOCKS"
    read -p "Nombre: " name; [[ -z "$name" ]] && return
    read -p "DÃ­as: " days; [[ ! "$days" =~ ^[0-9]+$ ]] && return
    exp=$(date -d "+$days days" +"%Y-%m-%d")
    echo "${name}:${UUID}:shadowsocks:${exp}" >> "$DB"
    SS_PASS=$(echo -n "aes-256-gcm:${UUID}" | base64 | tr -d '\n')
    echo -e "\n${GREEN}$name${NC} - Exp: $exp"
    echo "ss://${SS_PASS}@${DOMAIN}:443#${name}"
    read -p "ENTER"
}

lista() {
    ui_menu_start "USUARIOS V2RAY"
    [[ ! -s "$DB" ]] && { echo "Sin usuarios"; read -p "ENTER"; return; }
    printf "%-15s %-15s %-20s\n" "USER" "TYPE" "EXPIRA"
    while IFS=':' read -r n u t e; do printf "%-15s %-15s %-20s\n" "$n" "$t" "$e"; done < "$DB"
    read -p "ENTER"
}

while true; do
    ui_menu_start "ADMINISTRAR V2RAY"
    ui_menu_item 1 "Crear VMess"
    ui_menu_item 2 "Crear VLess"
    ui_menu_item 3 "Crear Trojan"
    ui_menu_item 4 "Crear Shadowsocks"
    ui_menu_item 5 "Listar usuarios"
    ui_menu_exit 0 "Volver"
    read -p "OpciÃ³n: " o
    case $o in 1) add_vmess;; 2) add_vless;; 3) add_trojan;; 4) add_ss;; 5) lista;; 0) exit 0;; esac
done
EOFV2RAY
chmod +x /usr/local/oxgi/modules/v2ray.sh
install -m 0755 "$SCRIPT_DIR/modules/v2ray.sh" /usr/local/oxgi/modules/v2ray.sh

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
    ui_menu_item 5 "Validar configuraciÃ³n"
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

cat > /usr/local/oxgi/modules/websocket.sh << 'EOFWSMOD'
#!/bin/bash
RED='\033[0;31m'; GREEN='\033[0;32m'; NC='\033[0m'
source /usr/local/oxgi/modules/menu-ui.sh
while true; do
    ui_menu_start "ADMINISTRAR WEBSOCKET"
    ui_menu_item 1 "Reiniciar servicio"
    ui_menu_item 2 "Detener servicio"
    ui_menu_item 3 "Iniciar servicio"
    ui_menu_item 4 "Ver estado"
    ui_menu_item 5 "Ver registros"
    ui_menu_exit 0 "Volver"
    read -p "Option: " o
    case $o in
        1) systemctl restart ws-stunnel; echo "Done"; read -p "ENTER";;
        2) systemctl stop ws-stunnel; echo "Done"; read -p "ENTER";;
        3) systemctl start ws-stunnel; echo "Done"; read -p "ENTER";;
        4) systemctl status ws-stunnel --no-pager; read -p "ENTER";;
        5) journalctl -u ws-stunnel -n 30 --no-pager; read -p "ENTER";;
        0) exit 0;;
    esac
done
EOFWSMOD
chmod +x /usr/local/oxgi/modules/websocket.sh
install -m 0755 "$SCRIPT_DIR/modules/websocket.sh" /usr/local/oxgi/modules/websocket.sh

clear
echo -e "${GREEN}â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•—${NC}"
echo -e "${GREEN}   INSTALACIÃ“N COMPLETADA${NC}"
echo -e "${GREEN}â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•${NC}"
echo -e "OpenSSH: ${GREEN}22/tcp${NC} | SSH WebSocket: ${GREEN}80/tcp${NC} | SSH SSL WebSocket: ${GREEN}443/tcp${NC}"
echo -e "Nginx: ${GREEN}81/tcp${NC} | BadVPN UDPGW: ${GREEN}7100, 7200, 7300/udp${NC}"
echo -e "Puertos adicionales: Dropbear ${GREEN}109,143/tcp${NC} | Stunnel ${GREEN}447,777/tcp${NC}"
echo ""
echo -e "${YELLOW}Ejecuta:${NC} ${GREEN}oxgi${NC}"
echo -e "${YELLOW}Puedes reiniciar la VPS desde la opciÃ³n 9 del menÃº principal.${NC}"
echo ""
exec /usr/local/bin/oxgi
