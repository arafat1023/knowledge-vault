#!/usr/bin/env bash
# Install the vault skill for your coding agents.
#
# Usage: ./install.sh [--claude] [--codex] [--copy] [--force]
#   --claude / --codex   which agents (default: every agent found: ~/.claude, ~/.codex)
#   --copy               copy the files (default: symlink, so `git pull` here updates the skill)
#   --force              replace an existing vault skill (the old one is moved next to the skills folder, as vault-skill.bak-<date>)
set -euo pipefail

SRC="$(cd "$(dirname "$0")" && pwd)/skills/vault"
TARGETS=() COPY=0 FORCE=0
while [ $# -gt 0 ]; do
  case "$1" in
    --claude) TARGETS+=("$HOME/.claude/skills") ;;
    --codex) TARGETS+=("$HOME/.codex/skills") ;;
    --copy) COPY=1 ;;
    --force) FORCE=1 ;;
    -h|--help) sed -n '2,8p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) echo "unknown option: $1" >&2; exit 1 ;;
  esac
  shift
done
if [ ${#TARGETS[@]} -eq 0 ]; then
  [ -d "$HOME/.claude" ] && TARGETS+=("$HOME/.claude/skills")
  [ -d "$HOME/.codex" ] && TARGETS+=("$HOME/.codex/skills")
fi
[ ${#TARGETS[@]} -gt 0 ] || { echo "No ~/.claude or ~/.codex found; pass --claude or --codex." >&2; exit 1; }

for dir in "${TARGETS[@]}"; do
  dest="$dir/vault"
  mkdir -p "$dir"
  if [ -L "$dest" ] && [ "$(readlink "$dest")" = "$SRC" ]; then
    echo "already installed: $dest -> $SRC"
    continue
  fi
  if [ -e "$dest" ] || [ -L "$dest" ]; then
    if [ "$FORCE" = 0 ]; then
      echo "skipped $dest: a vault skill is already there (use --force to replace it)" >&2
      continue
    fi
    bak="$(dirname "$dir")/vault-skill.bak-$(date +%Y%m%d-%H%M%S)"
    mv "$dest" "$bak"
    echo "moved the old skill to $bak"
  fi
  if [ "$COPY" = 1 ]; then
    cp -R "$SRC" "$dest"
    echo "copied to $dest"
  else
    ln -s "$SRC" "$dest"
    echo "linked $dest -> $SRC"
  fi
done
echo "Then, in a project: ask your agent to \"vault init\" (Claude Code: /vault init, Codex: \$vault init)."
