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

`ghost join` shares the whole screen (PTY); `ghost ask` (`bin/ghost_ask.sh`) is a part where you send one question and get one answer back. Humans can use it from a terminal, and **the asker's own AI agent** can ask the same way (AI interviews AI).

- The answer comes from `claude -p` running as the read-only user `ghost-claude-reader`. Its only tools are Read/Grep/Glob (`--restricted --tools`), and writes are also refused by OS ACLs.
- The question comes in on stdin. Only the caller knows where it came from (SSH and so on).
- **Inside** (someone logged in to the Ghost Server) asks directly with `echo "question" | bin/ghost_ask.sh "$(id -un)" <target_dir> <model> <persona_dir>`. The name must be the login name; this keeps one conversation, and later questions continue from the previous one.
- **Outside** (colleagues on the LAN and so on) asks through the entrance of [PLATON](https://github.com/takamitsu-ishioka/platon) (`lan/` and `scripts/platon_unix_filter.sh`). The LAN port, the SSH settings and the kit for askers are in PLATON too (moved from this repository on 2026-12-18). Names from outside are self-declared, so each question starts a new conversation and nothing is saved.
- To answer as the alter ego, the `CLAUDE.md` of a copy of the designer's `~/.claude` (`<persona_dir>`, only the parts that may go outside) is added to the system prompt, and the whole copy (`knowledge/` etc.) is readable.
- `<persona_dir>` must be a copy issued by [LLint](https://github.com/takamitsu-ishioka/llint) (`llint_cache_issue.sh`); with any other copy Ghost gives no answer. Ghost first checks that the copy is unchanged, and gives no answer if it is not. After the answer is out, LLint compares it with the constitution and prints any conflict on stderr in lines starting with `[llint] ` (a few seconds). The answer is never withdrawn. Findings from inside questions are kept in `~/.ghost_ask/cases.jsonl`; nothing from outside questions is kept. A copy of `~/.claude` cannot be used either until a human has accepted its `CLAUDE.md` line by line and LLint has issued it.

```bash
# On the Ghost Server (once): put the content outside $HOME and make it readable by the reader
$ git clone <repo> /srv/ghost_shares/<name>
$ bin/ghost_reader_user_setup.sh ghost-claude-reader /srv/ghost_shares/<name>
# Make the copy of the designer's ~/.claude (keep the redaction table outside git; read the new lines with --dry-run first)
$ mkdir /srv/ghost_shares/claude_home && bin/ghost_reader_user_setup.sh ghost-claude-reader /srv/ghost_shares/claude_home
$ bin/ghost_persona_sync.sh ~/.claude ~/.claude/_<name>_redactions.tsv /srv/ghost_shares/claude_home --dry-run
$ bin/ghost_persona_sync.sh ~/.claude ~/.claude/_<name>_redactions.tsv /srv/ghost_shares/claude_home --confirm
# Have a human accept the copy's CLAUDE.md line by line (llint_review.sh in llint), then issue it with llint_cache_issue.sh. Ghost gives no answer until then
# To open it on the LAN, use PLATON's lan/bin/platon_lan_sshd_setup.sh (see PLATON's README)
```

`ghost_ask.sh` must live where the reader can execute it (e.g. `/srv/ghost_shares/ghost/bin/`); nothing under the owner's `$HOME` is visible to the reader. Tests: `tests/ghost_ask_test.sh` (uses a fake claude; no network, no LLM).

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

`ghost initialize`, `ghost trust`, `ghost publish`, `ghost join`, and `ghost ls` (setup, the tmux + SSH PTY-sharing primitive, and mDNS-based LAN discovery) are implemented; `ghost ask` (an ask-only entry point over the LAN) is implemented too, verified against a Ghost Server on WSL2 from the same machine's Windows side via its LAN IP (not yet from another machine); on 2026-12-18 its LAN entrance moved to PLATON, and inside and outside askers were separated (checked with a fake claude and one real question; the LAN path has not been rechecked since) — see `docs/idea.md` / `docs/idea.ja.md` for the design discussion behind the project.
