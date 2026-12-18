#!/bin/bash
if [[ $EUID -ne 0 ]]; then echo "Ejecuta como root"; exit 1; fi
export DEBIAN_FRONTEND=noninteractive
SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/modules/menu-ui.sh"

RED='\033[0;31m'; GREEN='\033[0;32m'; YELLOW='\033[1;33m'; CYAN='\033[0;36m'; NC='\033[0m'

clear
echo -e "${CYAN}╔════════════════════════════════════════════╗${NC}"
echo -e "${CYAN}║      ${GREEN}OXGI VPS INSTALLER${NC}${CYAN}                  ${NC}"
echo -e "${CYAN}╚════════════════════════════════════════════╝${NC}"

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
        echo -e "${RED}[ERROR] No pude consultar la versión remota.${NC}"
    elif [[ "$current_version" == "$latest_version" ]]; then
        echo -e "${GREEN}La versión $current_version ya es la más reciente.${NC}"
    else
        echo -e "Versión de este instalador: ${YELLOW}${current_version}${NC}"
        echo -e "Versión publicada: ${GREEN}${latest_version}${NC}"
        echo "Hay una versión distinta en GitHub. Descarga el repositorio actualizado antes de instalar."
    fi
    read -r -p "Presiona ENTER para volver..."
}

while true; do
    ui_menu_start "OXGI VPS INSTALLER"
    ui_menu_item 1 "Instalar script"
    ui_menu_item 2 "Verificar actualización"
    ui_menu_exit 3 "Cancelar instalación"
    ui_menu_prompt "Opción"
    case "$REPLY" in
        1) break ;;
        2) check_for_update ;;
        3) exit 0 ;;
        *) echo -e "${RED}Opción no válida.${NC}"; sleep 1 ;;
    esac
done

VPS_IPV4=$(get_vps_ipv4) || {
    echo -e "${RED}[ERROR] No pude determinar la IPv4 pública de esta VPS. Revisa su conexión a Internet e inténtalo de nuevo.${NC}"
    exit 1
}

while true; do
    read -r -p "Dominio: " DOMAIN
    if [[ ! "$DOMAIN" =~ ^([a-zA-Z0-9]([a-zA-Z0-9-]{0,61}[a-zA-Z0-9])?\.)+[a-zA-Z]{2,63}$ ]]; then
        echo -e "${RED}[ERROR] Escribe un dominio válido, por ejemplo: vpn.ejemplo.com${NC}"
        continue
    fi

    DOMAIN_IPV4=$(getent ahostsv4 "$DOMAIN" 2>/dev/null | awk '{print $1}' | sort -u)
    DOMAIN_IPV6=$(getent ahostsv6 "$DOMAIN" 2>/dev/null | awk '$1 !~ /^::ffff:/ {print $1}' | sort -u)
    if [[ -n "$DOMAIN_IPV6" ]]; then
        echo -e "${RED}[ERROR] $DOMAIN también tiene registros IPv6 (AAAA). Este instalador requiere que los elimines para usar el dominio solo por IPv4.${NC}"
        continue
    fi
    if [[ "$DOMAIN_IPV4" == "$VPS_IPV4" ]]; then
        echo -e "${GREEN}[OK] $DOMAIN apunta a esta VPS ($VPS_IPV4). Continúa la instalación.${NC}"
        break
    fi

    if [[ -z "$DOMAIN_IPV4" ]]; then
        echo -e "${RED}[ERROR] No encuentro un registro DNS A para $DOMAIN.${NC}"
    else
        echo -e "${RED}[ERROR] $DOMAIN resuelve a: $(echo "$DOMAIN_IPV4" | tr '\n' ' '). Esta VPS usa $VPS_IPV4.${NC}"
    fi
    echo "Configura el registro A para que apunte a $VPS_IPV4; cuando se propague, vuelve a escribir el dominio."
done

mkdir -p /etc/oxgi /usr/local/oxgi/modules /etc/xray
echo "$DOMAIN" > /etc/oxgi/domain.conf

echo -e "${YELLOW}[1/10] Actualizando sistema...${NC}"
apt update -y && apt upgrade -y

echo -e "${YELLOW}[2/10] Instalando paquetes base...${NC}"
apt install -y nginx python3 curl wget unzip jq bc openssl net-tools \
    screen cmake g++ make cron fail2ban vnstat certbot python3-certbot-nginx git ufw openssh-server
