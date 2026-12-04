"""ghost_persona_sync.sh の実体。単独では実行しない。

設計者の ~/.claude から CLAUDE.md と knowledge/*.md を写し、伏せ字表を当てて persona_dir に書く。
伏せ字表(TSV: path<TAB>old<TAB>new)の old が1つでも見つからなければ、何も書かずに失敗する(fail closed)。
"""
import difflib
import os
import re
import sys
import tempfile

BASENAME = os.environ.get("GHOST_PERSONA_SYNC_BASENAME", "ghost_persona_sync.sh")

# 人間の確認を助けるための目印。止めはしない(判定は人間)。
SUSPECT = re.compile(
    r"(password|passwd|パスワード|secret|api[_-]?key|token\s*[=:]|\s-p\s+\S+|BEGIN [A-Z ]*PRIVATE KEY|(?=[A-Za-z0-9+/=]*\d)(?=[A-Za-z0-9+/=]*[A-Za-z])[A-Za-z0-9+/=]{32,})",
    re.IGNORECASE,
)


def log(msg):
    print(msg, file=sys.stderr)


def fail(msg, next_step):
    log(f"{BASENAME}: {msg}")
    log(f"Next: {next_step}")
    sys.exit(1)


def source_files(src):
    files = ["CLAUDE.md"]
    kdir = os.path.join(src, "knowledge")
    if os.path.isdir(kdir):
        files += sorted(
            f"knowledge/{n}" for n in os.listdir(kdir)
            if n.endswith(".md") and os.path.isfile(os.path.join(kdir, n))
        )
    return files


def load_redactions(path):
    rules = []
    with open(path, encoding="utf-8") as f:
        for no, line in enumerate(f, 1):
            line = line.rstrip("\n")
            if not line.strip() or line.startswith("#"):
                continue
            cols = line.split("\t")
            if len(cols) != 3 or not cols[1]:
                fail(f"{path}:{no}: expected 3 columns (path, old, new) with non-empty old",
                     "fix the redactions file and rerun.")
            rules.append((no, cols[0], cols[1], cols[2]))
    return rules


def read(path):
    try:
        with open(path, encoding="utf-8") as f:
            return f.read()
    except FileNotFoundError:
        return None


def write_atomic(path, text):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    fd, tmp = tempfile.mkstemp(dir=os.path.dirname(path), prefix=".sync-")
    with os.fdopen(fd, "w", encoding="utf-8") as f:
        f.write(text)
    os.chmod(tmp, 0o644)
    os.replace(tmp, path)


def main():
    src, redactions_path, dest, mode = sys.argv[1:5]
    files = source_files(src)
    rules = load_redactions(redactions_path)

    unknown = [r for r in rules if r[1] not in files]
    if unknown:
        for no, p, _, _ in unknown:
            log(f"{BASENAME}: {redactions_path}:{no}: no such source file: {p}")
        fail("redactions refer to files that are not copied", "fix or delete those lines and rerun.")

    out = {}
    missed = []
    for rel in files:
        text = read(os.path.join(src, rel))
        for no, p, old, new in rules:
            if p != rel:
                continue
            if old not in text:
                missed.append((no, p))
                continue
            text = text.replace(old, new)
        out[rel] = text
    if missed:
        for no, p in missed:
            log(f"{BASENAME}: {redactions_path}:{no}: text to hide not found in {p} (source changed?)")
        fail("nothing written: a redaction did not apply, so hidden text might leak",
             "look at the source file, update the redactions file, and rerun.")

    existing = []
    kdest = os.path.join(dest, "knowledge")
    if os.path.isdir(kdest):
        existing = [f"knowledge/{n}" for n in os.listdir(kdest) if n.endswith(".md")]
    removed = sorted(set(existing) - set(files))

    statuses = []
    for rel in files:
        old = read(os.path.join(dest, rel))
        statuses.append(("new" if old is None else "same" if old == out[rel] else "changed", rel))
    statuses += [("removed", rel) for rel in removed]

    log("[input]")
    log(f"  source:     {src} (CLAUDE.md + knowledge/*.md, {len(files)} files)")
    log(f"  redactions: {redactions_path} ({len(rules)} rules, all applied)")
    log("[output]")
    log(f"  dest:       {dest}")
    counts = {s: sum(1 for x, _ in statuses if x == s) for s in ("new", "changed", "removed", "same")}
    log("  " + ", ".join(f"{k} {v}" for k, v in counts.items()))

    for status, rel in statuses:
        if status in ("new", "changed"):
            before = (read(os.path.join(dest, rel)) or "").splitlines(keepends=True)
            after = out[rel].splitlines(keepends=True)
            added = [l for l in difflib.ndiff(before, after) if l.startswith("+ ")]
            log(f"--- {status}: {rel}")
            if status == "changed":
                for l in difflib.unified_diff(before, after, f"dest/{rel}", f"new/{rel}", n=1):
                    sys.stderr.write(l if l.endswith("\n") else l + "\n")
            for l in added:
                if SUSPECT.search(l):
                    log(f"  CHECK (looks like a credential?): {l[2:].rstrip()[:160]}")
        elif status == "removed":
            log(f"--- removed: {rel}")

    for status, rel in statuses:
        print(f"{status}\t{rel}")

    changes = [s for s in statuses if s[0] != "same"]
    if not changes:
        log(f"{BASENAME}: already in sync, nothing to do")
        log("Next: nothing.")
        return
    if mode == "dry-run":
        log(f"{BASENAME}: --dry-run, not writing")
        log("Next: review the new/changed text above (CHECK lines especially), add redactions if needed, then rerun with --confirm.")
        return
    if mode == "confirm":
        try:
            with open("/dev/tty", "r+") as tty:
                tty.write(f"{BASENAME}: write {len(changes)} change(s) to {dest}? [y/N] ")
                tty.flush()
                answer = tty.readline().strip().lower()
        except OSError:
            fail("--confirm needs a terminal (/dev/tty)", "run it from a terminal, or review with --dry-run first.")
        if answer != "y":
            fail("aborted, nothing written", "add redactions if needed and rerun.")

    for status, rel in changes:
        if status == "removed":
            os.remove(os.path.join(dest, rel))
        else:
            write_atomic(os.path.join(dest, rel), out[rel])
    log(f"{BASENAME}: wrote {len(changes)} change(s) to {dest}")
    log("Next: ask the Ghost a question that needs the changed files, to check it can read them.")


if __name__ == "__main__":
    main()
