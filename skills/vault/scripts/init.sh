#!/usr/bin/env bash
# Create or re-link a project's knowledge vault. Safe to re-run.
#
# Usage: init.sh <repo-root> [--mode MODE] [--path <vault-path>] [--agents LIST] [--also <file>]...
#   --mode    external        (default) <repo-parent>/<RepoName>-vault/, its own git repo, outside the project
#             in-repo         <repo>/.vault/, its own git repo, kept out of the project's git via .git/info/exclude
#             in-repo-shared  <repo>/.vault/, tracked and committed with the project, shared with the team
#   --path    vault location; relative paths are relative to the repo root
#   --agents  which instruction files point at the vault, comma-separated (default: claude,agents, plus gemini
#             when ~/.gemini or GEMINI.md exists):
#               claude  CLAUDE.local.md (CLAUDE.md when shared); Claude Code imports the index with @
#               agents  AGENTS.md: Codex, Cursor, GitHub Copilot, Windsurf, Zed, OpenCode, Amp and others
#               gemini  GEMINI.md: Gemini CLI
#             (tool names that read AGENTS.md, such as codex, cursor or copilot, are accepted as "agents")
#   --also    any other instruction file to point at the vault, relative to the repo root, for example
#             .windsurfrules, .github/copilot-instructions.md or CONVENTIONS.md (Aider). Repeatable.
set -euo pipefail

usage() { sed -n '2,19p' "$0" | sed 's/^# \{0,1\}//'; exit "${1:-0}"; }

REPO_ARG="" MODE="external" VAULT_ARG="" AGENTS="" ALSO=()
while [ $# -gt 0 ]; do
  case "$1" in
    --mode) MODE="${2:?--mode needs a value}"; shift 2 ;;
    --path) VAULT_ARG="${2:?--path needs a value}"; shift 2 ;;
    --agents) AGENTS="${2:?--agents needs a value}"; shift 2 ;;
    --also) ALSO+=("${2:?--also needs a file}"); shift 2 ;;
    -h|--help) usage 0 ;;
    -*) echo "unknown option: $1" >&2; usage 1 ;;
    *) if [ -z "$REPO_ARG" ]; then REPO_ARG="$1"; elif [ -z "$VAULT_ARG" ]; then VAULT_ARG="$1"; else usage 1; fi; shift ;;
  esac
done
[ -n "$REPO_ARG" ] || usage 1
case "$MODE" in external|in-repo|in-repo-shared) ;; *) echo "unknown mode: $MODE" >&2; exit 1 ;; esac

REPO="$(cd "$REPO_ARG" && pwd)"
if [ -z "$AGENTS" ]; then
  AGENTS="claude,agents"
  { [ -d "$HOME/.gemini" ] || [ -e "$REPO/GEMINI.md" ]; } && AGENTS="$AGENTS,gemini"
fi
NORM=","
for a in $(echo "$AGENTS" | tr ',' ' '); do
  case "$a" in
    claude|gemini) ;;
    agents|codex|cursor|copilot|windsurf|zed|opencode|amp) a=agents ;;  # all read AGENTS.md
    *) echo "unknown agent in --agents: $a (use claude, agents, gemini; --also <file> for any other tool)" >&2; exit 1 ;;
  esac
  case "$NORM" in *",$a,"*) ;; *) NORM="$NORM$a," ;; esac
done
AGENTS="$NORM"
has_agent() { case "$AGENTS" in *",$1,"*) return 0 ;; *) return 1 ;; esac; }

IS_GIT=0
git -C "$REPO" rev-parse --git-dir >/dev/null 2>&1 && IS_GIT=1
if [ "$IS_GIT" = 1 ]; then
  # Name the vault after the main checkout, so every worktree resolves to the same vault.
  MAIN="$(git -C "$REPO" worktree list --porcelain | sed -n '1s/^worktree //p')"
  [ -n "$MAIN" ] && [ -d "$MAIN" ] || MAIN="$REPO"
else
  MAIN="$REPO"
  [ "$MODE" = in-repo-shared ] && { echo "in-repo-shared needs a git repo" >&2; exit 1; }
fi
NAME="$(basename "$MAIN")"
SKILL_DIR="$(cd "$(dirname "$0")/.." && pwd)"
TODAY="$(date +%F)"
MONTH="$(date +%Y-%m)"

