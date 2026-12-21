---
name: vault
description: Per-project knowledge vault of markdown notes that every session, branch and worktree shares, so a coding agent remembers what was discussed, decided and left open. Use when the user says "vault", "vault init", "update the vault", "save this to the vault", "backfill the vault", or "tidy the vault"; when a project has a vault (an instruction file such as CLAUDE.local.md, CLAUDE.md, AGENTS.md or GEMINI.md points to a vault INDEX.md) and a decision is made, a reply or draft is sent, something is deployed, or a new fact or open item comes up; or when answering a question about past work in such a project.
---

# Knowledge vault

A folder of markdown notes about one project: its state, decisions, people and open items.
- Only a short `INDEX.md` is loaded into each session. Everything else is read on demand.
- The agent keeps it up to date as it works, so the next session can start cold and continue.
- It works with any coding agent. Agents that read `SKILL.md` skills (Claude Code, Codex, Gemini CLI, GitHub Copilot,
  Cursor and others) get these instructions as a skill. Each project's instruction file points the agent at the vault:
  Claude Code imports the index with `@`; every other agent is told to read it at the start of each session, through
  `AGENTS.md`, `GEMINI.md` or any other file the tool reads. An agent without skills follows the copy of the rules in
  the vault's own `README.md`.

## Where the vault lives (modes)

The mode is chosen at init and written on the second line of `INDEX.md` (`Mode: …`). A vault without that line is
`external`.

| Mode | Location (default) | In the project's git? | Use it when |
|---|---|---|---|
| `external` | sibling folder `<repo-parent>/<RepoName>-vault/` | No; the vault is its own git repo | Notes are private, or the repo belongs to a client. Every branch and worktree sees the same notes |
| `in-repo` | `<repo>/.vault/`, listed in `.git/info/exclude` | No; the vault is its own git repo | Same as external, but kept inside the project folder |
| `in-repo-shared` | `<repo>/.vault/`, tracked | Yes; committed with the code | The team should share the notes. They then follow branches, like code |

The pointer files that load the index:

| Agent | File | How |
|---|---|---|
| Claude Code | `CLAUDE.local.md`; `CLAUDE.md` when shared | `@<vault>/INDEX.md` import |
| Codex, Cursor, GitHub Copilot, Windsurf, Zed, OpenCode, Amp and others | `AGENTS.md` | "read INDEX.md at the start" |
| Gemini CLI | `GEMINI.md` | the same |
| Any other tool | any file it reads (`--also`), such as `.windsurfrules`, `.github/copilot-instructions.md` or Aider's `CONVENTIONS.md` | the same |

- `external` and `in-repo`: the pointer files are added to `.git/info/exclude`, which keeps them out of git without
  touching `.gitignore`. A pointer file that is already tracked is left alone, and init prints the lines to put in the
  agent's personal instructions file instead.
- `in-repo-shared`: the pointer files are committed, so every teammate's agent loads the vault.

## Layout

```
INDEX.md          one row per topic: topic | status (dated) | file. Auto-loaded: keep it under ~40 lines
README.md         the writing rules (copied from this skill)
people.md         who is who, role, how to deal with them
decisions.md      dated decisions, newest first: date | decision | why | details file
branches.md       active branches: purpose and state
topics/<area>/*.md full working notes: plans, drafts as sent, findings with file:line, commands, open items
topics/_archive/  finished topics, out of the index
log/YYYY-MM.md    a few lines per session: done, pending, pointer to the topic file
```

## Commands

Claude Code calls these `/vault …`; in Codex, mention the skill (`$vault init`); other agents pick the skill up when
the user says "vault init" or similar. The scripts are in this skill's `scripts/` folder.

### `vault init`
Ask which mode the user wants if they haven't said (default `external`), and which coding tools they use if it isn't
clear. Then run:

```
scripts/init.sh <repo-root> [--mode external|in-repo|in-repo-shared] [--path <vault-path>]
                [--agents claude,agents,gemini] [--also <instruction-file>]...
```

`--agents` defaults to `claude,agents` plus `gemini` when Gemini CLI is installed. Tool names that read `AGENTS.md`
(`codex`, `cursor`, `copilot`, `windsurf`, `zed`, `opencode`, `amp`) count as `agents`. For a tool that reads some other
file, pass that file with `--also`.

It is safe to re-run. It creates the layout and templates, writes the pointer files for the chosen agents, keeps local
pointers out of git, and runs `git init` in the vault for the two private modes (no commit). In `in-repo-shared` mode it
also marks `log/*.md` and `decisions.md` as `merge=union` in `.gitattributes`, so branches that each add lines merge
cleanly.

It links every existing worktree. A worktree created later needs init run again with the same options.
If a pointer file is already tracked in a private mode, the script leaves it alone and prints the lines to add by hand
(for example to `~/.codex/AGENTS.md` or `~/.gemini/GEMINI.md`); tell the user.

