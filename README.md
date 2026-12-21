# knowledge-vault

A per-project memory for coding agents. A folder of plain markdown notes holds a project's state: what was decided and why,
what is open, who is who, which branch is for what. The agent reads a short index at the start of every session and keeps
the notes up to date as it works. The next session, or the next worktree or branch, starts from where the last one left off.

It is a skill in the open [Agent Skills](https://agentskills.io) format (`SKILL.md`), so it works with
**Claude Code**, **Codex**, and other agents that read skills.

## Why

Agent sessions forget. Long conversations get compacted, a new branch starts a fresh session, and the decision you
explained last week is gone. Notes in the repo get committed by accident or differ per branch. The vault fixes this:

- **Only the index is loaded.** `INDEX.md` is one line per topic (a few hundred tokens). Topic files are read only when
  a task needs them, so the vault can grow without filling the context.
- **The agent maintains it.** When a decision is made, a reply is sent, something is deployed, or an open item comes up,
  the agent updates the topic file, `decisions.md`, the index and a monthly log, without being asked.
- **Written for a cold start.** Notes keep IDs, commits, `file:line` references, exact commands and the reasons behind
  decisions, so a new session can carry on from the notes alone.
- **No secrets.** The rules forbid credentials in notes, and `tidy` scans for anything that looks like one.

## Where the vault lives

Pick a mode when you create it:

| Mode | Location | In the project's git? | Good for |
|---|---|---|---|
| `external` (default) | `<parent>/<RepoName>-vault/` next to the repo | No; it's its own git repo | Private notes, or a repo that belongs to a client. Every branch and worktree sees the same notes |
| `in-repo` | `<repo>/.vault/`, excluded via `.git/info/exclude` | No; it's its own git repo | The same, kept inside the project folder |
| `in-repo-shared` | `<repo>/.vault/`, tracked | Yes; committed with the code | Teams: everyone's agent reads and updates the same notes, and they follow branches like code |

The private modes keep everything out of the project's git without touching `.gitignore`: the pointer files
(`CLAUDE.local.md`, and `AGENTS.md` when it isn't already tracked) and the `.vault/` folder are listed in
`.git/info/exclude`. The shared mode writes the pointer into `CLAUDE.md` / `AGENTS.md` for the whole team and marks the
append-only files (`log/*.md`, `decisions.md`) as `merge=union`, so branches that each add lines merge without conflicts.

## Install

### Claude Code (plugin)

```
/plugin marketplace add arafat1023/knowledge-vault
/plugin install knowledge-vault@knowledge-vault
```

The skill is then `/knowledge-vault:vault`.

### Claude Code, Codex or both (script)

```bash
git clone https://github.com/arafat1023/knowledge-vault.git
cd knowledge-vault
./install.sh            # links the skill into ~/.claude/skills and/or ~/.codex/skills, whichever exist
```

Options: `--claude` / `--codex` to choose, `--copy` to copy instead of symlink (with a symlink, `git pull` updates
the skill), `--force` to replace an existing `vault` skill (the old one is moved out of the skills folder, as `vault-skill.bak-<date>`).

### Other agents

Copy `skills/vault/` into your agent's skills folder. If the agent doesn't support skills, point it at
`skills/vault/SKILL.md` from its instructions file.

## Use

In a project, ask the agent:

| Say | What happens |
|---|---|
| `vault init` | Asks for the mode, creates the vault, and links it to the agent (and to every git worktree) |
| `vault update` / "save this to the vault" | Writes the current state, decisions and open items. The agent also does this on its own |
| `vault backfill` | Rebuilds the notes from your past Claude Code or Codex sessions of this project |
| `vault tidy` | Reports oversized or stale files, broken links and likely secrets, then cleans up |

In Claude Code type `/vault init` (or `/knowledge-vault:vault init` with the plugin); in Codex, `$vault init`.

You can also run the setup directly:

```bash
skills/vault/scripts/init.sh <repo> [--mode external|in-repo|in-repo-shared] [--path <vault>] [--agents claude,codex]
```

### How each agent loads the index

- **Claude Code** imports it: the pointer file contains `@<vault>/INDEX.md`, so the index is in context from the first
  message.
- **Codex** has no imports, so `AGENTS.md` tells it to read `INDEX.md` at the start of every session.
- If `AGENTS.md` is already tracked and you chose a private mode, `init` leaves it alone and prints the lines to add by
  hand (for example to `~/.codex/AGENTS.md`).

## Vault layout

```
INDEX.md           one row per topic: topic | status (dated) | file   ← the only file loaded automatically
README.md          the writing rules
people.md          who is who
decisions.md       dated decisions, newest first, with the reason
branches.md        active branches and what they're for
topics/<area>/     full working notes, one file per topic
topics/_archive/   finished topics
log/YYYY-MM.md     a few lines per session
```

## Scripts

| Script | What it does |
|---|---|
| `init.sh` | Creates or re-links a vault. Safe to re-run |
| `tidy.py <vault>` | Read-only health report: token sizes, stale statuses, oversized topics, broken links, likely secrets |
| `extract_sessions.py claude\|codex …` | Turns past session transcripts into plain text for `backfill` |

They need only `bash`, `git` and Python 3, with no packages to install.

## License

MIT
