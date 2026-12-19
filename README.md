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

### Puertos y protocolos principales

| Servicio | Puerto | Protocolo | Uso |
| --- | ---: | --- | --- |
| OpenSSH | 22 | TCP | Acceso SSH |
| Nginx | 81 | TCP | Panel web local |
| SSH WebSocket | 80 | TCP | HTTP Custom sin TLS |
| SSH SSL WebSocket | 443 | TCP | HTTP Custom con TLS |
| BadVPN UDPGW | 7100, 7200, 7300 | UDP | Reenvío UDP para clientes compatibles |

## Requisitos

- VPS con Ubuntu Server 20.04, 22.04, 24.04 o 26.04, o Debian, y acceso de administrador (`root` o `sudo`).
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

## Configurar HTTP Custom (SSH WebSocket)

En la conexión SSH usa el dominio o la IP pública con el puerto `80` (WebSocket) o `443` (SSL WebSocket), seguido del usuario y la contraseña creados en OXGI. Si conectas por IP al puerto `443`, configura **SNI/SSL** con el dominio instalado en la VPS para que coincida con el certificado. El campo `Host` del payload puede ser ese mismo dominio.

Payload básico compatible:

```text
GET / HTTP/1.1[crlf]Host: TU_DOMINIO[crlf][crlf]
```

Sustituye `TU_DOMINIO` por el dominio configurado en la instalación. HTTP Custom debe convertir cada `[crlf]` en un salto CRLF. El puente acepta solicitudes `GET` con distintos paths y combinaciones de cabeceras. Para negociar WebSocket estándar, añade `Connection: Upgrade` y `Upgrade: websocket`; sin ellas usa un flujo TCP directo hacia SSH. La solicitud debe seguir siendo HTTP válida para que Nginx la procese; por ejemplo, `HTTP/1.3` no es una versión válida.

## Actualizar

Para actualizar el sistema, reconfigurar los servicios y puertos de OXGI y conservar los datos existentes, descarga la version publicada y ejecuta update.sh:

```bash
TMP_DIR="$(mktemp -d)"
curl -fsSL https://github.com/gitechcode-star/oxgi-vps-script/archive/refs/heads/main.tar.gz \
  | tar -xz --strip-components=1 -C "$TMP_DIR"
sudo bash "$TMP_DIR/update.sh"
```

El modo de actualizacion vuelve a configurar los servicios y puertos de OXGI. Conserva las cuentas SSH y V2Ray, el dominio, el UUID de Xray, los archivos del certificado y las reglas personalizadas del firewall; vuelve a agregar las reglas requeridas por OXGI. El certificado se renueva solo si vence en menos de 30 dias.



## Reiniciar la VPS

El sistema no programa reinicios automáticos. Para reiniciar, abre el menú `oxgi`, selecciona **[09] Reiniciar VPS** y confirma la acción.

## Licencia

Consulta el archivo `LICENSE` del repositorio para conocer los términos de uso.
