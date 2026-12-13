# Architecture

Huddle Self-Hosted runs the complete Huddle product in two containers on your
own server. It has no dependency on any external platform: every service the
product needs (databases, search, file storage, queues, scheduling, email
capture) runs inside the `runtime` container.

## Containers

```mermaid
flowchart LR
  B[Browser] -- "https :443<br/>huddles.localhost<br/>*.huddles.localhost" --> C
  subgraph host["Docker host"]
    C["caddy<br/>huddle-caddy"] -- "http :8787" --> G
    subgraph R["runtime · huddle-runtime"]
      G["licence check"] --> W["application<br/>app · realtime · Scrum Master scheduler · cleanup"]
      W --> P["local services<br/>databases, search, files, queues, mailbox"]
    end
    R --- V[("huddle-data")]
    R --- K[("huddle-backups")]
    R -. "optional" .-> E["embeddings"]
  end
  R -- "AI, GitHub, sign-in providers, email<br/>(only if configured)" --> I((Internet))
```

| Container | Job | Ports |
|---|---|---|
| **caddy** | HTTPS for the main domain and every `*.<domain>` company address, with its own local certificate authority or your certificate (`./huddle cert`); forwards everything to the runtime | 443, 80 (bound to 127.0.0.1 by default) |
| **runtime** | The licence check, the application, its background jobs, the local services and backups | 8787, inside Docker only |
| **embeddings** (optional) | Offline search embeddings (`BAAI/bge-base-en-v1.5`, 768 dimensions) | inside Docker only |

Neither container mounts host files. Configuration comes from `.env`;
certificates and backups are moved into Docker volumes by `./huddle`. Both
containers run with a read-only root filesystem, all Linux capabilities
dropped (Caddy keeps only the one for ports 80 and 443), `no-new-privileges`, a
memory limit and log rotation.

## Inside the runtime

| Component | What it does |
|---|---|
| Licence check | Lets requests through unless the licence is locked; always answers `/api/health` and `/__huddle/license` |
| Application | Every page and API of the product, on the main domain and on each company address |
| Realtime | WebSocket connections for typing indicators, at `realtime.<domain>` |
| Scrum Master scheduler | Runs every minute: standup drafts, stale-ticket checks, weekly briefs, scheduled messages |
| Cleanup | Hourly retention and purge jobs |
| Mailbox | Keeps every email the app sends, at `mail.<domain>`, until an email provider is configured |
| Backups | Before upgrades, on a schedule and on demand |

## Data

Everything lives in the `huddle-data` volume:

| Contents | Notes |
|---|---|
| The main database | Users, companies, plans, audit trail |
| One database per company | Boards, tickets, huddles, messages, tasks, documents |
| Search index | Per company |
| Uploaded files, mailbox | |
| Generated secrets and the super-user password | Created on first start |
| Release marker and licence state | Which release last wrote the data; evaluation start date |

Backups are kept in a second volume, `huddle-backups`.

Each company gets its own address, its own database and its own search index.

## Request flow

1. The browser opens `https://acme.huddles.localhost/board`. Chrome, Edge and
   Firefox resolve `*.localhost` to 127.0.0.1 without any setup.
2. Caddy terminates TLS and forwards the request to the runtime.
3. The licence check passes it on, unless the licence is locked.
4. `realtime.*` goes to the realtime service, `mail.*` to the mailbox, and
   everything else to the application.
5. The application identifies the company from the address and reads only
   that company's database.

## Outbound connections

Huddle sends no telemetry. It connects out only to services you configure in
`.env` or in a company's settings: AI model providers, an email provider,
sign-in providers (Google, Microsoft, OIDC), GitHub, and optionally Cloudflare
Workers AI for embeddings. Browsers load fonts and libraries from Huddle
itself; only the optional in-browser Python runner loads from a public CDN.

## Versions, upgrades and backups

```mermaid
flowchart TD
  S["Container starts"] --> V{"Release recorded<br/>in /data/VERSION.json"}
  V -- "none (new install)" --> F["Create databases"]
  V -- "same as image" --> C["Check schema, add anything missing"]
  V -- "older than image" --> B["Pre-upgrade backup"] --> U["Add new tables, columns<br/>and indexes to every database"]
  V -- "newer than image" --> X["Refuse to start<br/>(would downgrade the data)"]
  F & C & U --> W["Record the image's release"] --> RUN["Serve"]
```

- Upgrades only **add** tables, columns and indexes, so they are safe to repeat.
- **Backups** are consistent snapshots of every database
  plus the rest of `/data`, packed in a `.tar.gz` with a manifest. They are
  made before each upgrade, on a schedule (`HUDDLE_BACKUP_SCHEDULE`, daily by
  default, keeping `HUDDLE_BACKUP_KEEP`), and on demand with `./huddle backup`.
- **Restore** (`./huddle restore`) makes a safety backup first, stops the stack,
  checks the archive's manifest and release, replaces `/data` and restarts.

## Licensing

A licence is a signed key (`HUDDLE_LICENSE` in `.env`), verified offline
against a public key built into the image. It names the customer, an expiry
date, and the maximum number of companies and seats.

| State | When | Effect |
|---|---|---|
| Evaluation | No licence yet; first 30 days | Full product, up to 3 companies and 10 seats |
| Licensed | Valid key, within its limits | Full product |
| Grace | Expired less than 14 days ago, or over a limit for less than 7 days | Full product; the state and the stop date are logged and shown at `/__huddle/license` |
| Locked | Invalid key, evaluation over, or grace over | Every page shows "licence required"; data is kept and backups still run |

Usage is measured every 5 minutes: companies other than the sample company,
and distinct members other than the super user.
