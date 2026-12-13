# How Huddle is used, end to end

This page follows one piece of work through the product: from a sentence in a
huddle, to a task, to a ticket on a Scrum board, to a pull request that moves
the ticket. Each step describes what the application does today. Where a step
is manual, or depends on something being configured, the page says so.

Statuses on a board are **Draft → Refined → Ready → In progress → Testing →
Pending → Completed**. A board can also show a simpler four-column view of the
same statuses.

## The whole journey

```mermaid
flowchart LR
  subgraph H["1 · Huddle (chat)"]
    M["Message:<br/>'@sam update the runbook'"]
    MOM["Generate minutes<br/>(AI, on request)"]
  end
  subgraph T["2 · Tasks"]
    TI["Open task<br/>assigned to Sam"]
  end
  subgraph B["3 · Scrum board"]
    D["Ticket WEB-12<br/>status Draft"]
    R["Refined / Ready<br/>story points, sprint"]
    IP["In progress"]
    TS["Testing"]
    DONE["Completed<br/>(or the team's merge setting)"]
  end
  subgraph G["4 · GitHub (optional)"]
    BR["Branch WEB-12-runbook"]
    PU["Push a commit"]
    PR["Open pull request"]
    MG["Merge pull request"]
  end

  M -- "instruction-shaped @mention<br/>(automatic)" --> TI
  MOM -- "each action item<br/>(automatic)" --> TI
  TI -- "Lift to ticket<br/>(a person clicks)" --> D
  D -- "a person edits / drags" --> R
  R -- "a person drags" --> IP
  BR -. "recorded only" .-> D
  PU -- "automatic" --> IP
  PR -- "automatic" --> TS
  MG -- "automatic" --> DONE
```

Solid arrows labelled *automatic* happen without anyone touching the board.
Every other move is made by a person.

## 1. Chatting in a huddle

A **huddle** is a group conversation inside a company workspace. A person
creates it, gives it a title and chooses who is in it. The people chosen become
its members. Anyone else who posts in it is added as a member automatically.

```mermaid
sequenceDiagram
  autonumber
  participant A as Alex's browser
  participant P as Huddle app
  participant DB as Company database
  participant S as Sam's browser
  A->>P: Send message (HTTPS)
  P->>DB: Store message, add Alex as member
  P->>DB: Resolve @mentions, store mention, create task if it is an instruction
  P-->>A: OK + "tasks created" list
  Note over A: Toast: "Task created for Sam — see Tasks."
  loop every 6 seconds while the huddle is open
    S->>P: Any messages newer than the last one shown?
    P-->>S: New messages
  end
  A--)S: "typing…" indicator over a WebSocket (best effort)
```

- Messages are sent and fetched over ordinary HTTPS requests. The WebSocket
  carries **typing indicators only**. If it fails, chat keeps working without
  them.
- Other members see a new message within about 6 seconds, while the huddle is
  open and the browser tab is visible.
