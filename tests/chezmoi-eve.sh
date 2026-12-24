#!/usr/bin/env bash
set -eu
repo=$(cd "$(dirname "$0")/.." && pwd)
sandbox=$(mktemp -d)
trap 'rm -rf "$sandbox"' EXIT
export HOME="$sandbox/home" XDG_CONFIG_HOME="$sandbox/config" XDG_CACHE_HOME="$sandbox/cache" XDG_DATA_HOME="$sandbox/data" XDG_STATE_HOME="$sandbox/state"
mkdir -p "$HOME" "$sandbox/bin"
export PATH="$sandbox/bin:$PATH"
cat > "$sandbox/bin/apm" <<'STUB'
#!/bin/sh
echo called >> "$HOME/apm.calls"
STUB
chmod +x "$sandbox/bin/apm"
run() { python3 "$repo/scripts/eve-dotfiles.py" "$@"; }
cm() { chezmoi -S "$repo/chezmoi" --override-data '{"host":"eve"}' "$@"; }
cm init
cm managed --include=files > "$sandbox/paths"
for path in .config/opencode/opencode.jsonc .config/opencode/litellm.md; do
  grep -Fxq "$path" "$sandbox/paths"
done
if grep -Fxq '.config/opencode/opencode.json' "$sandbox/paths"; then exit 1; fi
echo 'unmanaged edit' > "$HOME/.zshrc"
if run --dry-run; then exit 1; fi
rm "$HOME/.zshrc"
chezmoi -S "$repo/chezmoi" --override-data '{"host":"auxo"}' managed > "$sandbox/auxo"
if grep -qx '.zshrc' "$sandbox/auxo"; then exit 1; fi
run --dry-run >/dev/null
test ! -e "$HOME/.zshrc"
run
cmp "$repo/eve/.zshrc" "$HOME/.zshrc"
test ! -L "$HOME/.zshrc"
test -x "$HOME/scripts/install_nvtools.sh"
python3 -c 'import os, stat; assert stat.S_IMODE(os.stat(os.path.expanduser("~/.key")).st_mode) == 0o600'
cm apply --include=scripts
cm apply --include=scripts
test ! -e "$HOME/apm.calls"
run | grep -q 'up to date'
backup=$(find "$HOME/.local/state/dotfiles-backups" -name manifest.json)
cp "$HOME/.alias" "$sandbox/alias"
echo edited >> "$HOME/.alias"
if run --restore "$(dirname "$backup")"; then exit 1; fi
cp "$sandbox/alias" "$HOME/.alias"
run --restore "$(dirname "$backup")"
test ! -e "$HOME/.zshrc"
ln -s "$repo/eve/.zshrc" "$HOME/.zshrc"
echo 'local changes' > "$HOME/.alias"
if run; then echo "local change lost" >&2; exit 1; fi
grep -qx 'local changes' "$HOME/.alias"
test -L "$HOME/.zshrc"
rm "$HOME/.alias"
# Interrupt a per-file apply after the first path, then retry and restore both batches.
export REAL_CHEZMOI
REAL_CHEZMOI=$(command -v chezmoi)
cat > "$sandbox/bin/chezmoi" <<'STUB'
#!/bin/sh
case " $* " in
  *" --force apply "*)
    if test -f "$HOME/interrupted"; then exit 41; fi
    touch "$HOME/interrupted";;
esac
exec "$REAL_CHEZMOI" "$@"
STUB
chmod +x "$sandbox/bin/chezmoi"
if run > "$sandbox/partial.log" 2>&1; then exit 1; fi
test -f "$HOME/interrupted"
rm "$sandbox/bin/chezmoi"
run > "$sandbox/retry.log"
test ! -L "$HOME/.zshrc"
cmp "$repo/eve/.zshrc" "$HOME/.zshrc"
cm status --include=files > "$sandbox/status"
test ! -s "$sandbox/status"
run --restore "$(sed -n 's/^Backup: //p' "$sandbox/retry.log")"
run --restore "$(sed -n 's/^Backup: //p' "$sandbox/partial.log")"
test -L "$HOME/.zshrc"
test ! -e "$HOME/.alias"
echo "eve deployment checks passed"
