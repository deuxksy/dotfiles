#!/usr/bin/env bash
set -eu
repo=$(cd "$(dirname "$0")/.." && pwd)
sandbox=$(mktemp -d)
trap 'rm -rf "$sandbox"' EXIT
export HOME="$sandbox/home" XDG_CONFIG_HOME="$sandbox/config" XDG_CACHE_HOME="$sandbox/cache" XDG_DATA_HOME="$sandbox/data" XDG_STATE_HOME="$sandbox/state"
mkdir -p "$HOME"
cm() { chezmoi -S "$repo/chezmoi" --override-data '{"host":"axiom"}' "$@"; }
cm init
cm managed --include=files > "$sandbox/paths"
for path in .zshrc .ssh/config .key .tmuxp/ttyd.yaml Library/LaunchAgents/local.ttyd.plist .config/webssh2/gen-client.sh; do
  grep -Fxq "$path" "$sandbox/paths"
  cm cat "$HOME/$path" | cmp "$repo/axiom/$path" -
done
if grep -Fxq '.codex/rules/default.rules' "$sandbox/paths"; then exit 1; fi
if grep -Fxq '.claude/settings.zai' "$sandbox/paths"; then exit 1; fi
for path in .config/opencode/opencode.jsonc .config/opencode/litellm.md; do
  grep -Fxq "$path" "$sandbox/paths"
done
if grep -Eq '^\.config/(opencode/opencode\.json$|shell_gpt/cache/)' "$sandbox/paths"; then exit 1; fi
cm cat "$HOME/.homebrew/Brewfile" | grep -Fxq 'brew "chezmoi"'
cm cat "$HOME/.homebrew/Brewfile" > "$sandbox/brewfile"
if grep -Fxq 'brew "apm"' "$sandbox/brewfile"; then exit 1; fi
cm managed --include=scripts > "$sandbox/scripts"
if grep -Fxq apm-install.sh "$sandbox/scripts"; then exit 1; fi
for path in apm.yml apm.lock.yaml; do
  cm cat "$HOME/.apm/$path" > "$sandbox/$path"
  if grep -Fq serena "$sandbox/$path"; then exit 1; fi
done
echo "axiom rendering checks passed"
run() { python3 "$repo/scripts/eve-dotfiles.py" --host axiom "$@"; }
mkdir -p "$HOME/.apm" "$HOME/.gemini/antigravity-cli" "$HOME/.claude"
printf 'local lock\n' > "$HOME/.apm/apm.lock.yaml"
printf 'local settings\n' > "$HOME/.gemini/antigravity-cli/settings.json"
printf 'local profile\n' > "$HOME/.claude/settings.zai"
ln -s "$repo/axiom/.zshrc" "$HOME/.zshrc"
ln -s "$repo/base/.codex" "$HOME/.codex"
if run --dry-run > "$sandbox/error" 2>&1; then exit 1; fi
grep -q 'Linked parent directory' "$sandbox/error"
unlink "$HOME/.codex"
mkdir -p "$HOME/.codex/rules"
ln -s "$repo/base/.codex/rules/default.rules" "$HOME/.codex/rules/default.rules"
ln -s "$HOME/.claude/settings.zai" "$HOME/.alias"
if run --dry-run > "$sandbox/error" 2>&1; then exit 1; fi
grep -q 'Unexpected link' "$sandbox/error"
unlink "$HOME/.alias"
ln -s "$repo/base/.gitconfig" "$HOME/.gitconfig"
run --dry-run > "$sandbox/dry"
test -L "$HOME/.zshrc"
test ! -e "$HOME/.ssh/config"
mkdir -p "$sandbox/interrupted-bin"
export REAL_CHEZMOI
REAL_CHEZMOI=$(command -v chezmoi)
cat > "$sandbox/interrupted-bin/chezmoi" <<'STUB'
#!/bin/sh
case " $* " in
  *" --force apply "*)
    if test -f "$HOME/interrupted"; then exit 41; fi
    touch "$HOME/interrupted";;
esac
exec "$REAL_CHEZMOI" "$@"
STUB
chmod +x "$sandbox/interrupted-bin/chezmoi"
if PATH="$sandbox/interrupted-bin:$PATH" run > "$sandbox/partial" 2>&1; then exit 1; fi
test -f "$HOME/interrupted"
partial=$(sed -n 's/^Backup: //p' "$sandbox/partial")
run > "$sandbox/apply"
backup=$(sed -n 's/^Backup: //p' "$sandbox/apply")
test ! -L "$HOME/.zshrc"
test ! -L "$HOME/.gitconfig"
test ! -L "$HOME/.codex/rules/default.rules"
cmp "$HOME/.codex/rules/default.rules" "$repo/base/.codex/rules/default.rules"
test -x "$HOME/.config/webssh2/gen-client.sh"
python3 -c 'import os, stat; assert stat.S_IMODE(os.stat(os.path.expanduser("~/.key")).st_mode) == 0o600'
for path in .apm/apm.lock.yaml .gemini/antigravity-cli/settings.json .claude/settings.zai; do
  cmp "$HOME/$path" "$backup/files/$path"
done
run | grep -q 'up to date'
run --restore "$backup"
run --restore "$partial"
test -L "$HOME/.zshrc"
test -L "$HOME/.gitconfig"
test -L "$HOME/.codex/rules/default.rules"
test ! -e "$HOME/.ssh/config"
echo "axiom migration checks passed"
mkdir -p "$sandbox/bin"
cat > "$sandbox/bin/hostname" <<'STUB'
#!/bin/sh
echo "${TEST_HOST:-wrong-host}"
STUB
chmod +x "$sandbox/bin/hostname"
if PATH="$sandbox/bin:$PATH" bash "$repo/install.sh" axiom --dry-run > "$sandbox/error" 2>&1; then exit 1; fi
grep -q 'axiom bootstrap requires the axiom host' "$sandbox/error"
TEST_HOST=axiom PATH="$sandbox/bin:$PATH" bash "$repo/install.sh" axiom --dry-run > "$sandbox/install-dry"
grep -q 'paths to update' "$sandbox/install-dry"
test -L "$HOME/.zshrc"
ln -s /usr/bin/dirname "$sandbox/bin/dirname"
if TEST_HOST=axiom PATH="$sandbox/bin" /bin/bash "$repo/install.sh" axiom --dry-run > "$sandbox/error" 2>&1; then exit 1; fi
grep -q 'axiom dry-run requires chezmoi in PATH' "$sandbox/error"
cat > "$sandbox/bin/brew" <<'STUB'
#!/bin/sh
test "$1" = bundle && test "$2" = --file && test "$3" = "$HOME/.homebrew/Brewfile"
STUB
cat > "$sandbox/bin/apm" <<'STUB'
#!/bin/sh
exit 1
STUB
chmod +x "$sandbox/bin/brew" "$sandbox/bin/apm"
cp "$HOME/.apm/apm.lock.yaml" "$sandbox/expected-apm.lock"
TEST_HOST=axiom HOMEBREW_BUNDLE_FILE="$sandbox/other" PATH="$sandbox/bin:$PATH" \
  bash "$repo/install.sh" axiom > "$sandbox/install"
cmp "$HOME/.apm/apm.lock.yaml" "$sandbox/expected-apm.lock"
