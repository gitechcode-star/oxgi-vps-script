# OXGI VPS

Panel de administracion para gestionar cuentas SSH, conexiones WebSocket y el panel web local de Nginx.

**Repositorio:** [gitechcode-star/oxgi-vps-script](https://github.com/gitechcode-star/oxgi-vps-script)

## Puertos y protocolos

| **Servicio**      | **Puerto**       | **Protocolo** | **Uso**                                                      |
| ----------------- | ---------------- | ------------- | ------------------------------------------------------------ |
| OpenSSH           | 22               | TCP           | Acceso SSH                                                   |
| Nginx             | 81               | TCP           | Panel web local                                              |
| SSH WebSocket     | 80               | TCP           | HTTP Custom sin TLS                                          |
| SSH SSL WebSocket | 443              | TCP           | HTTP Custom con TLS                                          |
| BadVPN UDPGW      | 7100, 7200, 7300 | TCP           | ReenvÃ­o de trÃ¡fico UDP encapsulado para clientes compatibles |

BadVPN UDPGW queda accesible por TCP en los puertos 7100, 7200 y 7300 para clientes compatibles. El panel Nginx escucha localmente en `127.0.0.1:81`.

## Requisitos

- VPS con Ubuntu Server 20.04, 22.04, 24.04 o 26.04, o Debian, con acceso de administrador (`root` o `sudo`).
- Dominio con un registro DNS **A** apuntando a la direccion IPv4 publica de la VPS.
- Puertos 80 y 443 accesibles durante la instalacion para emitir el certificado SSL.
- Conexion a Internet.

El instalador valida el dominio antes de continuar. Si el dominio tiene un registro AAAA (IPv6), eliminalo para esta configuracion.

## Instalacion

Conectate a la VPS por SSH y ejecuta:

```bash
TMP_DIR="$(mktemp -d)"
curl -fsSL https://github.com/gitechcode-star/oxgi-vps-script/archive/refs/heads/main.tar.gz \
  | tar -xz --strip-components=1 -C "$TMP_DIR"
sudo bash "$TMP_DIR/install.sh"
```

El instalador solicita el dominio y obtiene un certificado publico de Let's Encrypt para ese nombre. Antes de iniciar Nginx valida que el certificado corresponda al dominio, tenga una cadena confiable y no venza en menos de 30 dias. El certificado se instala en `/etc/letsencrypt/live/TU_DOMINIO/` y Nginx lo presenta en `443/TCP`; Certbot queda habilitado para renovarlo automaticamente.

```bash
sudo oxgi
```

## Configurar clientes SSH/WebSocket

En HTTP Custom, HTTP Injector y clientes similares, selecciona el modo SSH sobre WebSocket. Usa el dominio o la IP publica con el puerto `80` para WebSocket sin TLS o `443` para WebSocket con TLS, junto al usuario y contrasena creados en OXGI. Si usas el puerto `443`, configura **SNI/SSL** con el dominio instalado para que coincida con el certificado. El campo `Host` del payload puede ser ese dominio.

Payload recomendado para HTTP Custom:

```text
PUT /HTTP/1.1[crlf]Host: TU_DOMINIO[crlf][crlf]
```

Tambien se admite un GET HTTP estandar:

```text
GET / HTTP/1.1[crlf]Host: TU_DOMINIO[crlf][crlf]
```

Sustituye `TU_DOMINIO` por el dominio configurado. El cliente debe convertir cada `[crlf]` en un salto CRLF. El puente responde `200 Connection established` a payloads HTTP sin Upgrade y despues transporta SSH. Si el cliente solicita `Connection: Upgrade` y `Upgrade: websocket` sin `Sec-WebSocket-Key`, responde `101 Switching Protocols` y conserva el flujo SSH raw. Un handshake RFC 6455 completo, con `Sec-WebSocket-Key`, usa marcos WebSocket y tambien recibe `101`. No uses `HTTP/1.3`.

## Actualizar

Puedes actualizar desde el panel `oxgi`, en la opcion **[10] Actualizar OXGI y aplicar SSL/puertos**. Ese actualizador descarga la version publicada y ejecuta el instalador en modo actualizacion; reconfigura los servicios y valida/renueva el certificado SSL.

```bash
TMP_DIR="$(mktemp -d)"
curl -fsSL https://github.com/gitechcode-star/oxgi-vps-script/archive/refs/heads/main.tar.gz \
  | tar -xz --strip-components=1 -C "$TMP_DIR"
sudo bash "$TMP_DIR/update.sh"
```

El modo de actualizacion vuelve a configurar los servicios y puertos de OXGI. Conserva cuentas, dominio y archivos SSL; valida que el certificado coincida con el dominio y que su cadena sea confiable. Certbot renueva certificados que vencen en menos de 30 dias y vuelve a emitir los que no pasan la validacion.

## Reiniciar la VPS

Para reiniciar, abre `oxgi`, selecciona **[07] Reiniciar VPS** y confirma la accion.

## Licencia

Consulta el archivo `LICENSE` para conocer los terminos de uso.