mkdir -p /etc/ssh/sshd_config.d
cat > /etc/ssh/sshd_config.d/00-oxgi.conf << 'EOFSSH'
Port 22
PasswordAuthentication yes
EOFSSH
sshd -t || { echo -e "${RED}[ERROR] Configuración SSH inválida.${NC}"; exit 1; }
systemctl enable --now ssh

# Firewall (Lógica Blueblue: Puertos específicos + UDP Custom abierto)
echo -e "${YELLOW}[2.5/10] Configurando Firewall (IPtables/UFW)...${NC}"
ufw --force reset > /dev/null 2>&1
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
ufw allow 7100:7300/tcp
ufw allow 7100:7300/udp
# UDP Custom: Rango completo abierto para que la app cliente pueda enviar UDP crudo
ufw allow 1:65535/udp > /dev/null 2>&1
echo "y" | ufw enable > /dev/null 2>&1

echo -e "${YELLOW}[3/10] Compilando Dropbear 2019.78...${NC}"
cd /root
wget -q https://matt.ucc.asn.au/dropbear/releases/dropbear-2019.78.tar.bz2
tar xjf dropbear-2019.78.tar.bz2
cd dropbear-2019.78
./configure > /dev/null 2>&1
make > /dev/null 2>&1 && make install > /dev/null 2>&1
ln -sf /usr/local/sbin/dropbear /usr/sbin/dropbear

mkdir -p /etc/dropbear
/usr/local/sbin/dropbearkey -t rsa -f /etc/dropbear/dropbear_rsa_host_key > /dev/null 2>&1
/usr/local/sbin/dropbearkey -t dss -f /etc/dropbear/dropbear_dss_host_key > /dev/null 2>&1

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
systemctl daemon-reload && systemctl enable dropbear && systemctl restart dropbear
/usr/local/sbin/dropbear -p 143 -W 65536

echo -e "${YELLOW}[4/10] Instalando Stunnel4...${NC}"
apt install -y stunnel4
mkdir -p /etc/stunnel
openssl req -new -newkey rsa:2048 -days 3650 -nodes -x509 \
    -subj "/C=ID/ST=Jakarta/O=OXGI/CN=localhost" \
    -keyout /etc/stunnel/stunnel.key -out /etc/stunnel/stunnel.crt 2>/dev/null
cat /etc/stunnel/stunnel.crt /etc/stunnel/stunnel.key > /etc/stunnel/stunnel.pem
chmod 600 /etc/stunnel/stunnel.pem

cat > /etc/stunnel/stunnel.conf << EOF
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
FILES="/etc/stunnel/*.conf"
EOF
pkill -9 stunnel4 || true; sleep 2
systemctl enable stunnel4 && systemctl restart stunnel4

echo -e "${YELLOW}[5/10] Instalando BadVPN (7100, 7200, 7300)...${NC}"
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
ExecStart=/usr/bin/badvpn-udpgw --listen-addr 127.0.0.1:${PORT} --max-clients 1000 --max-connections-for-client 10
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
ExecStart=/usr/bin/python3 /usr/local/bin/ws-stunnel 2090
Restart=on-failure
RestartSec=5
[Install]
WantedBy=multi-user.target
EOF
systemctl daemon-reload && systemctl enable ws-stunnel && systemctl restart ws-stunnel

echo -e "${YELLOW}[7/10] Instalando Xray (Lógica Blueblue)...${NC}"
bash -c "$(curl -L https://github.com/XTLS/Xray-install/raw/main/install-release.sh)" @ install > /dev/null 2>&1
UUID=$(cat /proc/sys/kernel/random/uuid)
echo "$UUID" > /etc/oxgi/xray_uuid

