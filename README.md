# Huddle Self-Hosted

Huddle is a project and Scrum management app where the work starts in
conversation. A team talks in **huddles**. When someone asks a person to do
something, it becomes a **task** on that person's list. A task can become a
**ticket** on a Scrum board, with story points and a sprint. When GitHub is
connected, branches, pushes and pull requests move the ticket across the
board. An **AI Scrum Master** writes standup drafts and weekly briefs from that
activity.

**Huddle Self-Hosted** runs the complete product on your own server with
Docker. Everything you need is **one file, `install.sh`**, and two public container
images on Docker Hub (`sharmarahu/huddle-runtime` and `sharmarahu/huddle-caddy`).
No source code is shipped. A licence key from your provider unlocks use beyond the
30-day evaluation.

## Install in one command

Requirements: Docker Desktop (macOS, Windows) or Docker Engine 24+ with
Compose v2 (Linux); 2 CPU cores and 2 GB of free memory (4 and 4 GB
recommended); 10 GB of disk; ports **80 and 443** free; Chrome, Edge or Firefox.

```bash
curl -fsSLO https://raw.githubusercontent.com/sharmarahu/huddles.fyi/main/install.sh
bash install.sh --email you@company.com --license HUDDLE1.xxxx
```

Leave out `--license` for a 30-day evaluation (3 companies, 10 seats). The
installer takes 1 to 3 minutes. It:

1. checks Docker, Compose and that ports 80 and 443 are free;
2. creates the install folder `./huddle` (change it with `--dir`) containing
   `compose.yaml`, `.env` (your settings) and `huddle`, a copy of the installer
   that manages the installation;
3. pulls the two images and starts them;
4. waits until Huddle is healthy and prints how to sign in:

```
✓ Huddle is running:  https://huddles.localhost/
  Super user:   you@company.com
  Password:     <generated>
  Sign in at:   https://huddles.localhost/login
  Mailbox:      https://mail.huddles.localhost/   (same email and password)
  Licence:      valid, until 2027-06-30
```

Then:

5. `cd huddle && ./huddle trust-cert`. Do this once per computer, so the
   browser trusts Huddle's certificate. It asks for your computer password.
6. Open **https://huddles.localhost/login** and sign in as the super user.
7. Create the first company: **Global Admin → Organizations → + Create Org**.
   Enter a name and a slug, click **Generate** next to *Subscription ID*, then
   **Create Organization**. The company gets its own address, for example
   `https://acme.huddles.localhost/`.
8. Open the company address and invite people. Until an email provider is set
   in `.env`, invitations land in the mailbox at `https://mail.huddles.localhost/`.

Installer options: `--dir <folder>`, `--domain huddle.example.com` (a real DNS
name with a wildcard record), `--license HUDDLE1.…`, `--demo` (a read-only
sample company at `demo.<domain>`), `--offline` (images loaded with
`docker load`), `--version x.y.z`. Running the installer again on the same
folder keeps your settings and data.

`https://huddles.localhost/` goes straight to the app (`/app`). There is no
public landing page in the self-hosted edition.

### Install with full demo data

Add `--demo` to load **Acme Software**, a complete sample company with users,
huddles and chat history, DMs and AI chats, Scrum boards, sprints and tickets,
initiatives, epics and milestones, retros, standups, canvases and audit events:

```bash
bash install.sh --email you@company.com --demo
```

Or add it later to an existing install (Huddle restarts while it loads):

```bash
cd huddle && ./huddle demo
```

Open **https://demo.huddles.localhost/** (or `https://demo.<your domain>/`). It
signs you in automatically to a read-only product tour, so it needs no
password. The sample company does not count against your licence, and running
`./huddle demo` again does nothing if it is already loaded.

## What runs

A standard install runs **2 containers**. A third is optional.

| # | Container | What it does | Ports |
|---|---|---|---|
| 1 | `runtime` | The whole application: licence check, app, realtime, Scrum Master scheduler, cleanup, one database per company, search, mailbox, backups | 8787, inside Docker only |
| 2 | `caddy` | HTTPS for `<domain>` and every `*.<domain>` company address; forwards to `runtime` | 443 and 80, on `127.0.0.1` by default |
| 3 | `embeddings` (optional) | Offline search embeddings, about 1.5 GB | inside Docker only |

```
$ ./huddle status
SERVICE   IMAGE                          STATUS                   PORTS
caddy     …/huddle-caddy:1.0.0           Up 2 minutes             127.0.0.1:80->80/tcp, 127.0.0.1:443->443/tcp
runtime   …/huddle-runtime:1.0.0         Up 2 minutes (healthy)   8787/tcp
Health:  OK (https://huddles.localhost/)
Licence: valid, until 2027-06-30
```

All data is in Docker volumes: `huddle-data` (every database, uploads, the
mailbox, secrets), `huddle-backups`, `caddy-data` and `caddy-config`
(certificates). The install folder holds only `compose.yaml`, `.env`,
`huddle` and copies of backups.

## Managing Huddle

Run these from the install folder:

