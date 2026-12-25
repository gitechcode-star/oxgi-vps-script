#!/usr/bin/env bash
set -Eeuo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
INSTALL_DIR="/usr/local/oxgi"
VERSION_FILE="$INSTALL_DIR/version.conf"

if [[ $EUID -ne 0 ]]; then
    echo "[ERROR] Ejecuta el actualizador como root."
    exit 1
fi

if [[ ! -r "$VERSION_FILE" ]]; then
    echo "[ERROR] No encuentro $VERSION_FILE. Reinstala OXGI con update.sh."
    exit 1
fi

# Read only the repository settings needed to locate the official source.
REPO_URL="$(sed -n 's/^REPO_URL="\([^"]*\)"/\1/p' "$VERSION_FILE" | head -n 1)"
BRANCH="$(sed -n 's/^BRANCH="\([^"]*\)"/\1/p' "$VERSION_FILE" | head -n 1)"
CURRENT_VERSION="$(sed -n 's/^SCRIPT_VERSION="\([^"]*\)"/\1/p' "$VERSION_FILE" | head -n 1)"
REPO_URL="${REPO_URL%.git}"

if [[ -z "$REPO_URL" || -z "$BRANCH" ]]; then
    echo "[ERROR] La configuracion de version no contiene REPO_URL o BRANCH."
    exit 1
fi

TMP_DIR="$(mktemp -d)"
trap 'rm -rf "$TMP_DIR"' EXIT
ARCHIVE="$TMP_DIR/oxgi.tar.gz"
SOURCE_DIR="$TMP_DIR/source"
mkdir -p "$SOURCE_DIR"
ARCHIVE_URL="${REPO_URL}/archive/refs/heads/${BRANCH}.tar.gz"

printf 'Actualizando OXGI desde %s (version local: %s)...\n' "$BRANCH" "${CURRENT_VERSION:-desconocida}"
if command -v curl >/dev/null 2>&1; then
    curl -4fsSL --retry 3 --connect-timeout 10 --max-time 180 "$ARCHIVE_URL" -o "$ARCHIVE"
elif command -v wget >/dev/null 2>&1; then
    wget -4 -q --tries=3 --timeout=30 "$ARCHIVE_URL" -O "$ARCHIVE"
else
    echo "[ERROR] Se requiere curl o wget para descargar la actualizacion."
    exit 1
fi

tar -xzf "$ARCHIVE" --strip-components=1 -C "$SOURCE_DIR"
if [[ ! -s "$SOURCE_DIR/install.sh" || ! -s "$SOURCE_DIR/version.conf" ]]; then
    echo "[ERROR] El paquete descargado no contiene install.sh o version.conf."
    exit 1
fi

NEW_VERSION="$(sed -n 's/^SCRIPT_VERSION="\([^"]*\)"/\1/p' "$SOURCE_DIR/version.conf" | head -n 1)"
printf 'Aplicando configuracion y certificados SSL de OXGI %s...\n' "${NEW_VERSION:-desconocida}"
bash "$SOURCE_DIR/install.sh" --update
