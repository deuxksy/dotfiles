#!/usr/bin/env bash
# dotfiles bootstrap - home(chezmoi) + OS layer(brew) + AI agent layer(apm)
# usage: ./install.sh <eve|axiom|girl|auxo|walle> [--dry-run]
set -euo pipefail

HOST="${1:?usage: ./install.sh <eve|axiom|girl|auxo|walle> [--dry-run]}"
DRY_RUN="${2:-}"
REPO="$(cd "$(dirname "$0")" && pwd)"

if [[ "$HOST" == walle || "$HOST" == auxo ]]; then
  if [[ "$(hostname -s)" != "$HOST" ]]; then
    echo "$HOST bootstrap requires the $HOST host" >&2
    exit 1
  fi
  CHEZMOI="$(command -v chezmoi || true)"
  CHEZMOI="${CHEZMOI:-$HOME/.local/bin/chezmoi}"
  PROFILE="$HOST"
  if [[ "$HOST" == auxo ]]; then PROFILE=pi; fi
  if [[ "$DRY_RUN" == "--dry-run" ]]; then
    "$CHEZMOI" --source "$REPO/chezmoi" --override-data "{\"host\":\"$PROFILE\"}" apply --dry-run
  else
    "$CHEZMOI" --source "$REPO/chezmoi" init
    "$CHEZMOI" --source "$REPO/chezmoi" apply
  fi
  exit
fi

case "$HOST" in
  eve|axiom|girl) ;;
  *) echo "install.sh: unknown host '$HOST'" >&2; exit 1 ;;
esac

if [[ "$HOST" == eve || "$HOST" == axiom || "$HOST" == girl ]]; then
  if [[ "$(hostname -s)" != "$HOST" ]]; then
    echo "$HOST bootstrap requires the $HOST host" >&2
    exit 1
  fi
  if [[ "$DRY_RUN" == "--dry-run" ]]; then
    if ! command -v chezmoi >/dev/null; then
      echo "$HOST dry-run requires chezmoi in PATH" >&2
      exit 1
    fi
    python3 "$REPO/scripts/eve-dotfiles.py" --host "$HOST" --dry-run
    exit
  fi
  if ! command -v chezmoi >/dev/null; then brew install chezmoi; fi
  python3 "$REPO/scripts/eve-dotfiles.py" --host "$HOST"
  if [[ "$HOST" != girl ]]; then
    brew bundle --file "$HOME/.homebrew/Brewfile"
  fi
  exit
fi