if [ -n "$VAULT_ARG" ]; then
  case "$VAULT_ARG" in /*|\~*) VAULT="${VAULT_ARG/#\~/$HOME}" ;; *) VAULT="$REPO/$VAULT_ARG" ;; esac
elif [ "$MODE" = external ]; then
  VAULT="$(dirname "$MAIN")/${NAME}-vault"
elif [ "$MODE" = in-repo ]; then
  VAULT="$MAIN/.vault"
else
  VAULT="$REPO/.vault"
fi

mkdir -p "$VAULT/topics" "$VAULT/log"
VAULT="$(cd "$VAULT" && pwd)"
TILDE_VAULT="${VAULT/#$HOME/~}"

inside() { case "$1/" in "$2"/*) return 0 ;; *) return 1 ;; esac; }
if [ "$MODE" = external ] && inside "$VAULT" "$MAIN"; then
  echo "note: $VAULT is inside the repo; consider --mode in-repo so it is kept out of git" >&2
fi
if [ "$MODE" != external ] && ! inside "$VAULT" "$REPO" && ! inside "$VAULT" "$MAIN"; then
  echo "error: --mode $MODE needs a vault inside the repo, got $VAULT" >&2; exit 1
fi

case "$MODE" in
  external) MODE_TEXT="external (outside the repo, same for every branch)" ;;
  in-repo) MODE_TEXT="in-repo (inside the repo, kept out of its git, same for every branch)" ;;
  in-repo-shared) MODE_TEXT="in-repo-shared (committed with the code, shared with the team, follows branches)" ;;
esac
if [ "$MODE" = in-repo-shared ]; then
  REL_VAULT="${VAULT#"$REPO"/}"
  SHOW_VAULT="$REL_VAULT"
else
  SHOW_VAULT="$TILDE_VAULT"
fi

# ---- vault files ----------------------------------------------------------------------------------------------

mk() { [ -e "$VAULT/$1" ] || { printf '%s\n' "$2" > "$VAULT/$1"; echo "created $1"; }; }

mk INDEX.md "# ${NAME} vault: index
Mode: ${MODE_TEXT}. Vault: \`${SHOW_VAULT}/\`. Rules: \`README.md\`.
Read a topic file only when the task needs it; this index is the only file loaded automatically.

| Topic | Status (${TODAY}) | File |
|---|---|---|

Also: \`people.md\` · \`decisions.md\` · \`branches.md\` · \`log/YYYY-MM.md\`"

if [ ! -e "$VAULT/README.md" ]; then
  sed -n '/^## Rules/,$p' "$SKILL_DIR/SKILL.md" | sed '1s/.*/# Vault rules/' > "$VAULT/README.md"
  echo "created README.md"
fi

mk people.md "# People

| Who | Side | Role | Notes |
|---|---|---|---|"

mk decisions.md "# Decisions

Newest first.

| Date | Decision | Why | Details |
|---|---|---|---|"

mk branches.md "# Branches

| Branch | Purpose | State (last checked ${TODAY}) |
|---|---|---|"

mk "log/${MONTH}.md" "# Log: ${MONTH}

Newest first. A few lines per session; details live in the topic files.

## ${TODAY}
- Vault created (mode: ${MODE})."

# ---- pointer blocks -------------------------------------------------------------------------------------------

MARK="<!-- knowledge-vault -->"
PRIVATE_NOTE=" The vault is not part of this repo: don't commit it unless asked."
SHARED_NOTE=" The vault is committed with the code and read by the whole team."

