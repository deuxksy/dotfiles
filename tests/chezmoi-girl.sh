#!/usr/bin/env bash
set -eu
repo=$(cd "$(dirname "$0")/.." && pwd)
sandbox=$(mktemp -d)
trap 'rm -rf "$sandbox"' EXIT
export HOME="$sandbox/home" XDG_CONFIG_HOME="$sandbox/config" XDG_CACHE_HOME="$sandbox/cache" XDG_DATA_HOME="$sandbox/data" XDG_STATE_HOME="$sandbox/state"
mkdir -p "$HOME"
cm() { chezmoi -S "$repo/chezmoi" --override-data '{"host":"girl"}' "$@"; }
cm init
cm managed --include=files > "$sandbox/paths"
for path in .zshrc .zshenv .ssh/config .wakatime.cfg .tmuxp/work.yaml .config/shell_gpt/.sgptrc .config/shell_gpt/.sgptrc.tailscale-zai scripts/install_nvtools.sh; do
  grep -Fxq "$path" "$sandbox/paths"
  cm cat "$HOME/$path" | cmp "$repo/girl/$path" -
done
grep -Fxq ".key" "$sandbox/paths"
cm cat "$HOME/.key" | cmp "$repo/chezmoi/.chezmoitemplates/girl/.key" -
if cm cat "$HOME/.key" | cmp -s "$repo/chezmoi/.chezmoitemplates/eve/.key" -; then exit 1; fi
if cm cat "$HOME/.key" | cmp -s "$repo/chezmoi/.chezmoitemplates/axiom/.key" -; then exit 1; fi
grep -Fxq "Brewfile" "$sandbox/paths"
cm cat "$HOME/Brewfile" > "$sandbox/brewfile"
grep -Fxq 'brew "chezmoi"' "$sandbox/brewfile"
if grep -Fxq 'brew "stow"' "$sandbox/brewfile"; then exit 1; fi
for excluded in \
  .codex/rules/default.rules \
  .homebrew/Brewfile \
  Brewfile-sudo \
  Library/LaunchAgents/local.ttyd.plist \
  Library/LaunchAgents/local.untether.plist \
  .tmuxp/default.yaml \
  .tmuxp/ttyd.yaml \
  .config/shell_gpt/.sgptrc.aperture \
  .holmes/config.yaml; do
  if grep -Fxq "$excluded" "$sandbox/paths"; then exit 1; fi
done
if grep -Eq '^\.(config/opencode|config/shell_gpt/cache|claude/hooks)/' "$sandbox/paths"; then exit 1; fi
cm managed --include=scripts > "$sandbox/scripts"
if grep -Fxq apm-install.sh "$sandbox/scripts"; then exit 1; fi
cm cat "$HOME/.apm/apm.yml" > "$sandbox/apm.yml"
grep -Fq serena "$sandbox/apm.yml"
echo "girl rendering checks passed"

run() { python3 "$repo/scripts/eve-dotfiles.py" --host girl "$@"; }
mkdir -p "$HOME/.apm" "$HOME/.gemini/antigravity-cli" "$HOME/.claude" "$HOME/.codex" "$HOME/.config"
printf 'local settings\n' > "$HOME/.gemini/antigravity-cli/settings.json"
ln -s "$repo/girl/.zshrc" "$HOME/.zshrc"
ln -s "$repo/base/.gitconfig" "$HOME/.gitconfig"
ln -s "$repo/girl/.key" "$HOME/.key"
ln -s "$repo/girl/Brewfile" "$HOME/Brewfile"
ln -s "$repo/girl/.tmuxp" "$HOME/.tmuxp"
ln -s "$repo/girl/scripts" "$HOME/scripts"
ln -s "$repo/base/.claude/rules" "$HOME/.claude/rules"
ln -s "$repo/base/.codex/rules" "$HOME/.codex/rules"
ln -s "$repo/base/.config/nvim" "$HOME/.config/nvim"
ln -s "$repo/girl/.config/shell_gpt" "$HOME/.config/shell_gpt"

mkdir -p "$sandbox/external-dir"
ln -s "$sandbox/external-dir" "$HOME/.config/ghostty"
if run --dry-run > "$sandbox/error" 2>&1; then exit 1; fi
grep -q 'Linked parent directory' "$sandbox/error"
unlink "$HOME/.config/ghostty"

