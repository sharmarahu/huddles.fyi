# Security

## Vulnerability scan of 1.0.0 (2026-12-13)

Scanner: Trivy, run on exported image files, with vulnerability and secret
scanners. **No secrets were found in either image.**

| Image | Critical | High | Medium | Low / unknown |
|---|---|---|---|---|
| `huddle-runtime:1.0.0` (Debian 12.15, Node 24) | 1 | 8 | 93 | 105 |
| `huddle-caddy:1.0.0` (Alpine 3.24.4, Caddy 2.11.9) | 0 | 1 | 5 | 3 |

**No critical or high finding that has a fix remains.** The rest have no fix
published yet:

| Image | Package | Finding | Note |
|---|---|---|---|
| runtime | `zlib1g` | CVE-2023-45853 (critical) | In zlib's `minizip` component, which Debian does not build into this package. Very likely a false positive |
| runtime | `gzip`, `libacl1`, `libsystemd0`, `libudev1`, `ncurses-*`, `libtinfo6`, `perl-base` | 8 high | No Debian 12 fix yet. None of these programs runs in the container: it runs only the Huddle application |
| caddy | `go-jose/v3` (compiled into Caddy) | 1 high | No fixed release yet |

## Hardening

| Area | What 1.0.0 does |
|---|---|
| Network | Ports 80 and 443 bind to `127.0.0.1` unless `HUDDLE_BIND_ADDRESS` is changed. The runtime port is reachable only inside Docker, and the application listens only inside the container, behind the licence check |
| Containers | Unprivileged user, read-only root filesystem, every Linux capability dropped (Caddy keeps only the one for ports below 1024), `no-new-privileges`, memory limits, `init`, log rotation |
| Host access | No host folder is mounted. Certificates, backups and restores move through named volumes |
| TLS | Caddy's local CA, or the customer's certificate and key (`./huddle cert`). Caddy's `Server` header is removed |
| Browser | Fonts, icons and chart libraries are served from the image, so pages send no visitor data to public CDNs. The optional in-browser Python runner still loads from its CDN |
| Code | Only compiled code ships: no source files, comments or source maps |
| Licence | Ed25519-signed keys verified offline; a tampered or expired key locks the product (see [ARCHITECTURE.md](ARCHITECTURE.md#licensing)) |
| Mailbox | Requires the super user's sign-in |
| Telemetry | None. Outbound calls happen only for integrations the administrator configures |
| Supply chain | Each image carries an SBOM and build provenance |
