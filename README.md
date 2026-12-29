<img src="identity/lar_logo_name_black.png" alt="LAR" width="50%">

<br>

---

# LAR

**Lar** is Galician for home. It sits next to `home` and `localhost`: the machine where the projects run.

This is a Docker Compose stack of several containers, one local environment for all of them, old projects and new ones. It is meant for working with PHP, Node, and MySQL, among other things. I keep code from about twenty years of work, and I got tired of a different setup for each project. So this one is opinionated: the packages, the versions, and the way a site is laid out are the ones I want. The decisions are mine. The typing was done with AI.

It runs on a Mac. I have not tried it anywhere else. It might work on another machine with a few small changes to the install and the config.

[How to install](INSTALL.md)

## What it does

```mermaid
flowchart LR
  browser --> proxy["proxy · nginx :80"]
  proxy --> apache
  proxy --> nginx
  proxy --> rustApp["Rust app in php container"]
  apache --> phpFpm["PHP-FPM for that version"]
  nginx --> phpFpm
  phpFpm --> services["MySQL · MariaDB · Redis · Elasticsearch · MinIO · Qdrant · Mailpit"]
  rustApp --> services
```

One front nginx looks at the domain and sends the request on. PHP sites go to Apache or to that site's nginx, then to the FPM of the version they asked for. Rust sites skip that middle server: the proxy talks to the app process inside the PHP container. Static HTML sites have no PHP pool.

All of PHP, from 5.6 to 8.6, lives in one machine, with Rust and the Laravel CLI for Rust apps. Around it: MySQL 5.7, MySQL 8, MariaDB 10.11 (`mariadb1011`), MariaDB 11.8 (`mariadb118`), Elasticsearch, MinIO, Redis, Memcached, Qdrant, and Mailpit. Your config and data stay in `data/` when you stop or update.

The PHP machine also has a few extra binaries I usually use. The set is opinionated: the ones I want in `lar shell`, so I do not install them on the Mac. That includes LibreOffice, `unoconv`, and `qpdf`.

## Commands

| Command | What it does |
| --- | --- |
| `lar install` | Checks Docker, the port 80 helper, and the shared folders. Asks before it replaces your files |
| `lar init` | Creates `data/` and the config, only where something is missing |
| `lar up` | Starts the stack. On a Mac it writes the site domains into `/etc/hosts` |
| `lar up [service]` | For example `lar up php`. Starts only that service. It does not change `/etc/hosts`. If a domain is missing, it prints the line to add |
| `lar down` | Stops everything and removes the hosts block. Your data stays |
| `lar down [service]` | For example `lar down php`. Stops only that service. It does not change `/etc/hosts` |
| `lar restart` | Restarts the stack, or one service |
| `lar status` | Shows the containers |
| `lar logs` | Last log lines, or `lar logs php` for one service |
| `lar list` | Sites. Arrows to move, enter opens one |
| `lar shell site1` | zsh in that site, as `web`. `lar -s site1` is the same. `sudo su` gets you root |
| `lar update` | Looks for PHP, Chrome, and tool patches, and asks before applying them |
| `lar help` | Shows the help |

`up`, `down`, `restart`, and `logs` take one service: `proxy`, `apache`, `nginx`, `php`, `mysql57`, `mysql8`, `mariadb1011`, `mariadb118`, `elasticsearch`, `minio`, `redis`, `memcached`, `qdrant`, `mailpit`. `mariadb1011` is MariaDB 10.11. `mariadb118` is MariaDB 11.8. Qdrant listens on `6333` (HTTP) and `6334` (gRPC).

## A new site

Edit `data/config/sites.yaml`, then `lar up`. That rewrites the proxy, Apache or nginx, the PHP pool, and the Rust process list. `init` will not overwrite this file once it has content.

```yaml
sites:
  site1:
    domain: site1.test
    alias:
      - site1.sandbox.test
    path: /absolute/path/to/the/project
    public_path: /absolute/path/to/the/project/public
    php: "8.4"
    server: apache
    node: "20"
    https: true
    xdebug: coverage
    memory_limit: 1536M
  rust1:
    domain: rust1.test
    path: /absolute/path/to/the/rust/project
    public_path: public
    server: rust
    process: server
    node: "22"
```

| Key | What it does |
| --- | --- |
| `domain` | The name you open in the browser, usually `something.test` |
| `alias` | More domains for the same site, one per line under `alias:` |
| `path` | The project folder, an absolute path. `lar shell` opens here |
| `public_path` | What Apache or nginx serve. Absolute, or relative to `path`, like `public`. Skip it and the whole `path` is served |
| `php` | `"5.6"` through `"8.6"`. Skip it and the site is static HTML. Not used with `server: rust` |
| `server` | `apache`, `nginx`, or `rust`. Skip it and you get Apache |
| `process` | Only with `server: rust`. `server` (default) runs the HTTP app. `dev` runs `laravel dev` (server, queue, Vite) |
| `node` | Node for that shell, like `"20"` or `"14.15.0"`. The machine has 14.15.0, 19.1.0, 20.0.0, and 22.21.1. Also used when a Rust site starts with `process: dev` |
| `https` | `true` makes a self-signed cert for the domain and its aliases, and serves it on 443 |
| `xdebug` | `false` off, `true` debug on port 9003, `coverage` for Codeception, `debug,coverage` for both. Not used with `server: rust` |
| `enabled` | `false` leaves the site out |
| `post_max_size` / `upload_max_filesize` | Sets the upload limit for that site on the proxy (and Apache or nginx). Default `64M`. Works with PHP and Rust. Example: `post_max_size: 2048M` |
| any other ini key | Applied only to that site, if that key exists in the ini of its PHP. Example: `memory_limit: 1536M`. Not used with `server: rust` |

## Roadmap

New commands to add:

- `lar backup`
- `lar restore`
- `lar upgrade`

---

<br><br>

<p align="center">
  <img src="identity/lar_logo_white.png" alt="LAR" width="96">
</p>