# Claude Code imports the index, so it is in context from the first message.
block_import() { # vault path, note
  cat <<EOF

${MARK}
# Knowledge vault (vault skill)

Knowledge vault for this project: \`$1/\`. Its index is loaded below.
- Read efficiently: only the index loads automatically. Open a topic file only when needed; grep its headings first.
- Always keep it updated without being asked (decisions, drafts sent, deploys, new facts, open items), following the
  vault skill. Never write secrets there.$2

@$1/INDEX.md
EOF
}

# Every other agent is told to read the index; this works whether or not the agent supports imports or skills.
block_read() { # vault path, note
  cat <<EOF

${MARK}
## Knowledge vault (vault skill)

This project keeps its notes in a knowledge vault: \`$1/\`.
- At the start of every session, read \`$1/INDEX.md\` (it is short). Open a topic file it lists only when the task
  needs it; grep its headings first.
- Always keep the vault updated without being asked (decisions, drafts sent, deploys, new facts, open items), following
  the vault skill. If your tool has no vault skill, the rules are in \`$1/README.md\`. Never write secrets there.$2
EOF
}

append_once() { # file, block, vault path as written in the block
  if grep -qsF "$MARK" "$1" || grep -qsF "$3/INDEX.md" "$1"; then return 0; fi
  mkdir -p "$(dirname "$1")"
  printf '%s\n' "$2" >> "$1"
  echo "updated $1"
}

exclude() { # pattern for .git/info/exclude
  [ "$IS_GIT" = 1 ] || return 0
  local excl
  excl="$(cd "$REPO" && git rev-parse --git-path info/exclude)"
  case "$excl" in /*) ;; *) excl="$REPO/$excl" ;; esac
  mkdir -p "$(dirname "$excl")"
  grep -qxF "$1" "$excl" 2>/dev/null || { echo "$1" >> "$excl"; echo "excluded $1 in $excl"; }
}

tracked() { # checkout, path relative to it
  [ "$IS_GIT" = 1 ] && git -C "$1" ls-files --error-unmatch "$2" >/dev/null 2>&1
}

exclude_pattern() { # file relative to the repo: root files as plain names (as before), nested ones anchored
  case "$1" in */*) echo "/$1" ;; *) echo "$1" ;; esac
}

# The pointer files for this run: "file|kind", kind = import or read.
POINTERS=()
if [ "$MODE" = in-repo-shared ]; then
  has_agent claude && POINTERS+=("CLAUDE.md|import")
else
  has_agent claude && POINTERS+=("CLAUDE.local.md|import")
fi
has_agent agents && POINTERS+=("AGENTS.md|read")
has_agent gemini && POINTERS+=("GEMINI.md|read")
for f in ${ALSO[@]+"${ALSO[@]}"}; do POINTERS+=("${f#./}|read"); done

block_for() { # kind, vault path, note
  if [ "$1" = import ]; then block_import "$2" "$3"; else block_read "$2" "$3"; fi
}

link_private() { # checkout
  local co="$1" entry file kind
  for entry in ${POINTERS[@]+"${POINTERS[@]}"}; do
    file="${entry%|*}" kind="${entry#*|}"
    if tracked "$co" "$file"; then
      echo
      echo "$file is tracked in git in $co, so it was left alone (a private vault must not be committed)."
      echo "To point that agent at the vault, add this to its personal instructions file instead"
      echo "(for example ~/.codex/AGENTS.md or ~/.gemini/GEMINI.md), or use --mode in-repo-shared:"
      block_read "$TILDE_VAULT" "$PRIVATE_NOTE"
      echo
    else
      append_once "$co/$file" "$(block_for "$kind" "$TILDE_VAULT" "$PRIVATE_NOTE")" "$TILDE_VAULT"
    fi
  done
}

if [ "$MODE" = in-repo-shared ]; then
  for entry in ${POINTERS[@]+"${POINTERS[@]}"}; do
    file="${entry%|*}" kind="${entry#*|}"
    append_once "$REPO/$file" "$(block_for "$kind" "$REL_VAULT" "$SHARED_NOTE")" "$REL_VAULT"
  done
  ATTR="$REPO/.gitattributes"
  for pat in "$REL_VAULT/log/*.md merge=union" "$REL_VAULT/decisions.md merge=union"; do
    grep -qxF "$pat" "$ATTR" 2>/dev/null || { echo "$pat" >> "$ATTR"; echo "added '$pat' to .gitattributes"; }
  done
  echo "Commit the vault, the instruction files and .gitattributes to share it with the team."
else
  for entry in ${POINTERS[@]+"${POINTERS[@]}"}; do
    file="${entry%|*}"
    tracked "$REPO" "$file" || exclude "$(exclude_pattern "$file")"
  done
  [ "$MODE" = in-repo ] && exclude "/${VAULT#"$MAIN"/}/"
  if [ "$IS_GIT" = 1 ]; then
    git -C "$REPO" worktree list --porcelain | sed -n 's/^worktree //p' | while IFS= read -r wt; do
      [ -d "$wt" ] && link_private "$wt"
    done
  else
    link_private "$REPO"
  fi
  [ -d "$VAULT/.git" ] || { git -C "$VAULT" init -q && echo "git init in vault (no commit)"; }
fi

echo "vault: $VAULT (mode: $MODE; agents:$(echo "$AGENTS" | tr ',' ' ')${ALSO[@]+ also: ${ALSO[*]}})"