# Config.json estándar de Blueblue con routing por Nginx
cat > /etc/xray/config.json << EOFXRAY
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
    listen 80; server_name ${DOMAIN};
    location / { proxy_pass http://127.0.0.1:2090; proxy_http_version 1.1; proxy_set_header Upgrade \$http_upgrade; proxy_set_header Connection \$connection_upgrade; proxy_set_header Host \$host; proxy_buffering off; proxy_read_timeout 1d; proxy_send_timeout 1d; }
    location /vmess { proxy_pass http://127.0.0.1:10000; proxy_http_version 1.1; proxy_set_header Upgrade \$http_upgrade; proxy_set_header Connection \$connection_upgrade; proxy_buffering off; proxy_read_timeout 1d; proxy_send_timeout 1d; }
    location /vless { proxy_pass http://127.0.0.1:10001; proxy_http_version 1.1; proxy_set_header Upgrade \$http_upgrade; proxy_set_header Connection \$connection_upgrade; proxy_buffering off; proxy_read_timeout 1d; proxy_send_timeout 1d; }
    location /trojan { proxy_pass http://127.0.0.1:10002; proxy_http_version 1.1; proxy_set_header Upgrade \$http_upgrade; proxy_set_header Connection \$connection_upgrade; proxy_buffering off; proxy_read_timeout 1d; proxy_send_timeout 1d; }
    location /ss { proxy_pass http://127.0.0.1:10003; proxy_http_version 1.1; proxy_set_header Upgrade \$http_upgrade; proxy_set_header Connection \$connection_upgrade; proxy_buffering off; proxy_read_timeout 1d; proxy_send_timeout 1d; }
}
server {
    listen 443 ssl; server_name ${DOMAIN};
    ssl_certificate /etc/letsencrypt/live/${DOMAIN}/fullchain.pem;
    ssl_certificate_key /etc/letsencrypt/live/${DOMAIN}/privkey.pem;
    ssl_protocols TLSv1.2 TLSv1.3;
    location / { proxy_pass http://127.0.0.1:2090; proxy_http_version 1.1; proxy_set_header Upgrade \$http_upgrade; proxy_set_header Connection \$connection_upgrade; proxy_set_header Host \$host; proxy_buffering off; proxy_read_timeout 1d; proxy_send_timeout 1d; }
    location /vmess { proxy_pass http://127.0.0.1:10000; proxy_http_version 1.1; proxy_set_header Upgrade \$http_upgrade; proxy_set_header Connection \$connection_upgrade; proxy_buffering off; proxy_read_timeout 1d; proxy_send_timeout 1d; }
    location /vless { proxy_pass http://127.0.0.1:10001; proxy_http_version 1.1; proxy_set_header Upgrade \$http_upgrade; proxy_set_header Connection \$connection_upgrade; proxy_buffering off; proxy_read_timeout 1d; proxy_send_timeout 1d; }
    location /trojan { proxy_pass http://127.0.0.1:10002; proxy_http_version 1.1; proxy_set_header Upgrade \$http_upgrade; proxy_set_header Connection \$connection_upgrade; proxy_buffering off; proxy_read_timeout 1d; proxy_send_timeout 1d; }
    location /ss { proxy_pass http://127.0.0.1:10003; proxy_http_version 1.1; proxy_set_header Upgrade \$http_upgrade; proxy_set_header Connection \$connection_upgrade; proxy_buffering off; proxy_read_timeout 1d; proxy_send_timeout 1d; }
}
server { listen 81; server_name 127.0.0.1 localhost; root /home/vps/public_html; location / { index index.html index.htm index.php; try_files \$uri \$uri/ /index.php?\$args; } location ~ \.php\$ { include /etc/nginx/fastcgi_params; fastcgi_pass 127.0.0.1:9000; fastcgi_index index.php; fastcgi_param SCRIPT_FILENAME \$document_root\$fastcgi_script_name; } }
EOF
ln -sf /etc/nginx/sites-available/oxgi /etc/nginx/sites-enabled/
rm -f /etc/nginx/sites-enabled/default
nginx -t > /dev/null 2>&1 && systemctl restart nginx

echo -e "${YELLOW}[9/10] Instalando SSL...${NC}"
systemctl stop nginx
if ! certbot certonly --standalone -d "$DOMAIN" --non-interactive --agree-tos --email "admin@${DOMAIN}"; then
    echo -e "${RED}[ERROR] No se pudo emitir el certificado para ${DOMAIN}. Verifica DNS y puertos 80/443.${NC}"
    exit 1
fi
nginx -t || { echo -e "${RED}[ERROR] Configuración Nginx inválida.${NC}"; exit 1; }
systemctl enable --now nginx

echo -e "${YELLOW}[10/10] Creando módulos OXGI...${NC}"
cat > /etc/fail2ban/jail.local << 'EOF'
[DEFAULT]
bantime = 3600
maxretry = 5
[sshd]
enabled = true
port = 22,109,143
EOF
systemctl enable fail2ban && systemctl restart fail2ban
echo "0 5 * * * /sbin/reboot" | crontab -

install -m 0644 "$SCRIPT_DIR/modules/menu-ui.sh" /usr/local/oxgi/modules/menu-ui.sh

cat > /usr/local/oxgi/modules/oxgi.sh << 'EOFOXGI'
#!/bin/bash
RED='\033[0;31m'; GREEN='\033[0;32m'; YELLOW='\033[1;33m'; CYAN='\033[0;36m'; NC='\033[0m'
source /usr/local/oxgi/modules/menu-ui.sh
while true; do
    clear
    echo -e "${CYAN}╔════════════════════════════════════════════╗${NC}"
    echo -e "${CYAN}║      ${GREEN}OXGI VPS MANAGER${NC}${CYAN}                    ║${NC}"
    echo -e "${CYAN}╚════════════════════════════════════════════╝${NC}"
    echo ""
    echo -e "${CYAN}[01]${NC} SSH/WebSocket Users"
    echo -e "${CYAN}[02]${NC} V2Ray Users"
    echo -e "${CYAN}[03]${NC} Nginx"
    echo -e "${CYAN}[04]${NC} WebSocket"
    echo -e "${CYAN}[05]${NC} Restart All"
    echo -e "${CYAN}[06]${NC} Services Status"
    echo -e "${CYAN}[07]${NC} Active Ports"
    echo -e "${CYAN}[08]${NC} System Info"
    echo ""
    echo -e "${RED}[00]${NC} Exit"
    read -p "Option: " opt
    case $opt in
        1) bash /usr/local/oxgi/modules/users.sh ;;
        2) bash /usr/local/oxgi/modules/v2ray.sh ;;
        3) bash /usr/local/oxgi/modules/nginx.sh ;;
        4) bash /usr/local/oxgi/modules/websocket.sh ;;
        5) systemctl restart nginx ws-stunnel dropbear stunnel4 xray fail2ban; echo -e "${GREEN}Done${NC}"; read -p "ENTER..." ;;
        6) systemctl status nginx ws-stunnel dropbear stunnel4 xray --no-pager -l; read -p "ENTER..." ;;
        7) netstat -tlnp | grep -E ':(22|80|109|143|443|447|777|7100|7200|7300|2090|81)'; read -p "ENTER..." ;;
        8) echo "Uptime:"; uptime; echo; free -h; echo; df -h; read -p "ENTER..." ;;
        0) clear; exit 0 ;;
        *) echo -e "${RED}Invalid${NC}"; sleep 1 ;;
    esac
