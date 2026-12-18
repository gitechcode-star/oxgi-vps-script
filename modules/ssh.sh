#!/bin/bash
SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/menu-ui.sh"
source /usr/local/oxgi/modules/color.sh
source /usr/local/oxgi/modules/header.sh

# Redirige directamente al gestor completo de usuarios que contiene la lógica SSH avanzada
bash /usr/local/oxgi/modules/users.sh