Then ask whether to backfill from past sessions.

### `vault update`
At the end of a piece of work, or whenever the rule below triggers:
1. **Topic file:** write the latest state at the top, with a `Last updated: YYYY-MM-DD` line; history goes below. For a
   topic that tracks work in progress, these headings are a good default: `## Current state`, `## Open`, `## Holds`,
   `## History`. Reference notes (architecture, setup) can use whatever headings fit.
2. **`decisions.md`:** one row if anything was decided, including the user's choices about wording, scope or what to
   leave out.
3. **`INDEX.md`:** update that topic's status cell, or add a row. Keep it to one line.
4. **`log/YYYY-MM.md`:** 1–4 bullets under today's date, each ending with `→ <topic file>`.
5. **`people.md` / `branches.md`:** only if someone new appeared or a branch changed.

Move untracked notes or drafts left in the repo into `topics/` and fix any paths that point to them.

### `vault backfill [days]`
Rebuild the notes from past agent sessions of this project:
1. Extract the transcripts to text:
   - Claude Code: `python3 scripts/extract_sessions.py claude ~/.claude/projects/<repo path with / replaced by -> --since YYYY-MM-DD --out <scratch>`
   - Codex: `python3 scripts/extract_sessions.py codex ~/.codex/sessions --cwd <repo-root> --since YYYY-MM-DD --out <scratch>`

   - Other tools: ask the user to export the conversations as text or markdown, then read those files.

   The script writes one text file per session, containing the user messages, the substantive answers and any compaction
   summaries.
2. Read the small files yourself. Hand very large ones to a subagent if you have one, asking only for facts *missing*
   from the existing topic files. Tell it never to copy secrets.
3. Write or extend the topic files as in `vault update`, adding a dated "Updates" section where a file already exists.

### `vault tidy`
Upkeep, when the user asks or the index feels long:
1. Run `python3 scripts/tidy.py <vault>`. It is read-only and prints token sizes and findings: index over ~800 tokens,
   long status cells, topic files over ~4,000 tokens, statuses older than 14 days, broken links, likely secrets. The
   limits are flags (`--index-max`, `--topic-max`, `--stale-days`).
2. Fix what it reports: shorten status cells, split big topic files by heading, move finished topics to
   `topics/_archive/` and drop their index rows, remove any secret. Ask before archiving a topic whose state is unclear;
   if the user may come back to it, mark its status "Dormant: …" (or "hold"), which tidy no longer flags as stale.

## Rules
- **Read efficiently.** Rely on the index. Before opening a topic file, `grep -n '^## '` it and read only the section you need. Never read the whole vault.
- **Always update, without being asked.** Triggers: a decision, a draft or reply sent, a deploy or migration, a new fact about systems or people, an open item created or closed. Update in the same turn, briefly. Don't announce it at length.
- **Write enough for a cold start.** A new session must be able to continue from the topic file alone. Include IDs, commits, file:line references, exact commands, what was sent and to whom, the user's decisions with their reasons, and what's pending. Put detail in topic files, never in `INDEX.md`.
- **No secrets.** Never write passwords, keys, tokens or connection strings that contain credentials. Say where the secret lives instead ("secrets.env on host X"). Before finishing, grep any new text for anything that looks like a secret.
- **Dates are absolute** (2026-12-20), never "yesterday" or "Monday".
- **Don't duplicate the code or git history.** Point to the branch, commit or file instead.
- **Know who can read it.** A private vault (`external`, `in-repo`) is internal: drafts for clients go in topic files, but strip internal names, costs, IPs and option labels before anything is sent. A shared vault (`in-repo-shared`) is read by everyone with access to the repo: keep personal opinions about people and anything confidential out of it.
- **Edit in place; other sessions may be writing too.** Re-read the file just before editing, change only the line or section you mean to, and never rewrite a whole vault file from memory.
- **Closed is closed; holds are deliberate.** When the user says to drop an item or not raise it again, remove it from the open lists and mark it closed. When they choose to wait or defer something, record it as a hold with the reason (under `## Holds` or in `decisions.md`). Later sessions must not re-suggest either.
- **Messages as sent.** If the user drafts replies or emails here, store the version they actually sent (when they paste it), not the draft, with a short note of what it answered.
- **Say how solid a fact is** when it will be shared outside or acted on: "(checked in DB 2026-12-20)", "(code, file:line)", "(told by X, unverified)".
- **Agent memory vs vault.** If the agent has its own memory, that holds how to work with this user (preferences, corrections). The vault holds project facts, state and decisions. Don't write the same thing to both.
- **Never commit on your own.** In a private mode, commit the vault's own repo only when the user asks. In `in-repo-shared` mode the notes are ordinary project files: they go into the user's commits like any other change.
- If a fact in the vault conflicts with the code or the live system, trust what you just checked and fix the vault.
