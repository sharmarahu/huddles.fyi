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

## Quick start (about 5 minutes)

### Before you start

- **Docker:** Docker Desktop (macOS, Windows) or Docker Engine 24+ with
  Compose v2 (Linux). Start it before you install.
- **Machine:** 2 CPU cores, 2 GB of free memory and 10 GB of disk (4 cores and
  4 GB recommended). The images are built for x86-64; on an Apple Silicon Mac,
  Docker Desktop runs them through emulation.
- **Ports 80 and 443** free on this computer.
- **Browser:** Chrome, Edge or Firefox.
- **A terminal with `bash` and `curl`:** Terminal on macOS, any Linux shell.

### Step 1: Download the installer

```bash
curl -fsSLO https://raw.githubusercontent.com/sharmarahu/huddles.fyi/main/install.sh
```

### Step 2: Install

Pick **one** of these. Use your own email address: it becomes the **super
user**, the administrator of the whole installation.

**A. With full demo data (recommended for a first look)**

```bash
bash install.sh --email you@company.com --demo
```

**B. Empty, for real use**

```bash
bash install.sh --email you@company.com
```

Add `--license HUDDLE1.xxxx` if you have a licence key. Without one, Huddle
runs as a 30-day evaluation (3 companies, 10 seats).

The installer takes 1 to 3 minutes (a few more with `--demo`). It creates a
folder called `huddle`, downloads the two images, starts them and ends with:

```
✓ Huddle is running:  https://huddles.localhost/
  Super user:   you@company.com
  Password:     <generated>
  Sign in at:   https://huddles.localhost/login
  Mailbox:      https://mail.huddles.localhost/   (same email and password)
  Licence:      evaluation, until 2027-01-12
```

**Copy the password.** You can show it again at any time with
`./huddle credentials` (step 3 explains where to run it).

### Step 3: Trust the certificate (once per computer)

```bash
cd huddle
./huddle trust-cert
```

It asks for your computer password. Then **quit and reopen your browser**.
Without this step the browser shows a security warning for every Huddle page.

### Step 4: Open Huddle

| What | Address | How you sign in |
|---|---|---|
| **Demo company** (only if you used `--demo`) | **https://demo.huddles.localhost/** | Automatically, no password. A read-only tour of *Acme Software*: users, huddles and chat history, DMs, AI chats, a Scrum board with sprints and 180 tickets, roadmap, retros, standups, canvases |
| **Administration** | **https://huddles.localhost/login** | The super-user email and password from step 2 |

The main address goes straight to the app; there is no landing page.

### Step 5: Create your own company

1. Sign in at https://huddles.localhost/login as the super user.
2. Open **Global Admin → Organizations → + Create Org**.
3. Enter a name and a short slug (for example `acme`), click **Generate** next
   to *Subscription ID*, then click **Create Organization**.
4. Open the company's own address, for example **https://acme.huddles.localhost/**,
   and invite your team. Until an email provider is set in `huddle/.env`,
   invitation emails arrive in the built-in mailbox at
   **https://mail.huddles.localhost/**.

Every company gets its own address, its own database and its own search index.

### Add the demo later

If you installed without `--demo`:

```bash
cd huddle
./huddle demo
```

Huddle restarts while it loads (about a minute). Running it again does nothing
if the demo is already there. The demo company does not count against your
licence.

### Installer options

| Option | What it does |
|---|---|
| `--email you@company.com` | The super user's email (default `admin@localhost`) |
| `--demo` | Load the demo company *Acme Software* |
| `--license HUDDLE1.…` | Install a licence key |
| `--domain huddle.example.com` | Use a real domain instead of `huddles.localhost`. It needs DNS records for the domain **and** `*.huddle.example.com` pointing at the server, and a certificate (`./huddle cert`) |
| `--dir <folder>` | Install folder (default `./huddle`) |
| `--version x.y.z` | Install a specific release |
| `--offline` | Use images already loaded with `docker load` (no internet) |

Running the installer again on the same folder keeps your settings and data.

### Troubleshooting

| Problem | Fix |
|---|---|
| `curl: (22) … 404` when downloading | Check the address in step 1 is copied exactly |
| "Port 80 or 443 is in use" | Stop the other web server or Docker container using it, then run the installer again |
| The browser says the connection is not private | Run step 3, then quit and reopen the browser |
| You are sent back to the sign-in page straight away | Your browser has a session from an earlier install. Open Huddle in a private window, or delete the site data for `huddles.localhost` in the browser settings |
| `demo.huddles.localhost` says the address is not available | The demo is not loaded. Run `./huddle demo` in the `huddle` folder |
| Forgot the super-user password | `./huddle credentials` in the `huddle` folder |
| Anything else | `./huddle status` shows what is running; `./huddle logs` shows the application log |

### Start again from zero

```bash
cd huddle
./huddle uninstall --delete-data
cd .. && rm -rf huddle
```

`uninstall --delete-data` asks you to type `DELETE`, then removes every
company and all data inside Docker. Removing the folder also deletes its
`.env` and the backup copies in `huddle/backups`. Then repeat from step 2.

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
