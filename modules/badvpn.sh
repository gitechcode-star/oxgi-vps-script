
#!/bin/bash
SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/menu-ui.sh"

if [[ $EUID -ne 0 ]]; then
   echo -e "\e[31m[ERROR] Este script debe ejecutarse como root.\e[0m"
   exit 1
fi

GREEN='\033[1;32m'
RED='\033[1;31m'
YELLOW='\033[1;33m'
NC='\033[0m'

BADVPN_PORTS=(7100 7200 7300)

install_badvpn() {
    clear
    echo -e "${GREEN}â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•${NC}"
    echo -e "      INSTALANDO BADVPN (UDPGW)"
    echo -e "${GREEN}â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•${NC}"
    
    apt update -y > /dev/null 2>&1
    apt install -y build-essential binutils git > /dev/null 2>&1
    
    cd /tmp
    rm -rf badvpn
    mkdir badvpn
    cd badvpn
    
    echo -e "${YELLOW}[*] Descargando BadVPN...${NC}"
    git clone https://github.com/ambrop72/badvpn.git . > /dev/null 2>&1
    
    if [[ ! -f "CMakeLists.txt" ]]; then
        echo -e "${RED}[!] Error al descargar BadVPN.${NC}"
        read -p "Presiona ENTER..."
        return 1
    fi
    
    mkdir build
    cd build
    cmake .. -DBUILD_NOTHING_BY_DEFAULT=ON -DBUILD_UDPGW=ON > /dev/null 2>&1
    make > /dev/null 2>&1
    
    if [[ ! -f "udpgw/badvpn-udpgw" ]]; then
        echo -e "${RED}[!] Error al compilar BadVPN.${NC}"
        read -p "Presiona ENTER..."
        return 1
    fi
    
    cp udpgw/badvpn-udpgw /usr/bin/badvpn-udpgw
    chmod +x /usr/bin/badvpn-udpgw
    
    for BADVPN_PORT in "${BADVPN_PORTS[@]}"; do
    cat > "/etc/systemd/system/badvpn-${BADVPN_PORT}.service" << EOF
[Unit]
Description=BadVPN UDP Gateway ${BADVPN_PORT}
After=network.target

[Service]
Type=simple
User=root
ExecStart=/usr/bin/badvpn-udpgw --listen-addr 0.0.0.0:${BADVPN_PORT} --max-clients 500
Restart=always
RestartSec=2

[Install]
WantedBy=multi-user.target
EOF
    done

    systemctl daemon-reload
    for BADVPN_PORT in "${BADVPN_PORTS[@]}"; do
        systemctl enable "badvpn-${BADVPN_PORT}" >/dev/null 2>&1
        systemctl restart "badvpn-${BADVPN_PORT}" || return 1
    done
    
    clear
    echo -e "${GREEN}â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•${NC}"
    echo -e "      ${GREEN}BADVPN INSTALADO EXITOSAMENTE${NC}"
    echo -e "${GREEN}â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•${NC}"
    echo ""
    echo -e "${YELLOW}ðŸ“Œ ConfiguraciÃ³n:${NC}"
    echo -e "  â€¢ Puertos TCP publicos: ${GREEN}7100,7200,7300${NC}"
    echo -e "  â€¢ Max Clientes por servicio: 500"
    echo ""
    read -p "Presiona ENTER para continuar..."
}

restart_service() {
    for BADVPN_PORT in "${BADVPN_PORTS[@]}"; do
        systemctl restart "badvpn-${BADVPN_PORT}"
    done
    echo -e "${GREEN}[OK] BadVPN reiniciado.${NC}"
    read -p "Presiona ENTER..."
}

status_service() {
    clear
    echo -e "${GREEN}â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•${NC}"
    echo -e "        ESTADO DE BADVPN"
    echo -e "${GREEN}â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•${NC}"
    echo ""
    for BADVPN_PORT in "${BADVPN_PORTS[@]}"; do
        if systemctl is-active --quiet "badvpn-${BADVPN_PORT}"; then
            echo -e "${GREEN}â–º 0.0.0.0:${BADVPN_PORT}/tcp ACTIVO${NC}"
        else
            echo -e "${RED}â–º 0.0.0.0:${BADVPN_PORT}/tcp INACTIVO${NC}"
        fi
    done
    echo ""
    read -p "Presiona ENTER..."
}

uninstall_badvpn() {
    read -p "Â¿Desinstalar BadVPN? (s/n): " confirm
    if [[ "$confirm" == "s" || "$confirm" == "S" ]]; then
        for BADVPN_PORT in "${BADVPN_PORTS[@]}"; do
            systemctl disable --now "badvpn-${BADVPN_PORT}" >/dev/null 2>&1 || true
            rm -f "/etc/systemd/system/badvpn-${BADVPN_PORT}.service"
        done
        rm -f /usr/bin/badvpn-udpgw
        rm -rf /tmp/badvpn
        systemctl daemon-reload
        echo -e "${GREEN}[OK] BadVPN desinstalado.${NC}"
    fi
    read -p "Presiona ENTER..."
}

while true; do
    clear
    echo "â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•"
    echo -e "        ${GREEN}BADVPN MANAGER${NC}"
    echo "â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•"
    echo ""
    echo -e "  [1] ${GREEN}Instalar BadVPN${NC}"
    echo -e "  [2] ${YELLOW}Reiniciar Servicio${NC}"
    echo -e "  [3] ${YELLOW}Ver Estado${NC}"
    echo -e "  [4] ${RED}Desinstalar${NC}"
    echo ""
    echo -e "  [0] ${NC}Regresar"
    echo "â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•"
    echo ""
    read -p "Seleccione una opciÃ³n [0-4]: " opt

    case $opt in
        1) install_badvpn ;;
        2) restart_service ;;
        3) status_service ;;
        4) uninstall_badvpn ;;
        0) break ;;
        *) echo -e "${RED}OpciÃ³n invÃ¡lida.${NC}"; sleep 1 ;;
    esac
done