done
EOFOXGI
chmod +x /usr/local/oxgi/modules/oxgi.sh
ln -sf /usr/local/oxgi/modules/oxgi.sh /usr/local/bin/oxgi

cat > /usr/local/oxgi/modules/users.sh << 'EOFUSERS'
#!/bin/bash
RED='\033[0;31m'; GREEN='\033[0;32m'; YELLOW='\033[1;33m'; CYAN='\033[0;36m'; NC='\033[0m'
source /usr/local/oxgi/modules/menu-ui.sh
DB="/etc/oxgi/ssh_users.db"
mkdir -p /etc/oxgi && touch "$DB"
crear() {
    clear; echo -e "${CYAN}CREAR USUARIO SSH${NC}\n"
    read -p "Usuario: " user
    [[ ! "$user" =~ ^[a-zA-Z0-9_]+$ ]] || [[ ${#user} -lt 3 ]] && { echo -e "${RED}Inválido${NC}"; read -p "ENTER"; return; }
    id "$user" &>/dev/null && { echo -e "${RED}Existe${NC}"; read -p "ENTER"; return; }
    read -p "Password (blank=auto): " pass
    [[ -z "$pass" ]] && pass=$(openssl rand -base64 10 | tr -dc 'a-zA-Z0-9' | head -c8)
    echo -e "\n[1] Minutos [2] Horas [3] Días [4] Meses [5] Años"
    read -p "Unidad: " u
    case $u in 1) m=60;; 2) m=3600;; 3) m=86400;; 4) m=2592000;; 5) m=31536000;; *) echo "Inválido"; return;; esac
    read -p "Cantidad: " c
    [[ ! "$c" =~ ^[0-9]+$ ]] && { echo "Inválido"; return; }
    read -p "Max dispositivos: " dev
    [[ ! "$dev" =~ ^[0-9]+$ ]] && { echo "Inválido"; return; }
    exp=$(date -d "+$((c*m)) seconds" +"%Y-%m-%d %H:%M:%S")
    expd=$(echo "$exp" | cut -d' ' -f1)
    useradd -m -e "$expd" -s /bin/bash "$user"
    echo "$user:$pass" | chpasswd
    echo "${user}:$(date +%s):${exp}:${dev}" >> "$DB"
    echo -e "\n${GREEN}Creado:${NC} $user | Pass: $pass | Exp: $exp | Dev: $dev"
    read -p "ENTER"
}
eliminar() {
    clear; echo -e "${CYAN}ELIMINAR USUARIO${NC}\n"
    read -p "Usuario: " user
    id "$user" &>/dev/null || { echo -e "${RED}No existe${NC}"; read -p "ENTER"; return; }
    userdel -r "$user" 2>/dev/null
    sed -i "/^${user}:/d" "$DB"
    echo -e "${GREEN}Eliminado${NC}"; read -p "ENTER"
}
lista() {
    clear; echo -e "${CYAN}USUARIOS${NC}\n"
    [[ ! -s "$DB" ]] && { echo "Sin usuarios"; read -p "ENTER"; return; }
    printf "%-15s %-25s %-5s\n" "USER" "EXPIRA" "DEV"
    while IFS=':' read -r u t e d; do printf "%-15s %-25s %-5s\n" "$u" "$e" "$d"; done < "$DB"
    read -p "ENTER"
}
online() {
    clear; echo -e "${CYAN}ONLINE${NC}\n"
    who | awk '{print $1}' | sort | uniq -c
    read -p "ENTER"
}
while true; do
    clear; echo -e "${CYAN}USER MANAGER${NC}\n"
    echo "[1] Crear [2] Eliminar [3] Lista [4] Online [0] Salir"
    read -p "Opción: " o
    case $o in 1) crear;; 2) eliminar;; 3) lista;; 4) online;; 0) exit 0;; esac
