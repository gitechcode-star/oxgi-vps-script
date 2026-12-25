#!/usr/bin/env bash
set -Eeuo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
INSTALLER="$SCRIPT_DIR/install.sh"

if [[ $EUID -ne 0 ]]; then
    echo "[ERROR] Ejecuta este actualizador como root (usa sudo bash update.sh)."
    exit 1
fi
if [[ ! -s "$INSTALLER" ]]; then
    echo "[ERROR] No se encontro install.sh en el paquete descargado."
    exit 1
fi
if [[ ! -s /etc/oxgi/domain.conf ]]; then
    echo "[ERROR] OXGI no tiene un dominio instalado; ejecuta install.sh para una instalacion nueva."
    exit 1
fi

echo "Actualizando servicios, puertos, archivos OXGI y certificado SSL..."
exec bash "$INSTALLER" --update
