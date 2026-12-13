# Huddle Self-Hosted: administrator guide

Huddle is an AI project and Scrum management app: boards, sprints, tickets,
huddles, messages, canvases, and an AI Scrum Master that runs standups, retros
and sprint planning. Huddle Self-Hosted runs the **complete product on your own server**
with Docker, installed by one file, `install.sh`. One installation serves many companies, and each company gets its
own address and **its own database**.

## Requirements

| | Minimum | Recommended (up to about 500 users) |
|---|---|---|
| CPU | 2 cores | 4 cores |
| Memory | 2 GB free | 4 GB |
| Disk | 10 GB | 50 GB SSD, plus space for backups |
| Software | Docker Engine 24+ with Compose v2 (Linux), or Docker Desktop (macOS, Windows) | |
| Network | Ports 80 and 443 free on the host | A DNS name with a wildcard record (`huddle.example.com` and `*.huddle.example.com`) |

Images are published for `linux/amd64`. Check the release notes for `linux/arm64`.

## Install

The images are public on Docker Hub; your licence key comes from your provider.

```bash
curl -fsSLO https://raw.githubusercontent.com/sharmarahu/huddles.fyi/main/install.sh
bash install.sh --email you@yourcompany.com --license HUDDLE1.…
```

The installer creates the install folder (`./huddle`, or `--dir <folder>`) with
`compose.yaml`, `.env` and `huddle`, the command that manages the
installation. It pulls the images, starts Huddle and prints the address, the
super-user email and a generated password. Then:

