#!/usr/bin/env python3
# Inside the PHP container, 127.0.0.1 is the container, not the Mac.
# Each published port is forwarded to its own server, for every PHP version.
# The word localhost opens a socket and can only reach one server.

import os
import socket
import threading

# The default socket is what the word localhost opens. It can only reach
# one server: MySQL 5.7. PHP 5.6 uses its own socket, MariaDB 10.11,
# because those sites say localhost and their databases are there.
SOCKETS = (
    ("/var/run/mysqld/mysqld.sock", ("mysql57", 3306)),
    ("/tmp/mysql.sock", ("mysql57", 3306)),
    ("/var/run/lar/mariadb1011.sock", ("mariadb1011", 3306)),
)


def port(name, default):
    raw = os.environ.get(name, "")
    if raw.isdigit():
        return int(raw)
    return default


FORWARDS = (
    (port("LAR_PORT_MYSQL57", 3306), "mysql57", 3306),
    (port("LAR_PORT_MYSQL8", 3307), "mysql8", 3306),
    (port("LAR_PORT_MARIADB1011", 3309), "mariadb1011", 3306),
    (port("LAR_PORT_MARIADB118", 33066), "mariadb118", 3306),
    (port("LAR_PORT_REDIS", 6379), "redis", 6379),
    (port("LAR_PORT_MEMCACHED", 11211), "memcached", 11211),
    (port("LAR_PORT_MINIO", 9000), "minio", 9000),
    (port("LAR_PORT_QDRANT", 6333), "qdrant", 6333),
)


def pipe(src, dst):
    try:
        while True:
            data = src.recv(65536)
            if not data:
                break
            dst.sendall(data)
    except OSError:
        pass
    finally:
        for sock in (src, dst):
            try:
                sock.shutdown(socket.SHUT_RDWR)
            except OSError:
                pass


def handle(client, upstream):
    try:
        remote = socket.create_connection(upstream, 5)
    except OSError:
        client.close()
        return
    left = threading.Thread(target=pipe, args=(client, remote), daemon=True)
    right = threading.Thread(target=pipe, args=(remote, client), daemon=True)
    left.start()
    right.start()
    left.join()
    right.join()
    client.close()
    remote.close()


def serve(listener, upstream):
    while True:
        client, _ = listener.accept()
        threading.Thread(target=handle, args=(client, upstream), daemon=True).start()


def listen_tcp(listen_port, upstream):
    listener = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
    listener.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
    listener.bind(("127.0.0.1", listen_port))
    listener.listen(128)
    serve(listener, upstream)


def listen_unix(path, upstream):
    directory = os.path.dirname(path)
    if directory:
        os.makedirs(directory, exist_ok=True)
    try:
        os.remove(path)
    except FileNotFoundError:
        pass
    listener = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
    listener.bind(path)
    os.chmod(path, 0o777)
    listener.listen(128)
    serve(listener, upstream)


def main():
    threads = []
    seen = set()
    for listen_port, host, remote_port in FORWARDS:
        if listen_port in seen:
            continue
        seen.add(listen_port)
        thread = threading.Thread(
            target=listen_tcp,
            args=(listen_port, (host, remote_port)),
            daemon=True,
        )
        thread.start()
        threads.append(thread)
    for path, upstream in SOCKETS:
        thread = threading.Thread(target=listen_unix, args=(path, upstream), daemon=True)
        thread.start()
        threads.append(thread)
    for thread in threads:
        thread.join()


if __name__ == "__main__":
    main()
