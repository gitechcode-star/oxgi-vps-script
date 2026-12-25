#!/usr/bin/env python3
"""WebSocket-to-local-SSH bridge used behind the OXGI Nginx proxy."""

import argparse
import base64
import hashlib
import os
import select
import socket
import sys
import threading

LISTEN_HOST = "127.0.0.1"
LISTEN_PORT = 2090
SSH_HOST = "127.0.0.1"
SSH_PORT = 22
WS_GUID = "258EAFA5-E914-47DA-95CA-C5AB0DC85B11"
MAX_FRAME = 1024 * 1024
TCP_KEEPALIVE_IDLE = 30
TCP_KEEPALIVE_INTERVAL = 10
TCP_KEEPALIVE_COUNT = 3


def ws_frame(payload, opcode=2):
    size = len(payload)
    head = bytearray([0x80 | opcode])
    if size < 126:
        head.append(size)
    elif size < 65536:
        head.append(126)
        head.extend(size.to_bytes(2, "big"))
    else:
        head.append(127)
        head.extend(size.to_bytes(8, "big"))
    return bytes(head) + payload


def decode_frames(buffer):
    frames = []
    offset = 0
    while len(buffer) - offset >= 2:
        first, second = buffer[offset], buffer[offset + 1]
        fin = bool(first & 0x80)
        opcode = first & 0x0F
        masked = bool(second & 0x80)
        size = second & 0x7F
        pos = offset + 2
        if size == 126:
            if len(buffer) < pos + 2:
                break
            size = int.from_bytes(buffer[pos:pos + 2], "big")
            pos += 2
        elif size == 127:
            if len(buffer) < pos + 8:
                break
            size = int.from_bytes(buffer[pos:pos + 8], "big")
            pos += 8
        if size > MAX_FRAME:
            raise ValueError("WebSocket frame exceeds limit")
        if masked:
            if len(buffer) < pos + 4 + size:
                break
            mask = buffer[pos:pos + 4]
            pos += 4
            payload = bytes(value ^ mask[i % 4] for i, value in enumerate(buffer[pos:pos + size]))
        else:
            if len(buffer) < pos + size:
                break
            payload = bytes(buffer[pos:pos + size])
        frames.append((fin, opcode, payload))
        offset = pos + size
    return frames, buffer[offset:]