1. Trust the local certificate once: `cd huddle && ./huddle trust-cert` (asks
   for your computer password). Or use your own certificate, see [TLS](#tls).
2. Open **https://huddles.localhost/login** in Chrome, Edge or Firefox and sign
   in as the super user.

Options: `--domain huddle.example.com`, `--demo` (adds a read-only sample
company at `demo.<domain>` with full sample data; add it later with
`./huddle demo`), `--offline` (see [Offline install](#offline-install)).
The main address (`https://<domain>/`) opens the app at `/app`; there is no
public landing page.
If the installer reports that a release was not found, check the version
number with your provider (`--version x.y.z`).

## Licence

Without a licence, Huddle runs as a **30-day evaluation** for up to 3 companies
and 10 seats. A licence sets your company and seat limits and the expiry date.

| Situation | What happens |
|---|---|
| Within the licence | Normal operation |
| Licence expired | 14 days' grace, then Huddle pauses |
| More companies or seats than licensed | 7 days' grace, then Huddle pauses |
| Paused | Every page shows "Licence required". **No data is deleted.** Install a licence and restart to continue |

Install or renew: `./huddle license HUDDLE1.…`. Check the status with
`./huddle license` or at `https://<domain>/__huddle/license`.

## Who is who

| Role | What they do | Where |
|---|---|---|
| **Super user** (whoever installed) | Creates companies, sets plans, seats and validity, sees platform health | `https://<domain>` → Global Admin |
| **Company owner / admin** | Invites people, configures the workspace, SSO and the AI Scrum Master | `https://<company>.<domain>/org` |
| **Members** | Boards, tickets, sprints, huddles, messages | `https://<company>.<domain>/app` |

Create a company in **Global Admin → Organizations → + Create Org**: a name, a
slug (it becomes `<slug>.<domain>`), and a subscription ID from the
**Generate** button. People can also start a trial workspace themselves
(`TRIALS_ENABLED`); trials are limited to one per email domain. Each company can connect single sign-on (OIDC) and SCIM
user provisioning from its admin settings.

## TLS

By default Caddy issues certificates from its own local certificate authority.
Run `./huddle trust-cert` on each computer that opens Huddle, or distribute
the exported `huddle-local-ca.crt` through your device management.

To use **your own certificate**, which must cover `<domain>` and `*.<domain>`:

```bash
./huddle cert fullchain.pem privkey.pem   # checks the files, installs them, restarts Caddy
./huddle cert --internal                  # go back to the local certificate authority
```

Run the same command again to replace the certificate before it expires.

If you connect GitHub, GitHub must be able to reach
`https://<domain>/api/github/webhook` from the internet, and the certificate
must be one that GitHub trusts. The local certificate authority is not enough.

To reach Huddle from other machines, set `HUDDLE_DOMAIN` to your DNS name and
`HUDDLE_BIND_ADDRESS=0.0.0.0` in `.env`, then `./huddle restart`.

## Backup and restore

All data lives in the `huddle-data` volume: the main database, one database per
company, search vectors, uploads, the mailbox and the generated secrets.

- **Automatic:** a daily backup goes into the `huddle-backups` volume, and the
  last 7 are kept (`HUDDLE_BACKUP_SCHEDULE`, `HUDDLE_BACKUP_KEEP`).
- **On demand:** `./huddle backup` takes a consistent backup while Huddle
  is running and copies it to `./backups/`. Copy those files off the server,
  **together with `.env`**.
- **Restore:** `./huddle restore backups/<file>.tar.gz` replaces all data
  with the backup. It saves the current data as a `pre-restore` backup first.

Backups contain all company data and secrets: store them encrypted and
access-controlled.

## Upgrade

```bash
./huddle upgrade 1.1.0      # backs up, pulls the new images, restarts, waits until healthy
```

On first start, the new version upgrades the databases in place. It never
removes data. To roll back, restore the backup marked `pre-upgrade` with the
previous version's images. An older version refuses to start on data written
by a newer one.

## Offline install

For servers without internet or Docker Hub access, your provider can supply
`huddle-offline-<version>-<arch>.tar.gz`:

```bash
tar -xzf huddle-offline-<version>-<arch>.tar.gz && cd huddle-offline-<version>
shasum -a 256 -c images.tar.sha256
docker load -i images.tar
bash install.sh --offline --email you@yourcompany.com --license HUDDLE1.…
```

Fonts and browser libraries are served by Huddle itself, so browsers need no
internet access. Two features need outbound internet: AI providers, and the
in-browser Python runner, which loads from a CDN.

## Email

Without an email provider, every message the app sends (verification,
invitations, password resets, notifications) is kept in the **local mailbox**
at `https://mail.<domain>/`. Sign in there with the super-user email and
password. Set `RESEND_API_KEY` in `.env`, then `./huddle restart`, to send real email.

## AI

AI is optional. Either set `DEEPSEEK_API_KEY` in `.env` (it funds the super
user's own workspace), or let each company connect its own model key in
**Settings → Your own AI models** (Anthropic, OpenAI, Google, DeepSeek and
more). For offline search embeddings, run the bundled model:

```bash
docker compose --profile embeddings up -d
# then set HUDDLE_TEI_URL=http://embeddings:80 in .env and: ./huddle restart
```

## Operations

| Task | Command |
|---|---|
| Status, health and licence | `./huddle status` |
| Health (for monitoring) | `https://<domain>/api/health` |
| Logs (JSON lines, rotated automatically) | `./huddle logs` |
| Stop / start / restart | `./huddle stop` / `./huddle start` / `./huddle restart` |
| List backups | `./huddle backup --list` |
| Remove Huddle, keeping data | `./huddle uninstall` |
| Remove Huddle **and all data** | `./huddle uninstall --delete-data` |

## Security

- Ports 80 and 443 listen on `127.0.0.1` until you set `HUDDLE_BIND_ADDRESS`.
  The application port is reachable only inside Docker.
- Containers run with a read-only filesystem, no added privileges and all Linux
  capabilities dropped. The application runs as an unprivileged user.
- Huddle sends no telemetry. It connects out only to the services you configure
  (AI providers, email, SSO, GitHub).
- Keep `.env` and backups private: they hold your licence and secrets, and
  backups hold all company data.