| Task | Command |
|---|---|
| Status, health and licence | `./huddle status` |
| Start, stop, restart | `./huddle start` · `./huddle stop` · `./huddle restart` |
| Logs | `./huddle logs` |
| Back up now (daily backups also run automatically) | `./huddle backup` · list: `./huddle backup --list` |
| Restore (replaces all data; a safety backup is taken first) | `./huddle restore backups/<file>.tar.gz` |
| Your own TLS certificate | `./huddle cert fullchain.pem privkey.pem` · back to local: `./huddle cert --internal` |
| Trust the local certificate | `./huddle trust-cert` |
| Licence | `./huddle license` · install or renew: `./huddle license HUDDLE1.…` |
| Sample company | `./huddle demo` |
| Show the sign-in email and password | `./huddle credentials` |
| Upgrade (backs up first) | `./huddle upgrade 1.1.0` |
| Remove Huddle | `./huddle uninstall` (keeps data) · `./huddle uninstall --delete-data` |

Settings are in `.env` (email provider, AI keys, sign-in providers, GitHub
App, memory limit, backup schedule). After a change: `./huddle restart`.

## How work flows through Huddle

```mermaid
flowchart LR
  subgraph H["Huddle chat"]
    M["'@sam can you update the runbook'"]
    MOM["Meeting minutes<br/>(AI, on request)"]
  end
  subgraph T["Tasks"]
    TI["Open task for Sam"]
  end
  subgraph B["Scrum board"]
    D["WEB-12 · Draft"]
    R["Refined → Ready<br/>points, sprint"]
    IP["In progress"]
    TS["Testing"]
    DONE["Completed"]
  end
  subgraph G["GitHub (optional)"]
    PU["Push to branch<br/>WEB-12-runbook"]
    PR["Open pull request"]
    MG["Merge"]
  end
  M -- "automatic" --> TI
  MOM -- "automatic" --> TI
  TI -- "Lift to ticket<br/>(person)" --> D
  D -- "person" --> R
  R -- "person" --> IP
  PU -- "automatic" --> IP
  PR -- "automatic" --> TS
  MG -- "automatic" --> DONE
```

1. **Chat.** Messages in a huddle reach the other members within about 6
   seconds. Typing indicators travel over a WebSocket.
2. **Task.** An @mention that reads as an instruction (*"@sam can you update the
   runbook"*) becomes a task for Sam. Questions, thanks, greetings and *"fyi…"*
   do not. Action items in AI meeting minutes become tasks too.
3. **Tasks list.** Each person sees their open tasks from every huddle they are
   a member of, and can mark them done, reopen or cancel them.
4. **Ticket.** **Lift to ticket** creates a Draft ticket on the chosen board,
   linked back to the task, and closes the task. This step is always made by a
   person.
5. **Plan.** People refine the ticket, set story points (or accept an AI
   suggestion), add it to a sprint and drag it across the board. Starting and
   closing sprints needs a Scrum Master.
6. **GitHub.** A push that names the ticket moves it to **In progress**.
   Opening the pull request moves it to **Testing**. Merging moves it to
   **Completed**, or to the column the team chose. GitHub never moves a ticket
   backwards. When an event could mean more than one ticket, Huddle asks a
   person to confirm instead of moving. Every automatic move can be undone.

Every step, with diagrams, the exact rules and the known limits:
**[docs/PRODUCT-FLOWS.md](docs/PRODUCT-FLOWS.md)**.

## Architecture

```mermaid
flowchart LR
  B["Browser"] -- "HTTPS<br/>domain + *.domain" --> C["caddy<br/>TLS, subdomains"]
  GH["GitHub webhooks<br/>(optional)"] -.-> C
  subgraph RT["huddle-runtime"]
    L["Licence check"] --> W["Application<br/>app · realtime · Scrum Master scheduler · cleanup"]
    W --> P["Local platform services<br/>per-company databases, search,<br/>KV, files, queues, scheduler, mailbox"]
  end
  C --> L
  P --- D[("huddle-data")]
  RT --- K[("huddle-backups")]
  W -. "only if configured" .-> X(("AI providers,<br/>email, GitHub API"))
```

- **Two images.** `huddle-caddy` terminates TLS for the main domain and every
  company subdomain. `huddle-runtime` holds the licence gate, the application
  and its three background workers, and local implementations of every
  platform service they use.
- **One database per company.** Each company has its own subdomain, its own
  SQLite database and its own search index.
- **No phone-home.** The images make outbound calls only for the integrations
  an administrator configures.

Details: [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md).

## Documentation

| Document | For |
|---|---|
| [docs/ADMIN-GUIDE.md](docs/ADMIN-GUIDE.md) | Administrators: requirements, licence, roles, TLS, backup and restore, upgrade, offline install, email, AI, security |
| [docs/PRODUCT-FLOWS.md](docs/PRODUCT-FLOWS.md) | What the product does, step by step, with diagrams |
| [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) | Containers, data, request flow, upgrades, backups, licensing |
| [docs/SECURITY.md](docs/SECURITY.md) | Vulnerability scans and hardening |

## Licensing

Huddle Self-Hosted is proprietary software. The images and the installer are
free to download and evaluate for 30 days; continued use requires a licence
agreement and licence key. Reverse engineering and redistribution are not
permitted.
