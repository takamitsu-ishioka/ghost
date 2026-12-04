#!/bin/bash
# 指定した名前の読み取り専用Unixユーザーを作成し、指定した公開ディレクトリに対する
# 再帰的な読み取り専用ACLを付与する。公開ディレクトリの外には一切ACLを付けない。
# 公開ディレクトリの祖先はすべて other が走査可能(x)でなければならない（例: /srv/ghost_shares/<name>）。
# other が走査できない祖先（典型的には owner の $HOME）に走査権限を足すと、その下の
# other 可読なファイル（644 の .env 等）がパスを知っていれば全部読めてしまうため、拒否する。
# 公開ディレクトリは POSIX ACL が効くファイルシステム上に置くこと
# （WSL の /mnt/c 等の drvfs(v9fs) は ACL も chmod も効かないので拒否する）。
# chrootは使わない。書き込み・sudo・developerグループへの参加は一切許可しない。
# 同じ名前のユーザーやACLが既に存在する場合はスキップする（冪等、何度でも再適用してよい）。
set -euo pipefail

BASENAME="$(basename "$0")"

usage() {
  {
    echo "$BASENAME: $1"
    echo "usage: $BASENAME <username> <target_dir> [--dry-run]"
    echo "example: $BASENAME ghost-claude-reader /srv/ghost_shares/demo"
    echo "example: $BASENAME ghost-codex-reader /srv/ghost_shares/ghost --dry-run"
    echo
    awk 'NR>1 && /^#/{sub(/^# ?/,""); print; next} NR>1{exit}' "$0"
  } >&2
}

dry_run=0
args=()
for arg in "$@"; do
  case "$arg" in
    --dry-run) dry_run=1 ;;
    -*)
      usage "Unknown option: $arg"
      exit 1
      ;;
    *) args+=("$arg") ;;
  esac
done

if [ "${#args[@]}" -ne 2 ]; then
  usage "Wrong number of arguments"
  exit 1
fi
username="${args[0]}"

if [[ ! "$username" =~ ^[a-z][a-z0-9-]{0,31}$ ]]; then
  usage "Invalid username: $username"
  exit 1
fi

if [ ! -d "${args[1]}" ]; then
  usage "Not a directory: ${args[1]}"
  exit 1
fi
TARGET_DIR="$(cd "${args[1]}" && pwd -P)"

if [ "$TARGET_DIR" = "/" ]; then
  usage "Refusing to publish /"
  exit 1
fi

fs_type="$(stat -f -c %T "$TARGET_DIR")"
case "$fs_type" in
  v9fs|9p|drvfs|fuseblk|vfat|msdos|ntfs|exfat)
    echo "$BASENAME: $TARGET_DIR is on $fs_type, where POSIX ACLs do not work" >&2
    echo "Next: clone or copy the content onto a Linux filesystem (e.g. under \$HOME) and pass that directory." >&2
    exit 1
    ;;
esac

user_home="/home/$username"

# --- ancestors not traversable by others (must be none) ---
ancestors_needing_acl=()
dir="$(dirname "$TARGET_DIR")"
while [ "$dir" != "/" ]; do
  mode="$(stat -c %A "$dir")"
  case "${mode:9:1}" in
    x|t) ;;
    *) ancestors_needing_acl+=("$dir") ;;
  esac
  dir="$(dirname "$dir")"
done

if [ "${#ancestors_needing_acl[@]}" -gt 0 ]; then
  {
    echo "$BASENAME: refusing: these ancestors of $TARGET_DIR are not traversable by others:"
    for a in "${ancestors_needing_acl[@]}"; do
      echo "  $a"
    done
    echo "Granting $username traverse (x) there would expose every other-readable file below them"
    echo "(e.g. 644 .env files under \$HOME), not just $TARGET_DIR."
    echo "Next: place the content under a directory whose ancestors are all traversable, e.g."
    echo "  sudo install -d -o \$(id -un) -g \$(id -gn) /srv/ghost_shares"
    echo "  git clone <repo> /srv/ghost_shares/<name>"
  } >&2
  exit 1
fi

# --- package ---
package_already=0
if dpkg-query -W -f='${Status}' acl 2>/dev/null | grep -q 'install ok installed'; then
  package_already=1
fi

# --- user ---
user_already=0
if id -u "$username" >/dev/null 2>&1; then
  user_already=1
fi

# --- ACL ---
acl_already=0
if command -v getfacl >/dev/null 2>&1 \
   && getfacl -p "$TARGET_DIR" 2>/dev/null | grep -qE "^user:$username:r-?x"; then
  acl_already=1
fi

# --- git safe.directory ---
is_git=0
if git -C "$TARGET_DIR" rev-parse --is-inside-work-tree >/dev/null 2>&1; then
  is_git=1
fi
safe_dir_already=0
if [ "$user_already" -eq 1 ] \
   && sudo -u "$username" git -C / config --global --get-all safe.directory 2>/dev/null | grep -qxF "$TARGET_DIR"; then
  safe_dir_already=1
fi

{
  echo "[input]"
  echo "  username: $username"
  echo "  target (read+traverse, recursive): $TARGET_DIR ($fs_type)"
  echo "[output]"
  echo "  package acl: $([ "$package_already" -eq 1 ] && echo 'already installed' || echo 'will install')"
  echo "  user $username: $([ "$user_already" -eq 1 ] && echo 'already exists' || echo "will create, home=$user_home, shell=/bin/bash, no password, not in sudo/developer group")"
  echo "  ancestors: all traversable by others (no ACL added outside the target)"
  echo "  ACL grant: $([ "$acl_already" -eq 1 ] && echo 'already present' || echo 'will add (idempotent, safe to reapply)')"
  if [ "$is_git" -eq 1 ]; then
    echo "  git safe.directory: $([ "$safe_dir_already" -eq 1 ] && echo 'already registered' || echo 'will register')"
  else
    echo "  git safe.directory: (not a git work tree, skip)"
  fi
} >&2

if [ "$dry_run" -eq 1 ]; then
  echo "$BASENAME: --dry-run, not making changes" >&2
  echo "Next: run the same command without --dry-run." >&2
  exit 0
fi

if [ "$package_already" -eq 0 ]; then
  sudo apt-get update
  sudo apt-get install -y acl
fi

if [ "$user_already" -eq 0 ]; then
  sudo adduser --system --group --home "$user_home" --shell /bin/bash --disabled-password "$username"
  echo "$BASENAME: created user $username" >&2
fi

sudo setfacl -R -m "u:$username:rX" "$TARGET_DIR"
sudo setfacl -R -d -m "u:$username:rX" "$TARGET_DIR"
echo "$BASENAME: granted $username recursive read+traverse (with default ACL) on $TARGET_DIR" >&2

# git refuses to operate in a repository it doesn't own ("dubious ownership") unless
# told otherwise; the reader account only ever needs read-only git commands here.
if [ "$is_git" -eq 1 ] \
   && ! sudo -u "$username" git -C / config --global --get-all safe.directory 2>/dev/null | grep -qxF "$TARGET_DIR"; then
  sudo -u "$username" git -C / config --global --add safe.directory "$TARGET_DIR"
  echo "$BASENAME: registered $TARGET_DIR as a git safe.directory for $username" >&2
fi

{
  echo ""
  echo "Next: verify with:"
  echo "  sudo -u $username ls $TARGET_DIR                 # should succeed"
  echo "  sudo -u $username touch $TARGET_DIR/x            # should fail"
  echo "  sudo -u $username ls $HOME/.ssh                  # should fail"
  echo "Then publish it: ghost publish <session_name> $TARGET_DIR"
} >&2
