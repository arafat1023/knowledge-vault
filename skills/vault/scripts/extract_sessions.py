#!/usr/bin/env python3
"""Extract readable text from agent session transcripts for a vault backfill.

Usage:
  extract_sessions.py claude <transcript-dir> --out <dir> [--since YYYY-MM-DD] [--min-len 200]
      <transcript-dir> is ~/.claude/projects/<repo path with / replaced by ->
  extract_sessions.py codex <sessions-dir> --cwd <repo-root> --out <dir> [--since ...] [--min-len 200]
      <sessions-dir> is ~/.codex/sessions; --cwd keeps sessions started in that folder or below it
      (repeat --cwd for worktrees)

Writes one <session-id>.txt per session (user messages, agent answers, compaction summaries)
and prints an overview line per session: id, first/last timestamp, branches, size.
"""
import argparse
import json
import os
import sys

AGENTS = ("claude", "codex")


def text_of(content, types=("text", "input_text", "output_text")):
    if isinstance(content, str):
        return content
    if isinstance(content, list):
        return "\n".join(
            x.get("text", "") for x in content if isinstance(x, dict) and x.get("type") in types
        )
    return ""


def records(path):
    with open(path, encoding="utf-8", errors="replace") as fh:
        for line in fh:
            try:
                yield json.loads(line)
            except ValueError:
                continue


def extract_claude(path, min_len):
    out, stamps, branches = [], [], set()
    for d in records(path):
        if d.get("timestamp"):
            stamps.append(d["timestamp"])
        if d.get("gitBranch"):
            branches.add(d["gitBranch"])
        content = (d.get("message") or {}).get("content")
        if d.get("type") == "user":
            t = text_of(content)
            if d.get("isCompactSummary"):
                out.append("\n===== SUMMARY\n" + t)
            elif t and not t.lstrip().startswith("<"):
                out.append("\n>>> USER: " + t[:1500])
        elif d.get("type") == "assistant":
            t = text_of(content)
            if len(t) >= min_len:
                out.append("\n<<< A: " + t)
    return out, stamps, branches, None


def extract_codex(path, min_len):
    out, stamps, branches, cwd = [], [], set(), None
    for d in records(path):
        p = d.get("payload") or {}
        if d.get("timestamp"):
            stamps.append(d["timestamp"])
        kind, sub = d.get("type"), p.get("type")
        if kind == "session_meta":
            cwd = p.get("cwd")
            branch = (p.get("git") or {}).get("branch")
            if branch:
                branches.add(branch)
        elif kind == "compacted":
            t = p.get("message") or text_of(p.get("replacement_history"))
            if t:
                out.append("\n===== SUMMARY\n" + str(t))
        elif kind == "event_msg" and sub == "user_message":
            t = p.get("message") or ""
            if t and not t.lstrip().startswith("<"):
                out.append("\n>>> USER: " + t[:1500])
        elif kind == "event_msg" and sub == "agent_message":
            t = p.get("message") or ""
            if len(t) >= min_len:
                out.append("\n<<< A: " + t)
    return out, stamps, branches, cwd


def under(path, roots):
    path = os.path.realpath(path)
    return any(path == r or path.startswith(r + os.sep) for r in roots)


def main():
    argv = sys.argv[1:]
    if argv and argv[0] not in AGENTS and not argv[0].startswith("-"):
        argv = ["claude"] + argv  # old form: extract_sessions.py <claude-dir> ...
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("agent", choices=AGENTS)
    ap.add_argument("dir")
    ap.add_argument("--since", default="")
    ap.add_argument("--out", required=True)
    ap.add_argument("--min-len", type=int, default=200)
    ap.add_argument("--cwd", action="append", default=[], help="codex: repo folder(s) to keep")
    a = ap.parse_args(argv)
    if a.agent == "codex" and not a.cwd:
        ap.error("codex needs --cwd <repo-root>, since its sessions from every project share one folder")
    roots = [os.path.realpath(os.path.expanduser(c)) for c in a.cwd]
    src = os.path.expanduser(a.dir)

    paths = []
    for dirpath, _, names in os.walk(src):
        paths += [os.path.join(dirpath, n) for n in names if n.endswith(".jsonl")]
        if a.agent == "claude":
            break  # one flat folder per project
    os.makedirs(a.out, exist_ok=True)

    extract = extract_claude if a.agent == "claude" else extract_codex
    for p in sorted(paths, key=os.path.getmtime):
        out, stamps, branches, cwd = extract(p, a.min_len)
        if a.agent == "codex" and not (cwd and under(cwd, roots)):
            continue
        if not stamps or (a.since and max(stamps)[:10] < a.since):
            continue
        text = "\n".join(out)
        sid = os.path.basename(p)[:-6]
        dest = os.path.join(a.out, sid + ".txt")
        with open(dest, "w", encoding="utf-8") as fh:
            fh.write(text)
        print(f"{sid} {min(stamps)[:16]} -> {max(stamps)[:16]} {sorted(branches)} {len(text) // 1024} KB {dest}")


if __name__ == "__main__":
    sys.exit(main())
