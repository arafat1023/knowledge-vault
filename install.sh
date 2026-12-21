#!/usr/bin/env bash
# Install the vault skill for your coding agents.
#
# Usage: ./install.sh [AGENT...] [--dir <skills-folder>]... [--copy] [--force]
#   AGENT     claude   ~/.claude/skills    Claude Code
#             codex    ~/.codex/skills     Codex
#             gemini   ~/.gemini/skills    Gemini CLI (also reads ~/.agents/skills)
#             copilot  ~/.copilot/skills   GitHub Copilot (CLI, cloud agent, VS Code agent mode)
#             cursor   ~/.cursor/skills    Cursor (it also reads the Claude and Codex folders)
#             agents   ~/.agents/skills    the shared folder some agents read
#             all      every one above
#             With no AGENT, it installs for every agent whose home folder exists (~/.claude, ~/.codex, ...).
#   --dir     any other agent's skills folder. Repeatable.
#   --copy    copy the files (default: symlink, so `git pull` here updates the skill)
#   --force   replace an existing vault skill (the old one is moved next to the skills folder, as vault-skill.bak-<date>)
set -euo pipefail

SRC="$(cd "$(dirname "$0")" && pwd)/skills/vault"
TARGETS=() COPY=0 FORCE=0

folder() {
  case "$1" in
    claude) echo "$HOME/.claude/skills" ;;
    codex) echo "$HOME/.codex/skills" ;;
    gemini) echo "$HOME/.gemini/skills" ;;
    copilot) echo "$HOME/.copilot/skills" ;;
    cursor) echo "$HOME/.cursor/skills" ;;
    agents) echo "$HOME/.agents/skills" ;;
    *) return 1 ;;
  esac
}

while [ $# -gt 0 ]; do
  case "$1" in
    --dir) TARGETS+=("${2:?--dir needs a folder}"); shift ;;
    --copy) COPY=1 ;;
    --force) FORCE=1 ;;
    -h|--help) sed -n '2,17p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    all) for a in claude codex gemini copilot cursor agents; do TARGETS+=("$(folder "$a")"); done ;;
    --*) a="${1#--}"; folder "$a" >/dev/null || { echo "unknown option: $1" >&2; exit 1; }; TARGETS+=("$(folder "$a")") ;;
    *) folder "$1" >/dev/null || { echo "unknown agent: $1 (use --dir <skills-folder> for others)" >&2; exit 1; }
       TARGETS+=("$(folder "$1")") ;;
  esac
  shift
done

if [ ${#TARGETS[@]} -eq 0 ]; then
  for a in claude codex gemini copilot; do
    [ -d "$HOME/.$a" ] && TARGETS+=("$(folder "$a")")
  done
  # Cursor reads ~/.claude/skills and ~/.codex/skills; a third copy would show the skill twice.
  if [ -d "$HOME/.cursor" ] && [ ! -d "$HOME/.claude" ] && [ ! -d "$HOME/.codex" ]; then
    TARGETS+=("$(folder cursor)")
  fi
fi
[ ${#TARGETS[@]} -gt 0 ] || {
  echo "No agent folders found (~/.claude, ~/.codex, ~/.gemini, ~/.copilot, ~/.cursor)." >&2
  echo "Name the agent (./install.sh claude) or the folder (./install.sh --dir <skills-folder>)." >&2
  exit 1
}

for dir in "${TARGETS[@]}"; do
  dir="${dir/#\~/$HOME}"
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
echo "Then, in a project, ask your agent to \"vault init\" (Claude Code: /vault init, Codex: \$vault init)."
