# OXGI VPS

Panel de administración para servicios de VPS, desarrollado en Bash. Permite gestionar usuarios SSH/WebSocket, V2Ray/Xray y servicios de red desde un menú interactivo.

**Repositorio:** [gitechcode-star/oxgi-vps-script](https://github.com/gitechcode-star/oxgi-vps-script)

## Funciones

- Administración de usuarios SSH y WebSocket.
- Gestión de perfiles VMess, VLESS, Trojan y Shadowsocks.
- Control de Nginx y WebSocket.
- Consulta del estado de servicios, puertos y recursos del sistema.
- Reinicio de la VPS desde el menú, con confirmación explícita.
- Entrada automática al menú al finalizar la instalación.

## Requisitos

- VPS con Debian o Ubuntu y acceso de administrador (`root` o `sudo`).
- Dominio con un registro DNS **A** apuntando a la dirección IPv4 pública de la VPS.
- Puertos 80 y 443 accesibles durante la instalación para emitir el certificado SSL.
- Conexión a Internet.

El instalador valida el dominio antes de continuar. Si el dominio tiene un registro AAAA (IPv6), elimínalo para esta configuración.

## Instalación

Conéctate a la VPS por SSH y ejecuta:

```bash
TMP_DIR="$(mktemp -d)"
curl -fsSL https://github.com/gitechcode-star/oxgi-vps-script/archive/refs/heads/main.tar.gz \
  | tar -xz --strip-components=1 -C "$TMP_DIR"
sudo bash "$TMP_DIR/install.sh"
```

El instalador solicitará el dominio y configurará los servicios y el certificado SSL. Al completar el proceso, abrirá el menú de OXGI automáticamente. También puedes volver a abrirlo en cualquier momento con:

```bash
sudo oxgi
```

## Actualizar

Para aplicar la versión publicada más reciente, descarga y ejecuta de nuevo el instalador con los comandos de la sección [Instalación](#instalación).

> **Antes de actualizar:** la instalación completa vuelve a configurar el firewall y genera un UUID nuevo para Xray/V2Ray. Los perfiles existentes pueden dejar de funcionar y las reglas personalizadas del firewall pueden perderse.

## Reiniciar la VPS

El sistema no programa reinicios automáticos. Para reiniciar, abre el menú `oxgi`, selecciona **[09] Reiniciar VPS** y confirma la acción.

## Licencia

Consulta el archivo `LICENSE` del repositorio para conocer los términos de uso.
