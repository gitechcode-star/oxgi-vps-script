#!/usr/bin/env python3
"""WebSocket-to-local-SSH bridge used behind the OXGI Nginx proxy."""

import base64
import hashlib
import select
import socket
import sys
import threading

LISTEN_HOST = "127.0.0.1"
LISTEN_PORT = int(sys.argv[1]) if len(sys.argv) > 1 else 2090
SSH_HOST = "127.0.0.1"
SSH_PORT = 22
WS_GUID = "258EAFA5-E914-47DA-95CA-C5AB0DC85B11"
MAX_FRAME = 1024 * 1024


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
        if not masked:
            raise ValueError("Client WebSocket frames must be masked")
        if len(buffer) < pos + 4 + size:
            break
        mask = buffer[pos:pos + 4]
        pos += 4
        payload = bytes(value ^ mask[i % 4] for i, value in enumerate(buffer[pos:pos + size]))
        frames.append((fin, opcode, payload))
        offset = pos + size
    return frames, buffer[offset:]


class Client(threading.Thread):
    def __init__(self, sock):
        super().__init__(daemon=True)
        self.client = sock
        self.ssh = None
        self._tune_socket(self.client)

    @staticmethod
    def _tune_socket(sock):
        # Disable Nagle on the interactive SSH stream to reduce keystroke and
        # small-packet latency. TCP still retransmits lost segments as usual.
        sock.setsockopt(socket.IPPROTO_TCP, socket.TCP_NODELAY, 1)
        sock.setsockopt(socket.SOL_SOCKET, socket.SO_KEEPALIVE, 1)

    def run(self):
        try:
            self.bridge()
        except (OSError, ValueError, IndexError):
            pass
        finally:
            for sock in (self.client, self.ssh):
                if sock:
                    try:
                        sock.close()
                    except OSError:
                        pass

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
        headers = {}
        for line in header_block.split("\r\n")[1:]:
            if ":" in line:
                name, value = line.split(":", 1)
                headers[name.strip().lower()] = value.strip()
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
        if len(request_parts) != 3 or request_parts[0].upper() != "GET":
            self.client.sendall(b"HTTP/1.1 400 Bad Request\r\nConnection: close\r\n\r\n")
            return

        websocket_mode = (
            bool(key)
            and "websocket" in upgrade_tokens
            and "upgrade" in connection_tokens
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
        if websocket_mode:
            accept = base64.b64encode(hashlib.sha1((key + WS_GUID).encode("ascii")).digest())
            response = (b"HTTP/1.1 101 Switching Protocols\r\n"
                        b"Upgrade: websocket\r\nConnection: Upgrade\r\n"
                        b"Sec-WebSocket-Accept: " + accept + b"\r\n\r\n")
        else:
            # HTTP Custom's payload may request Upgrade without a WebSocket key.
            # In that legacy mode, carry the SSH stream as raw TCP after the 101.
            response = (b"HTTP/1.1 101 Switching Protocols\r\n"
                        b"Upgrade: websocket\r\nConnection: Upgrade\r\n\r\n")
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
    with socket.socket(socket.AF_INET, socket.SOCK_STREAM) as server:
        server.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
        server.bind((LISTEN_HOST, LISTEN_PORT))
        server.listen(512)
        while True:
            client, _ = server.accept()
            Client(client).start()


if __name__ == "__main__":
    main()
