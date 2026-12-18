English | [日本語](./README.ja.md)

Explanation (map of the JibunDev systems, in Japanese): [https://takamitsu-ishioka.github.io/systems/ghost.html](https://takamitsu-ishioka.github.io/systems/ghost.html)  

<img width="1280" height="670" alt="510" src="https://github.com/user-attachments/assets/c2376c36-0c1e-4ad5-a3f4-00cb0e79a627" />

# Ghost

**Even when the person isn't there, the ghost is.**

Ghost is a concept-and-implementation repository for treating people, AI, knowledge, and work sessions as addressable "agents" on a LAN. See [`docs/idea.md`](./docs/idea.md) for the full story of how the idea developed.

## Ghost's place in civilization

A Ghost is a layer that **wraps** any information-processing subject: a human being, an organization, or a machine.

- **External function** — enables communication in natural language
- **Internal function** — reduces the amount of computation the subject must perform

Here, "external" and "internal" are seen from the subject that Ghost wraps. Within JibunDev, Ghost is the **internal-facing system**: it talks directly with internal information-processing subjects (users who can log in and write). External counterparts are handled by PLATON, the external-facing system. This is the target design; the current LAN entry does not require a login.

See [Ghost's Place in Civilization](./docs/civilization.md) for diagrams.

## What is this system for?

The Claude Code UI is, at its core, "a program that keeps receiving key events from stdin and emitting terminal control strings (ANSI/VT escapes) to stdout." Starting from that fact, the idea develops as follows:

1. **Extend the PTY.** — If you carry the PTY itself over the LAN via tmux + SSH, you can connect to Claude Code's interactive UI, in full, from another machine.

2. **Connect to a knowledge space.**
      ```
      $ ghost join <server-host> <session-name>
      ```
      This command connects you to a "ghost (knowledge space)" made up of:
      - a specific repository
      - the session logs of that repository's developer and their agents
      - the developer's design philosophy
      - the developer's implementation rules

      With a ghost, you can query someone even while they're on vacation, on a business trip, in a meeting, or after they've left the company.

3. **AI interviews AI.**
   For the PM to grasp status, the PM's agent interviews each member's ghost and aggregates progress and blockers — no human reporting required.

The name that captures this in one word is **Ghost** (from *Ghost in the Shell*).

Checked items are already implemented:

- [x] `ghost` — the whole system
- [x] `ghost ls` — find a Ghost
- [x] `ghost join` — connect to a Ghost
- [x] `ghost publish` — publish your own Ghost

A network of interconnected ghosts is called **GhostNet**.

```text
             GhostNet

      ┌── Hayama Ghost
      │
PM Ghost ── Yamada Ghost
      │
      └── Suzuki Ghost
```

## Glossary

- **Ghost** — a knowledge/work space published via `ghost publish`, addressable as `<host> <session_name>`.
- **Ghost Server** — the host that runs `ghost publish` (owns the tmux session; the SSH server side of a join).
- **Ghost Client** — the side that runs `ghost join <ghost server hostname> <ghost server session name>` (the SSH client side).
- **GhostNet** — a network of Ghosts interconnected via publish/join.

## CLAUDE.md (the source for "Core Premises" and DJC)

The annotations in `docs/idea.md` such as "Core Premise 1" and "Core Premise 3 - DJC" link to [`docs/CLAUDE.md`](./docs/CLAUDE.md). It's a real copy of the developer's global `~/.claude/CLAUDE.en.md` (the English translation of `~/.claude/CLAUDE.md`), synced from `docs/_CLAUDE.en.md` (a symlink to that file, `.gitignore`d) via [`tools/claude_md_sync.sh`](./tools/claude_md_sync.sh). The Japanese original is likewise tracked as [`docs/CLAUDE.ja.md`](./docs/CLAUDE.ja.md), synced from `docs/_CLAUDE.md`. Since git pushes a symlink as a symlink rather than its target's content, what actually ships in the repository is the synced copy, not the link itself.

## Usage

The `ghost` CLI lives in [`bin/`](./bin). Run `bin/ghost-initialize` once per machine to install the required apt packages, put `bin/` on your `PATH`, and generate a dedicated `~/.ssh/id_ed25519_ghost` keypair for passwordless `ghost join`.

Since GhostNet has no central registry, a Ghost Server's administrator has to be given the joining side's public key out-of-band (chat, email, ...) and register it themselves:

```bash
# on the Ghost Client (the joining side), after ghost-initialize:
$ cat ~/.ssh/id_ed25519_ghost.pub
# → send this line to the Ghost Server's administrator

# on the Ghost Server, once the key has been received
$ echo '<the public key line>' | ghost trust yamada
# → adds it to ~/.ssh/authorized_keys, skips if already trusted
```

Then sharing a live Claude Code session over the LAN via tmux + SSH. `ghost publish` also advertises the session on the LAN via mDNS (`_ghost._tcp`), tied to the tmux session's own lifetime — the advertisement disappears automatically once the session is killed:

```bash
# on the Ghost Server (the machine running Claude Code)
$ ghost publish work /srv/ghost_shares/ghost
# → creates (or attaches to) tmux session "work" running claude in /srv/ghost_shares/ghost
#   (the directory the read-only reader can see; clone it outside $HOME and set it up first with
#   bin/ghost_reader_user_setup.sh ghost-claude-reader /srv/ghost_shares/ghost),
#   and advertises it as _ghost._tcp on the LAN

# anything after "--" is passed straight through to claude
$ ghost publish work /srv/ghost_shares/ghost -- --dangerously-skip-permissions

# from any machine on the LAN, find what's published
$ ghost ls
SESSION                  HOST
work                     dev-yamada.local

# on the Ghost Client, once trusted
$ ghost join dev-yamada.local work
# → ssh -i ~/.ssh/id_ed25519_ghost -t dev-yamada.local tmux attach -t work
```

Run `ghost` with no arguments to see the available subcommands.


## Just ask (ghost ask)

`ghost join` shares the whole screen (PTY); `ghost ask` is an entry point where you send one question and get one answer back. Humans can use it from a terminal, and **the asker's own AI agent** can ask the Ghost with the very same command (AI interviews AI).

- The answer comes from `claude -p` running as the read-only user `ghost-claude-reader`. Its only tools are Read/Grep/Glob (`--restricted --tools`), and writes are also refused by OS ACLs.
- No key and no password. On the LAN port, whatever is sent only starts `ghost_ask_lan_entry.sh` (sshd `ForceCommand`), so it never yields a shell.
- Askers name themselves with `SetEnv GHOST_ASKER=<name>` in `~/.ssh/config`. **The name is self-declared**: anyone who can reach the LAN can claim any name. Use it only when the content may be published inside the LAN.
- The entry point has an expiry date (`<expires>`); after it, questions are refused. Even if you forget to close it, it closes the day after.
- Each question from outside starts a new conversation. Names are self-declared, so continuing a conversation would let anyone claim a name and extract what was said under it. To follow up, include the earlier question and answer.
- Someone logged in to the Ghost Server can ask directly with `echo "question" | bin/ghost_ask.sh "$(id -un)" <target_dir> <model> <persona_dir>`. This keeps one conversation, and later questions continue from the previous one.
- To answer as the designer's alter ego, the `CLAUDE.md` in a copy of the designer's `~/.claude` (`<persona_dir>`, holding only what may be shown on the LAN) is appended to the system prompt, and the whole copy (`knowledge/` etc.) is made readable.

```bash
# on the Ghost Server (once): put the content outside $HOME and open a LAN port with an expiry date
$ git clone <repo> /srv/ghost_shares/<name>
$ bin/ghost_reader_user_setup.sh ghost-claude-reader /srv/ghost_shares/<name>
# make a copy of the designer's ~/.claude (keep the redactions file outside git; read the new text with --dry-run before writing)
$ mkdir /srv/ghost_shares/claude_home && bin/ghost_reader_user_setup.sh ghost-claude-reader /srv/ghost_shares/claude_home
$ bin/ghost_persona_sync.sh ~/.claude ~/.claude/_<name>_redactions.tsv /srv/ghost_shares/claude_home --dry-run
$ bin/ghost_persona_sync.sh ~/.claude ~/.claude/_<name>_redactions.tsv /srv/ghost_shares/claude_home --confirm
$ /srv/ghost_shares/ghost/bin/ghost_ask_lan_sshd_setup.sh 2222 /srv/ghost_shares/<name> sonnet /srv/ghost_shares/claude_home 2026-12-31 --dry-run
$ /srv/ghost_shares/ghost/bin/ghost_ask_lan_sshd_setup.sh 2222 /srv/ghost_shares/<name> sonnet /srv/ghost_shares/claude_home 2026-12-31
# on WSL2 (NAT), paste the output into an administrator PowerShell (again after every WSL restart)
$ bin/ghost_ask_lan_portproxy_print.sh 2222

# the asker (Windows): one command appends to ~/.ssh/config and asks a test question
PS> powershell -ExecutionPolicy Bypass -File client\windows\ghost_ask_client_setup.ps1 ghost-yamada 192.168.1.10 2222 yamada

# the asker: from now on, just this (same from an AI agent)
PS> ssh ghost-yamada "summarize the readme's conclusion in 3 lines"
```

`ghost_ask_lan_entry.sh` and `ghost_ask.sh` must live where the reader can execute them (e.g. `/srv/ghost_shares/ghost/bin/`); nothing under the owner's `$HOME` is visible to the reader, so run `ghost_ask_lan_sshd_setup.sh` from that copy too.

### Building the kit for askers (ghost ask kit)

The zip handed to askers (setup and ask scripts plus a readme, for Windows and Linux/Mac) and the announcement to attach it to are built from the templates in `client/kit/` and a per-project params JSON. The templates carry no proper nouns; the alias, server, owner, subject, example questions and so on live only in the params JSON (format: `client/kit/params.example.json`; English: `params.example.en.json`). The readme and the announcement come in Japanese and English, chosen by `lang` (`ja` or `en`) in the params. Keep a params JSON that holds internal IPs out of this repo, in a private place on the project side.

```bash
$ bin/ghost_ask_kit_build.sh <params.json> <output_dir> --dry-run
$ bin/ghost_ask_kit_build.sh <params.json> <output_dir>
# → <output_dir>/<alias>.zip and <output_dir>/<alias>_announcement.md
```

## Known issues (in priority order)

- **(Addressed)** Side-effect prohibition: a published session now runs as the dedicated, unprivileged `ghost-claude-reader` account rather than the owner's own account. Standard Unix file permissions plus a scoped read-only POSIX ACL grant mean it can read the repository but cannot write anywhere outside its own home directory, cannot `git commit`/`push`, and cannot escalate privileges — enforced by the OS, not by Claude's judgment. See `docs/designs/ghost_implementation_plan_ja.md`.
- **(Low priority, not yet fixed)** Key-binding mismatches: the underlying principle is that a Ghost Client's *intent* when pressing a key should match the Ghost Server's actual behavior.
  - **Submit-key mismatch**: Claude Code's default submit key is Enter, but unless the *Ghost Server*'s `~/.tmux.conf` has
    ```
    set -s extended-keys on
    set -as terminal-features 'xterm*:extkeys'
    ```
    tmux collapses Enter and modified-Enter (Alt+Enter, Shift+Enter) into the same byte sequence, so a Ghost Client's "press Enter to submit" intent may not reach the shared `claude` process correctly. This is a server-side tmux setting, not something each client can fix locally.
  - **Exit-key mismatch**: `ghost join` currently has no way to tell a Ghost Client what's actually running in the session (e.g., `claude` exits on Ctrl+D twice, `codex` exits on Ctrl+D once). `ghost publish` doesn't yet record or advertise which command it launched, so this isn't surfaced anywhere.

## Current status

`ghost initialize`, `ghost trust`, `ghost publish`, `ghost join`, and `ghost ls` (setup, the tmux + SSH PTY-sharing primitive, and mDNS-based LAN discovery) are implemented; `ghost ask` (an ask-only entry point over the LAN) is implemented too, verified against a Ghost Server on WSL2 from the same machine's Windows side via its LAN IP (not yet from another machine) — see `docs/idea.md` / `docs/idea.ja.md` for the design discussion behind the project.