done
EOFUSERS
chmod +x /usr/local/oxgi/modules/users.sh

# MÓDULO V2RAY CON LÓGICA EXACTA DE BLUEBLUE (Sin saltos de línea en base64)
cat > /usr/local/oxgi/modules/v2ray.sh << 'EOFV2RAY'
#!/bin/bash
RED='\033[0;31m'; GREEN='\033[0;32m'; YELLOW='\033[1;33m'; CYAN='\033[0;36m'; NC='\033[0m'
source /usr/local/oxgi/modules/menu-ui.sh
DOMAIN=$(cat /etc/oxgi/domain.conf)
UUID=$(cat /etc/oxgi/xray_uuid)
DB="/etc/oxgi/v2ray.db"
mkdir -p /etc/oxgi && touch "$DB"

add_vmess() {
    clear; echo -e "${CYAN}VMESS${NC}\n"
    read -p "Nombre: " name; [[ -z "$name" ]] && return
    read -p "Días: " days; [[ ! "$days" =~ ^[0-9]+$ ]] && return
    exp=$(date -d "+$days days" +"%Y-%m-%d")
    echo "${name}:${UUID}:vmess:${exp}" >> "$DB"
    
    # JSON exacto de Blueblue. tr -d '\n' elimina el salto de línea final del base64
    JSON="{\"v\":\"2\",\"ps\":\"$name\",\"add\":\"$DOMAIN\",\"port\":\"443\",\"id\":\"$UUID\",\"aid\":\"0\",\"net\":\"ws\",\"type\":\"none\",\"host\":\"$DOMAIN\",\"path\":\"/vmess\",\"tls\":\"tls\"}"
    B64=$(echo -n "$JSON" | base64 | tr -d '\n')
    
    echo -e "\n${GREEN}$name${NC} - Exp: $exp"
    echo "vmess://$B64"
    read -p "ENTER"
}

add_vless() {
    clear; echo -e "${CYAN}VLESS${NC}\n"
    read -p "Nombre: " name; [[ -z "$name" ]] && return
    read -p "Días: " days; [[ ! "$days" =~ ^[0-9]+$ ]] && return
    exp=$(date -d "+$days days" +"%Y-%m-%d")
    echo "${name}:${UUID}:vless:${exp}" >> "$DB"
    echo -e "\n${GREEN}$name${NC} - Exp: $exp"
    echo "vless://${UUID}@${DOMAIN}:443?encryption=none&security=tls&type=ws&path=/vless&host=${DOMAIN}#${name}"
    read -p "ENTER"
}

