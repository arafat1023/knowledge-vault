#!/usr/bin/env python3
"""Report on a vault's health: sizes, stale statuses, oversized files, likely secrets.

Usage: tidy.py <vault-path> [--index-max 800] [--topic-max 4000] [--stale-days 14]
Read-only: it prints findings; the agent decides what to change.
"""
import argparse
import datetime as dt
import re
from pathlib import Path

SECRET_PATTERNS = [
    # The value must hold 6+ literal characters, so $VAR, ${VAR}, <value> and :'pw' are skipped.
    r"(?i)(password|passwd|pwd|secret|api[_-]?key|token)\s*[:=]\s*['\"]?[^\s'\";$<{}]{6,}",
    r"(?i)\w+://[^\s:/]+:[^\s@]{4,}@",  # credentials inside a URL
    r"-----BEGIN [A-Z ]*PRIVATE KEY-----",
    r"\b(sk|pk|rk)_(live|test)_[A-Za-z0-9]{16,}",
    r"\bAKIA[0-9A-Z]{16}\b",
    r"\bgh[pousr]_[A-Za-z0-9]{30,}",
    r"\bxox[baprs]-[A-Za-z0-9-]{10,}",
]


def tokens(text):
    return len(text) // 4


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("vault")
    ap.add_argument("--index-max", type=int, default=800)
    ap.add_argument("--topic-max", type=int, default=4000)
    ap.add_argument("--stale-days", type=int, default=14)
    a = ap.parse_args()
    root = Path(a.vault).expanduser().resolve()
    today = dt.date.today()

    files = sorted(p for p in root.rglob("*.md") if ".git" not in p.parts)
    print(f"Vault: {root}")
    print(f"{'tokens':>7}  file")
    for p in files:
        print(f"{tokens(p.read_text(errors='ignore')):>7}  {p.relative_to(root)}")

    findings = []
    index = root / "INDEX.md"
    if index.exists():
        t = index.read_text()
        n = tokens(t)
        if n > a.index_max:
            findings.append(f"INDEX.md is ~{n} tokens (limit {a.index_max}): shorten status cells or archive closed topics")
        for line in t.splitlines():
            cells = [c.strip() for c in line.strip().strip("|").split("|")]
            if len(cells) < 3 or set(cells[0]) <= {"-", " "} or cells[0] == "Topic":
                continue
            if len(cells[1]) > 200:
                findings.append(f"INDEX row '{cells[0][:40]}' status is {len(cells[1])} chars: keep it to one short line")
            # Rows marked dormant or on hold are parked on purpose; don't flag them as stale.
            parked = re.search(r"(?i)\b(dormant|on hold|hold)\b", cells[1])
            dates = re.findall(r"20\d\d-\d\d-\d\d", line)
            for f in re.findall(r"`(topics/[^`]+)`", line):
                fp = root / f
                if not fp.exists():
                    findings.append(f"INDEX points to missing file {f}")
                    continue
                stamp = max(dates) if dates else None
                m = re.search(r"Last updated:\s*(20\d\d-\d\d-\d\d)", fp.read_text(errors="ignore"))
                stamp = max(filter(None, [stamp, m.group(1) if m else None]), default=None)
                if stamp is None:
                    mtime = dt.date.fromtimestamp(fp.stat().st_mtime)
                    stamp = mtime.isoformat()
                age = (today - dt.date.fromisoformat(stamp)).days
                if age > a.stale_days and not parked:
                    findings.append(f"{f}: last dated {stamp} ({age} days): status may be stale; archive if closed")

    for p in files:
        rel = p.relative_to(root)
        text = p.read_text(errors="ignore")
        if rel.parts[0] == "topics" and "_archive" not in rel.parts and tokens(text) > a.topic_max:
            findings.append(f"{rel} is ~{tokens(text)} tokens (limit {a.topic_max}): consider splitting it")
        for i, line in enumerate(text.splitlines(), 1):
            if any(re.search(pat, line) for pat in SECRET_PATTERNS):
                findings.append(f"possible secret: {rel}:{i}")

    print("\nFindings:" if findings else "\nNo findings.")
    for f in findings:
        print(f"- {f}")


if __name__ == "__main__":
    main()