ln -s "$HOME/.gemini/antigravity-cli/settings.json" "$HOME/.alias"
if run --dry-run > "$sandbox/error" 2>&1; then exit 1; fi
grep -q 'Unexpected link' "$sandbox/error"
unlink "$HOME/.alias"

run --dry-run > "$sandbox/dry"
for d in .tmuxp scripts .claude/rules .codex/rules .config/nvim .config/shell_gpt; do
  grep -Fxq "[unfold] $d" "$sandbox/dry"
  test -L "$HOME/$d"
done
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
for f in .zshrc .gitconfig Brewfile .tmuxp/work.yaml scripts/install_nvtools.sh .claude/rules/00-profile.md .config/nvim/init.lua .config/shell_gpt/.sgptrc; do
  test -f "$HOME/$f"
  test ! -L "$HOME/$f"
done
for d in .tmuxp scripts .claude/rules .codex/rules .config/nvim .config/shell_gpt; do
  test -d "$HOME/$d"
  test ! -L "$HOME/$d"
done
test -f "$HOME/.codex/rules/default.rules"
test ! -L "$HOME/.codex/rules/default.rules"
cmp "$HOME/.codex/rules/default.rules" "$repo/base/.codex/rules/default.rules"
test ! -e "$HOME/.config/nvim/README.md"
test ! -e "$HOME/.config/nvim/DEPENDENCIES.md"
test -x "$HOME/scripts/install_nvtools.sh"
python3 -c 'import os, stat; assert stat.S_IMODE(os.stat(os.path.expanduser("~/.key")).st_mode) == 0o600; assert stat.S_IMODE(os.stat(os.path.expanduser("~/.wakatime.cfg")).st_mode) == 0o600'
cmp "$HOME/.gemini/antigravity-cli/settings.json" "$backup/files/.gemini/antigravity-cli/settings.json"
test -d "$HOME/.config/shell_gpt/functions"
test ! -L "$HOME/.config/shell_gpt/functions"
run | grep -q 'up to date'

printf 'extra\n' > "$HOME/.tmuxp/extra.yaml"
run --restore "$backup"
if run --restore "$partial" > "$sandbox/error" 2>&1; then exit 1; fi
grep -q 'Preserve post-migration file in directory' "$sandbox/error"
test -f "$HOME/.tmuxp/extra.yaml"
rm "$HOME/.tmuxp/extra.yaml"

run --restore "$partial"
run --restore "$partial"
test -L "$HOME/.zshrc"
test -L "$HOME/.gitconfig"
test -L "$HOME/.key"
test -L "$HOME/Brewfile"
for d in .tmuxp scripts .claude/rules .codex/rules .config/nvim .config/shell_gpt; do
  test -L "$HOME/$d"
done
test ! -e "$HOME/.ssh/config"
echo "girl migration checks passed"

mkdir -p "$sandbox/bin"
cat > "$sandbox/bin/hostname" <<'STUB'
#!/bin/sh
echo "${TEST_HOST:-wrong-host}"
STUB
chmod +x "$sandbox/bin/hostname"
if PATH="$sandbox/bin:$PATH" bash "$repo/install.sh" girl --dry-run > "$sandbox/error" 2>&1; then exit 1; fi
grep -q 'girl bootstrap requires the girl host' "$sandbox/error"
TEST_HOST=girl PATH="$sandbox/bin:$PATH" bash "$repo/install.sh" girl --dry-run > "$sandbox/install-dry"
grep -q 'paths to update' "$sandbox/install-dry"
test -L "$HOME/.zshrc"
ln -s /usr/bin/dirname "$sandbox/bin/dirname"
if TEST_HOST=girl PATH="$sandbox/bin" /bin/bash "$repo/install.sh" girl --dry-run > "$sandbox/error" 2>&1; then exit 1; fi
grep -q 'girl dry-run requires chezmoi in PATH' "$sandbox/error"
cat > "$sandbox/bin/brew" <<'STUB'
#!/bin/sh
exit 1
STUB
cat > "$sandbox/bin/apm" <<'STUB'
#!/bin/sh
exit 1
STUB
chmod +x "$sandbox/bin/brew" "$sandbox/bin/apm"
TEST_HOST=girl PATH="$sandbox/bin:$PATH" bash "$repo/install.sh" girl > "$sandbox/install"
test ! -L "$HOME/.zshrc"
test ! -L "$HOME/.tmuxp"
echo "girl install.sh checks passed"