class Client(threading.Thread):
    def __init__(self, sock, peer):
        super().__init__(daemon=True)
        self.client = sock
        self.peer = peer
        self.ssh = None
        self.session_map = None
        self._tune_socket(self.client)

    @staticmethod
    def _tune_socket(sock):
        # Disable Nagle on the interactive SSH stream to reduce keystroke and
        # small-packet latency. TCP still retransmits lost segments as usual.
        sock.setsockopt(socket.IPPROTO_TCP, socket.TCP_NODELAY, 1)
        sock.setsockopt(socket.SOL_SOCKET, socket.SO_KEEPALIVE, 1)
        # Probe idle tunnel sockets before common NAT and firewall idle timers
        # expire. These probes carry no SSH or HTTP payload data.
        keepalive_options = (
            ("TCP_KEEPIDLE", TCP_KEEPALIVE_IDLE),
            ("TCP_KEEPINTVL", TCP_KEEPALIVE_INTERVAL),
            ("TCP_KEEPCNT", TCP_KEEPALIVE_COUNT),
        )
        for option_name, value in keepalive_options:
            option = getattr(socket, option_name, None)
            if option is not None:
                sock.setsockopt(socket.IPPROTO_TCP, option, value)

    def run(self):
        try:
            self.bridge()
        except (OSError, ValueError, IndexError) as error:
            print(f"[ERROR] bridge {self.peer[0]}: {error}", file=sys.stderr, flush=True)
        finally:
            for sock in (self.client, self.ssh):
                if sock:
                    try:
                        sock.close()
                    except OSError:
                        pass
            if self.session_map:
                try:
                    os.unlink(self.session_map)
                except FileNotFoundError:
                    pass
                except OSError as error:
                    print(f"[WARN] could not remove session map: {error}", flush=True)

    def _register_session_ip(self, client_ip):
        if not self.ssh:
            return
        backend_port = str(self.ssh.getsockname()[1])
        if not backend_port.isdigit():
            return
        directory = "/run/oxgi/ws-sessions"
        os.makedirs(directory, mode=0o700, exist_ok=True)
        self.session_map = os.path.join(directory, backend_port)
        with open(self.session_map, "w", encoding="ascii") as session_file:
            session_file.write(client_ip + "\n")
        os.chmod(self.session_map, 0o600)

    def bridge(self):
        request = bytearray()
        while b"\r\n\r\n" not in request and len(request) < 16384:
            chunk = self.client.recv(4096)
            if not chunk:
                return
            request.extend(chunk)
        boundary = request.find(b"\r\n\r\n")
        if boundary < 0:
            self.client.sendall(b"HTTP/1.1 431 Request Header Fields Too Large\r\n\r\n")
            return

        header_block = bytes(request[:boundary]).decode("latin-1")
        request_line = header_block.split("\r\n", 1)[0]
        request_parts = request_line.split()
        request_method = request_parts[0].upper() if request_parts else ""
        headers = {}
        for line in header_block.split("\r\n")[1:]:
            if ":" in line:
                name, value = line.split(":", 1)
                headers[name.strip().lower()] = value.strip()
        client_ip = headers.get("x-real-ip", "").split(",", 1)[0].strip() or self.peer[0]
        key = headers.get("sec-websocket-key")
        upgrade_tokens = {
            token.strip().lower()
            for token in headers.get("upgrade", "").split(",")
        }
        connection_tokens = {
            token.strip().lower()
            for token in headers.get("connection", "").split(",")
        }
        # Payload clients use many request targets and header combinations. The
        # gateway only needs a valid HTTP request line; switch to framed WebSocket
        # mode when the client actually supplies a complete WebSocket handshake.
        if len(request_parts) == 3:
            request_version = request_parts[2]
            valid_request_line = request_version in ("HTTP/1.0", "HTTP/1.1")
        elif len(request_parts) == 2:
            # HTTP Custom commonly sends payloads such as "PUT /HTTP/1.1".
            # Accept that legacy two-token form as well as ordinary HTTP lines.
            valid_request_line = request_parts[1] in ("/HTTP/1.0", "/HTTP/1.1")
        else:
            valid_request_line = False
        if not request_method.isalpha() or not valid_request_line:
            print(f"[WARN] rejected HTTP payload from {self.peer[0]}", flush=True)
            self.client.sendall(b"HTTP/1.1 400 Bad Request\r\nConnection: close\r\n\r\n")
            return

        upgrade_requested = (
            request_method == "GET"
            and "websocket" in upgrade_tokens
            and "upgrade" in connection_tokens
        )
        # HTTP Custom's legacy payloads can request an Upgrade but omit the
        # RFC 6455 Sec-WebSocket-Key. Nginx only switches to bidirectional
        # tunnel mode after a 101 response, so preserve raw SSH bytes for this
        # legacy form. A complete WebSocket handshake still uses framed mode.
        websocket_mode = upgrade_requested and bool(key)
        raw_upgrade_mode = upgrade_requested and not key
        print(
            f"[INFO] HTTP payload from {self.peer[0]}: method={request_method}, "
            f"websocket={websocket_mode}, raw_upgrade={raw_upgrade_mode}",
            flush=True,
        )

        target = headers.get("x-real-host", f"{SSH_HOST}:{SSH_PORT}")
        try:
            target_port = int(target.rsplit(":", 1)[1]) if ":" in target else SSH_PORT
        except ValueError:
            target_port = -1
        if target_port != SSH_PORT:
            self.client.sendall(b"HTTP/1.1 403 Forbidden\r\nConnection: close\r\n\r\n")
            return

        self.ssh = socket.create_connection((SSH_HOST, SSH_PORT), timeout=10)
        self.ssh.settimeout(None)
        self._tune_socket(self.ssh)
        try:
            self._register_session_ip(client_ip)
        except OSError as error:
            print(f"[WARN] could not record client IP for {self.peer[0]}: {error}", flush=True)
        print(f"[INFO] SSH backend connected for {self.peer[0]}", flush=True)
        if websocket_mode:
            accept = base64.b64encode(hashlib.sha1((key + WS_GUID).encode("ascii")).digest())
            response = (b"HTTP/1.1 101 Switching Protocols\r\n"
                        b"Upgrade: websocket\r\nConnection: Upgrade\r\n"
                        b"Sec-WebSocket-Accept: " + accept + b"\r\n\r\n")
        elif raw_upgrade_mode:
            response = (
                b"HTTP/1.1 101 Switching Protocols\r\n"
                b"Upgrade: websocket\r\n"
                b"Connection: Upgrade\r\n"
                b"\r\n"
            )
            print(
                f"[INFO] sent legacy raw upgrade response to {self.peer[0]}",
                flush=True,
            )
        else:
            # HTTP Custom payloads without a WebSocket handshake expect a
            # proxy-style success response, followed by the unframed SSH stream.
            # Keep the client-facing HTTP socket open: the bytes after this
            # response are the long-lived raw SSH stream. Advertising `close`
            # makes some HTTP Custom clients/proxies tear down the tunnel as
            # soon as they parse the 200 headers.
            response = (
                b"HTTP/1.1 200 Connection established\r\n"
                b"Connection: keep-alive\r\n"
                b"\r\n"
            )
            print(
                f"[INFO] sent HTTP 200 tunnel response to {self.peer[0]} for method={request_method}",
                flush=True,
            )
        self.client.sendall(response)

        incoming = bytearray(request[boundary + 4:])
        if not websocket_mode:
            if incoming:
                self.ssh.sendall(incoming)
            while True:
                readable, _, exceptional = select.select(
                    [self.client, self.ssh], [], [self.client, self.ssh]
                )
                if exceptional:
                    return
                for sock in readable:
                    data = sock.recv(65536)
                    if not data:
                        return
                    destination = self.ssh if sock is self.client else self.client
                    destination.sendall(data)
            
        fragments = bytearray()
        while True:
            readable, _, exceptional = select.select([self.client, self.ssh], [], [self.client, self.ssh])
            if exceptional:
                return
            for sock in readable:
                data = sock.recv(65536)
                if not data:
                    return
                if sock is self.ssh:
                    self.client.sendall(ws_frame(data))
                    continue
                incoming.extend(data)
                frames, remaining = decode_frames(incoming)
                incoming = bytearray(remaining)
                for fin, opcode, payload in frames:
                    if opcode == 8:
                        self.client.sendall(ws_frame(payload[:125], opcode=8))
                        return
                    if opcode == 9:
                        self.client.sendall(ws_frame(payload[:125], opcode=10))
                    elif opcode in (1, 2, 0):
                        fragments.extend(payload)
                        if fin:
                            if fragments:
                                self.ssh.sendall(fragments)
                            fragments.clear()


def main():
    global LISTEN_PORT, SSH_HOST, SSH_PORT
    parser = argparse.ArgumentParser(description="HTTP/WebSocket bridge to a local SSH service")
    parser.add_argument("legacy_listen_port", nargs="?", type=int)
    parser.add_argument("--listen-port", type=int)
    parser.add_argument("--ssh-host", default="127.0.0.1")
    parser.add_argument("--ssh-port", type=int, default=22)
    args = parser.parse_args()
    listen_port = args.listen_port if args.listen_port is not None else args.legacy_listen_port
    listen_port = 2090 if listen_port is None else listen_port
    if not (1 <= listen_port <= 65535 and 1 <= args.ssh_port <= 65535):
        parser.error("ports must be between 1 and 65535")
    LISTEN_PORT = listen_port
    SSH_HOST = args.ssh_host
    SSH_PORT = args.ssh_port
    with socket.socket(socket.AF_INET, socket.SOCK_STREAM) as server:
        server.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
        server.bind((LISTEN_HOST, LISTEN_PORT))
        server.listen(512)
        while True:
            client, peer = server.accept()
            Client(client, peer).start()


if __name__ == "__main__":
    main()