add_trojan() {
    clear; echo -e "${CYAN}TROJAN${NC}\n"
    read -p "Nombre: " name; [[ -z "$name" ]] && return
    read -p "Días: " days; [[ ! "$days" =~ ^[0-9]+$ ]] && return
    exp=$(date -d "+$days days" +"%Y-%m-%d")
    echo "${name}:${UUID}:trojan:${exp}" >> "$DB"
    echo -e "\n${GREEN}$name${NC} - Exp: $exp"
    echo "trojan://${UUID}@${DOMAIN}:443?security=tls&type=ws&path=/trojan&sni=${DOMAIN}#${name}"
    read -p "ENTER"
}

add_ss() {
    clear; echo -e "${CYAN}SHADOWSOCKS${NC}\n"
    read -p "Nombre: " name; [[ -z "$name" ]] && return
    read -p "Días: " days; [[ ! "$days" =~ ^[0-9]+$ ]] && return
    exp=$(date -d "+$days days" +"%Y-%m-%d")
    echo "${name}:${UUID}:shadowsocks:${exp}" >> "$DB"
    SS_PASS=$(echo -n "aes-256-gcm:${UUID}" | base64 | tr -d '\n')
    echo -e "\n${GREEN}$name${NC} - Exp: $exp"
    echo "ss://${SS_PASS}@${DOMAIN}:443#${name}"
    read -p "ENTER"
}

lista() {
    clear; echo -e "${CYAN}V2RAY USERS${NC}\n"
    [[ ! -s "$DB" ]] && { echo "Sin usuarios"; read -p "ENTER"; return; }
    printf "%-15s %-15s %-20s\n" "USER" "TYPE" "EXPIRA"
    while IFS=':' read -r n u t e; do printf "%-15s %-15s %-20s\n" "$n" "$t" "$e"; done < "$DB"
    read -p "ENTER"
}

while true; do
    clear; echo -e "${CYAN}V2RAY MANAGER${NC}\n"
    echo "[1] VMESS [2] VLESS [3] TROJAN [4] Shadowsocks [5] Lista [0] Salir"
    read -p "Opción: " o
    case $o in 1) add_vmess;; 2) add_vless;; 3) add_trojan;; 4) add_ss;; 5) lista;; 0) exit 0;; esac
done
EOFV2RAY
chmod +x /usr/local/oxgi/modules/v2ray.sh

cat > /usr/local/oxgi/modules/nginx.sh << 'EOFNGINX'
#!/bin/bash
RED='\033[0;31m'; GREEN='\033[0;32m'; NC='\033[0m'
source /usr/local/oxgi/modules/menu-ui.sh
while true; do
    clear; echo -e "${GREEN}NGINX MANAGER${NC}\n"
    echo "[1] Restart [2] Stop [3] Start [4] Status [5] Test [0] Exit"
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

cat > /usr/local/oxgi/modules/websocket.sh << 'EOFWSMOD'
#!/bin/bash
RED='\033[0;31m'; GREEN='\033[0;32m'; NC='\033[0m'
source /usr/local/oxgi/modules/menu-ui.sh
while true; do
    clear; echo -e "${GREEN}WEBSOCKET MANAGER${NC}\n"
    echo "[1] Restart [2] Stop [3] Start [4] Status [5] Logs [0] Exit"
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

clear
echo -e "${GREEN}══════════════════════════════════════════╗${NC}"
echo -e "${GREEN}   INSTALACIÓN COMPLETADA${NC}"
echo -e "${GREEN}══════════════════════════════════════════╝${NC}"
echo -e "SSH: ${GREEN}22${NC} | WS: ${GREEN}80,443${NC} | Dropbear: ${GREEN}109,143${NC}"
echo -e "Stunnel: ${GREEN}447,777${NC} | BadVPN: ${GREEN}7100-7300${NC}"
echo -e "UDP Custom: ${GREEN}1-65535${NC} | Nginx: ${GREEN}81${NC}"
echo -e "WebSocket: ${GREEN}2090${NC}"
echo ""
echo -e "${YELLOW}Ejecuta:${NC} ${GREEN}oxgi${NC}"