- **The AI assistant is off in a new huddle.** It can be switched on per huddle,
  or asked a single question with `@AI`. AI also needs a model key (see
  [AI and email](#7-what-needs-configuring)).

## 2. From a message to a task

### 2a. An @mention that reads as an instruction

When a message names a person, the server looks the name up among the huddle's
members and the company's members. Each match gets a mention notification.
The server then decides whether the text is an **instruction** to that person:

```mermaid
flowchart TD
  A["Message mentions @sam"] --> Q{"Contains '?'"}
  Q -- yes --> N1["No task<br/>(a question asks for an answer)"]
  Q -- no --> L{"Text after @sam<br/>over 200 characters?"}
  L -- yes --> N2["No task"]
  L -- no --> S["Strip polite openers:<br/>please, can you, could you,<br/>need you to, when you can…"]
  S --> W{"First word is a greeting<br/>or reply? thanks, hi, ok,<br/>great, done, sorry…"}
  W -- yes --> N3["No task"]
  W -- no --> I{"Starts as information?<br/>fyi, heads up, I…, we…,<br/>it's…, there is…"}
  I -- yes --> N4["No task"]
  I -- no --> E{"At least 3 letters left?"}
  E -- no --> N5["No task"]
  E -- yes --> T["Task for Sam:<br/>'Update the runbook'<br/>priority medium, no due date"]
```

| Message | Result |
|---|---|
| `@sam can you update the runbook` | Task for Sam: *Update the runbook* |
| `@priya please review the deploy doc by Friday` | Task for Priya: *Review the deploy doc by Friday* (the date stays in the text; no due date is set) |
| `@sam thanks!` | Mention only |
| `@sam is the deploy done?` | Mention only (a question) |
| `@sam fyi the build is green` | Mention only (information) |
| `@sam @priya update the runbook` | One task each for Sam and Priya |

The sender sees a confirmation (*Task created for Sam — see Tasks*). A
message that only produced a mention shows no confirmation.

### 2b. Action items from meeting minutes

A huddle member can ask for **minutes of the meeting**. This uses the AI model:
it summarises the conversation and lists action items with an owner, priority
and deadline. The minutes are emailed, and **each action item is stored as a
task**. An owner is linked to a person only when the name matches exactly one
member of the huddle. Otherwise the task keeps the name with no assignee.

## 3. The Tasks list

**Tasks** shows the signed-in person's **open** tasks from every huddle in the
current workspace, newest first, with the huddle each one came from. Any
member of that huddle can mark a task **done**, **reopen** it or **cancel** it.
The list records who did it and when.

> **Known limitation, confirmed on release 1.0.0:** a task appears in a person's
> Tasks list only while they are a **member of the huddle it came from**. Names
> are resolved against the whole company, so mentioning someone who is not in
> the huddle still creates their task and their mention notification. But the
> task stays out of their Tasks list until they join that huddle.

## 4. Lifting a task to a ticket

A task becomes a ticket only when a person clicks **Lift to ticket** in Tasks.
Nothing is lifted automatically.

```mermaid
sequenceDiagram
  autonumber
  actor U as Sam
  participant UI as Tasks page
  participant API as Huddle app
  participant DB as Company database
  U->>UI: Lift to ticket
  UI->>API: List boards I can see
  API-->>UI: Boards
  U->>UI: Choose board, edit title, choose priority
  UI->>API: Create ticket (links the task id)
  API->>API: Check board access
  API->>DB: Insert ticket WEB-12, status Draft,<br/>assignee = task's assignee
  API->>DB: Mark the task done, store link to WEB-12
  API-->>UI: Ticket created
  API--)U: Email to assignee / reporter, audit record
```

- The ticket ID uses the board's prefix and the next number (for example
  `WEB-12`).
- The new ticket starts in **Draft**, outside any sprint, with **no story
  points**. The description records the huddle it came from.
- The task leaves the open list because the ticket now tracks the work. It can
  still be found under *Show completed*, with a chip linking to the ticket.
- If no board exists yet, the dialog says so and links to the board page.

Tickets can also be created directly on the board, from a standup blocker, or
by importing a Jira, Linear or Asana CSV export.

## 5. Planning: story points, sprints, statuses

```mermaid
stateDiagram-v2
  direction LR
  [*] --> Draft: created or lifted
  Draft --> Refined: person
  Refined --> Ready: person
  Ready --> In_progress: person, or a push on GitHub
  In_progress --> Testing: person, or a pull request opened
  Testing --> Pending: person, or a merge (if the team chose Pending)
  Testing --> Completed: person, or a merge (default)
  Pending --> Completed: person
  Completed --> [*]
  note right of Draft
    A person can drag a ticket to any column,
    forwards or backwards.
    GitHub signals only ever move forwards.
  end note
```

- **Story points** are set by a person on the ticket (0 to 99). **Suggest
  estimate** asks the AI model for one of 1, 2, 3, 5 or 8. If the model gives
  no usable answer, it falls back to 3, or 5 for long titles. The suggestion is
  saved only when a person clicks **Apply**, which also leaves a comment from
  the Scrum Master on the ticket.
- **Sprints:** tickets are added to a sprint from the board. Starting or
  completing a sprint, locking its scope and setting column WIP limits need a
  **Scrum Master**, board owner or company admin. A board has at most one
  active sprint. When a sprint starts, its committed points and tickets are
  recorded, so later scope changes are reported honestly.
- **A move made by a person** is written to the audit log and the ticket's
  activity. It emails the assignee and reporter, and runs the board's
  automation rules for the new status (assign, set priority, add label, clear
  flag).
- **A move made by GitHub** is written to the audit log and the ticket's
  activity with an **Undo** record. It sends no status email and runs no
  automation rules. If the company turns on progress comments, the Scrum Master
  adds one comment to the ticket summarising the GitHub activity since the
  last one. It does this only when the ticket actually moves, not on every
  commit.
- Either way, entering In progress records the start time and entering
  Completed records the finish time. These two times drive the cycle-time
  reports.

## 6. GitHub moves the ticket

A company admin connects GitHub by installing the Huddle GitHub App on their
organisation. Huddle reads **metadata only**: branch names, commit messages,
pull-request titles and descriptions, changed-file **paths**, reviews and CI
results. It never reads file contents or diffs.

A ticket is matched when its ID (for example `WEB-12`, using a prefix one of
the company's boards uses) appears in a branch name, a commit message, or a
pull request's title or description.

```mermaid
flowchart TD
  subgraph GH["GitHub event"]
    C["Branch created"]
    P["Push"]
    O["Pull request opened,<br/>reopened or ready for review<br/>(not a draft)"]
    MG["Pull request merged"]
    X["Pull request closed<br/>without merge"]
    RV["Review submitted,<br/>CI finished"]
  end
  C --> REC["Recorded on the ticket's<br/>activity only"]
  X --> REC
  RV --> REC
  P --> W1["Wants: In progress"]
  O --> W2["Wants: Testing"]
  MG --> W3["Wants: the team's merge setting<br/>Completed (default), Pending or Testing"]
  W1 & W2 & W3 --> F{"Is that further along<br/>than the ticket is now?"}
  F -- no --> NO["No change<br/>(never moves a ticket backwards)"]
  F -- yes --> ONE{"Event names exactly<br/>one ticket?"}
  ONE -- yes --> MOVE["Move the ticket<br/>+ undo record + audit"]
  ONE -- no --> CHIP["'Looks in progress — confirm?'<br/>chip on each ticket, 7 days"]
  CHIP -- "person confirms" --> MOVE2["Move the ticket"]
  CHIP -- "person dismisses" --> NO2["No change"]
  MOVE -- "person clicks Undo" --> BACK["Back to the previous status<br/>(refused if someone moved it since)"]
```

So, for the question *"when a pull request is created, does the ticket go to
In progress?"*: a **push** to a branch named for the ticket moves it to **In
progress**. **Opening the pull request** moves it to **Testing**, which is
treated as "in review". Merging moves it to the team's merge setting.

**Commits that name no ticket.** Most commits don't. Huddle then compares the
commit's wording and the folders it touches with open tickets. No AI model is
used for this. A clear winner is linked and can move the ticket; a close call
only gets a confirm chip. A company can also turn on a meaning-based match,
which uses embeddings and costs credits. It only ever produces a confirm chip,
never a move.

GitHub user names are linked to Huddle people automatically when a commit
author's email matches a Huddle account. That link is what puts the work into
the person's standup draft.

## 7. What the Scrum Master does on its own

A scheduler runs every minute. It does three things, with no AI model involved,
so it costs nothing and never invents a number:

| Ritual | What it produces |
|---|---|
| **Standup draft** | Each person's *Yesterday / Today / Blockers*, built from their last 24 hours of commits, pull requests, ticket moves and comments |
| **Stale tickets** | Flags a ticket only when it has had no commit, pull-request activity, comment or status change for N days |
| **Monday brief, Friday close-out** | What shipped, what slipped and why, who is over capacity, progress against the sprint commitment, and three things to decide |

These are posted to the huddle and can also go out by email, Slack or Teams
if those are set up. The **AI briefs** (pre-mortem, release notes, decision
log and others) are separate. Their numbers are computed first, and the model
only writes the wording. If the wording contains a number the model was not
given, it gets one retry, and then the computed text is shown instead.

## 8. What needs configuring

| Feature | Without configuration | To turn it on |
|---|---|---|
| Chat, huddles, mentions → tasks, Tasks, lift to ticket, boards, sprints, story points (typed by hand), standup drafts, briefs | Works | Nothing |
| AI assistant, minutes, estimate suggestions, AI briefs | Off | A platform model key in `.env`, or each company adds its own model key in **Settings → Your own AI models** |
| Email | Kept in the built-in mailbox at `https://mail.<domain>/` | An email provider key in `.env` |
| GitHub automation | Off | Install the GitHub App. **GitHub must be able to reach `https://<your-domain>/api/github/webhook` over the internet, with a publicly trusted certificate.** A server reachable only on an internal network never receives the events |
| Meaning-based search and commit matching | Keyword search only | Run the bundled embeddings model (`--profile embeddings`) |

## 9. What has been tested on the self-hosted images

| Flow | Tested on the self-hosted images |
|---|---|
| Sign-in, company creation, company database isolation, mailbox, realtime socket | Yes: automated smoke test, 20 of 20 checks pass |
| Backup, restore, upgrade from an older release, licence states, own TLS certificate | Yes: tested by hand on release 1.0.0 |
| Mention → task (three non-instructions ignored, one instruction filed), the Tasks-list membership gap, lift to ticket (Draft, no points, no sprint, task closed), story points, move to In progress with start time | Yes: run through the API on release 1.0.0 with two users |
| Sprints, AI estimates, minutes, briefs | Same application code as the hosted edition; not run on the self-hosted images |
| GitHub automation | **Not tested on a self-hosted install.** It needs an internet-reachable server, which the test environment is not |
