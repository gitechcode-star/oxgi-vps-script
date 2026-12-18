# OXGI VPS Script

Panel Bash para administrar SSH/WebSocket, V2Ray/Xray, Nginx, BadVPN y otros servicios de VPS.

Repositorio: <https://github.com/gitechcode-star/oxgi-vps-script>

## Instalación

Ejecuta en una VPS nueva. Descarga el repositorio completo porque el instalador también necesita los archivos de `modules/`.

```bash
set -euo pipefail
TMP_DIR="$(mktemp -d)"
curl -fsSL https://github.com/gitechcode-star/oxgi-vps-script/archive/refs/heads/main.tar.gz | tar -xz --strip-components=1 -C "$TMP_DIR"
sudo bash "$TMP_DIR/install.sh"
```

El instalador pedirá el dominio y esperará hasta que su registro A apunte a la IPv4 pública de la VPS.

## Actualización completa

Vuelve a descargar la versión más reciente y ejecuta el instalador para reaplicar los servicios, puertos y protocolos:

```bash
set -euo pipefail
TMP_DIR="$(mktemp -d)"
curl -fsSL https://github.com/gitechcode-star/oxgi-vps-script/archive/refs/heads/main.tar.gz | tar -xz --strip-components=1 -C "$TMP_DIR"
sudo bash "$TMP_DIR/install.sh"
```

La actualización completa vuelve a configurar el firewall y genera un UUID nuevo para Xray/V2Ray; los perfiles de conexión existentes pueden dejar de funcionar y las reglas de firewall personalizadas pueden perderse.
