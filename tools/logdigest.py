#!/usr/bin/env python3
"""Turns a profile bundle (or any log folder) into one readable digest.

The emulator writes `tracing` text lines:

    2026-12-01T07:12:34.567890Z  INFO victory_gpu::host: the card's memory: ...
    2026-12-01T07:12:35.100000Z  WARN victory_gpu::resource: ...

Eighty of those every five seconds are frame statistics, which is why a run's
log is unreadable. This parses every line into a structured event, then writes:

    digest.jsonl   one JSON object per event (ts, level, target, msg, fields)
    digest.json    the aggregates: counts, numeric series, warnings, events
    digest.md      the readable summary: what broke, what changed over time

Unknown files (a timeline, a CSV, a launcher log) are not an error: unmatched
lines are kept as `raw` events, so nothing is silently dropped.

    python3 tools/logdigest.py <bundle-or-log-folder> [--out <dir>]
"""
from __future__ import annotations

import argparse
import collections
import json
import pathlib
import re
import statistics
import sys

# tracing_subscriber::fmt with .with_target(true), no ANSI:
# 2026-12-01T07:12:34.567890Z  INFO victory_gpu::host: message key=value
LINE = re.compile(
    r"^(?P<ts>\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(?:\.\d+)?(?:Z|[+-]\d{2}:\d{2}))"
    r"\s+(?P<level>[A-Z]{4,5})\s+(?P<target>[^\s:]+(?:::[^\s:]+)*):\s?(?P<msg>.*)$"
)
FIELDS = re.compile(r'(?<![\w"])([A-Za-z_][A-Za-z0-9_]*)=("(?:[^"\\]|\\.)*"|[^\s,]+)')
NUM = re.compile(r"^-?\d+(?:\.\d+)?$")

# Lines worth reading first. Not a classifier: a reading aid.
INTERESTING = (
    "device lost", "device removed", "out of memory", "allocation fail", "evict",
    "budget", "dropped", "drop ", "missing", "fail", "error", "panic", "reset",
    "timeout", "dlss", "streamline", "framegen", "frame gen", "budget exceeded",
    "no room", "refus",
)

TEXT_EXT = {".log", ".txt", ".jsonl", ".csv", ".json", ".md"}


def read_text(path: pathlib.Path) -> str:
    data = path.read_bytes()
    for encoding in ("utf-8", "utf-16", "cp1252"):
        try:
            return data.decode(encoding)
        except (UnicodeDecodeError, UnicodeError):
            continue
    return data.decode("utf-8", "replace")


def events_from(path: pathlib.Path) -> list[dict]:
    out: list[dict] = []
    for number, raw in enumerate(read_text(path).splitlines(), 1):
        line = raw.rstrip("\r")
        if not line.strip():
            continue
        match = LINE.match(line)
        if not match:
            out.append({"file": path.name, "line": number, "kind": "raw", "text": line[:400]})
            continue
        message = match.group("msg")
        fields = {}
        for key, value in FIELDS.findall(message):
            fields[key] = value.strip('"')
        # A message that is only fields is a statistics line; keep the prose too.
        prose = FIELDS.sub("", message).strip()
        out.append({
            "file": path.name, "line": number, "kind": "event",
            "ts": match.group("ts"), "level": match.group("level").strip(),
            "target": match.group("target"), "msg": prose[:300] or "(fields only)",
            "fields": fields,
        })
    return out


def slug(message: str) -> str:
    """A short, stable name for the line a number came from."""
    words = re.sub(r"[^A-Za-z0-9]+", " ", message).split()[:4]
    return "-".join(words).lower() or "line"


def series(events: list[dict]) -> dict:
    """Numeric fields over time, per (target, message, field).

    The message is part of the key: `mb` in "texture queue reached its line"
    and `mb` in "budget" are different quantities, and merging them would hide
    exactly what a reader is looking for.
    """
    values: dict[tuple[str, str], list[float]] = collections.defaultdict(list)
    for event in events:
        for key, value in (event.get("fields") or {}).items():
            if NUM.match(value):
                values[(event["target"], f"{slug(event['msg'])}::{key}")].append(float(value))
    out = {}
    for (target, key), numbers in values.items():
        if len(numbers) < 2:
            continue
        out[f"{target}::{key}"] = {
            "n": len(numbers),
            "min": min(numbers),
            "p50": statistics.median(numbers),
            "max": max(numbers),
            "last": numbers[-1],
        }
    return dict(sorted(out.items(), key=lambda kv: -kv[1]["n"]))


def normalise(message: str) -> str:
    """Same warning said many times (a number in it) counts as one."""
    return re.sub(r"\d+(?:\.\d+)?", "<n>", message)[:160]


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("bundle", help="folder with logs (a profile bundle)")
    parser.add_argument("--out", default=None, help="where to write the digest (default: the folder)")
    args = parser.parse_args()

    root = pathlib.Path(args.bundle).resolve()
    if not root.is_dir():
        print(f"not a folder: {root}", file=sys.stderr)
        return 2
    out = pathlib.Path(args.out).resolve() if args.out else root
    out.mkdir(parents=True, exist_ok=True)

    files = sorted(p for p in root.iterdir() if p.is_file() and p.suffix.lower() in TEXT_EXT)
    if not files:
        print(f"no log/text files in {root}", file=sys.stderr)
        return 2

    events: list[dict] = []
    for path in files:
        events.extend(events_from(path))
    structured = [e for e in events if e["kind"] == "event"]
    raw = [e for e in events if e["kind"] == "raw"]

    with (out / "digest.jsonl").open("w", encoding="utf-8") as handle:
        for event in events:
            handle.write(json.dumps(event, ensure_ascii=False) + "\n")

    levels = collections.Counter(e["level"] for e in structured)
    targets = collections.Counter(e["target"] for e in structured)
    stamps = [e["ts"] for e in structured]
    warnings: collections.Counter = collections.Counter()
    first_seen: dict[str, str] = {}
    last_seen: dict[str, str] = {}
    for event in structured:
        if event["level"] in ("WARN", "ERROR"):
            key = f"[{event['level']}] {event['target']}: {normalise(event['msg'])}"
            warnings[key] += 1
            first_seen.setdefault(key, event["ts"])
            last_seen[key] = event["ts"]
    numbers = series(structured)

    interesting: dict[str, dict] = {}
    for event in structured:
        text = (event["msg"] + " " + " ".join(f"{k}={v}" for k, v in (event["fields"] or {}).items())).lower()
        if any(word in text for word in INTERESTING):
            key = f"{event['target']}: {normalise(event['msg'])}"
            entry = interesting.setdefault(key, {"n": 0, "first": event["ts"], "last": event["ts"]})
            entry["n"] += 1
            entry["last"] = event["ts"]

    raw_files = collections.Counter(e["file"] for e in raw)

    digest = {
        "files": [p.name for p in files],
        "lines": len(events),
        "events": len(structured),
        "raw_lines": len(raw),
        "span": {"first": stamps[0], "last": stamps[-1]} if stamps else None,
        "levels": dict(levels),
        "targets": dict(targets.most_common(20)),
        "warnings": [
            {"what": key, "n": n, "first": first_seen[key], "last": last_seen[key]}
            for key, n in warnings.most_common(40)
        ],
        "series": numbers,
        "interesting": [
            {"what": key, **entry} for key, entry in sorted(interesting.items(), key=lambda kv: -kv[1]["n"])[:40]
        ],
        "raw_files": dict(raw_files),
    }
    (out / "digest.json").write_text(json.dumps(digest, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")

    # ------------------------------------------------------------------ md --
    md: list[str] = []
    md.append("# Log digest\n")
    md.append(f"{len(files)} file(s), {len(events)} lines: {len(structured)} structured, {len(raw)} unmatched.\n")
    if digest["span"]:
        md.append(f"Time span: `{digest['span']['first']}` → `{digest['span']['last']}`\n")
    if levels:
        md.append("Levels: " + ", ".join(f"{k}={v}" for k, v in levels.most_common()) + "\n")
    if out != root:
        md.append(f"\nParsed from `{root}`.\n")

    md.append("\n## What broke (warnings and errors, deduplicated)\n")
    if not digest["warnings"]:
        md.append("_None. Not one WARN or ERROR line._\n")
    for entry in digest["warnings"][:20]:
        md.append(f"- x{entry['n']}  {entry['what']}  _({entry['first']} → {entry['last']})_")
    md.append("")

    md.append("\n## Numbers that moved (numeric fields, per source)\n")
    if not numbers:
        md.append("_No numeric fields logged twice._\n")
    else:
        md.append("| field | n | min | p50 | max | last |")
        md.append("|---|---|---|---|---|---|")
        for key, stats in list(numbers.items())[:30]:
            md.append(
                f"| `{key}` | {stats['n']} | {stats['min']:g} | {stats['p50']:g} | {stats['max']:g} | {stats['last']:g} |"
            )
        md.append("")

    md.append("\n## Where time went (lines worth reading first)\n")
    if not digest["interesting"]:
        md.append("_Nothing matched the reading list (memory, device, drop, DLSS, fail)._")
    for entry in digest["interesting"][:25]:
        md.append(f"- x{entry['n']}  {entry['what']}")
    md.append("")

    md.append("\n## Sources\n")
    for target, count in targets.most_common(15):
        md.append(f"- `{target}` — {count} lines")
    if raw_files:
        md.append("")
        md.append("Unmatched lines (a timeline, a CSV, a launcher log) are kept as `raw` in `digest.jsonl`:")
        for name, count in raw_files.most_common():
            md.append(f"- `{name}` — {count} lines")
    md.append("")

    (out / "digest.md").write_text("\n".join(md) + "\n", encoding="utf-8")
    print(f"wrote {out / 'digest.json'}, {out / 'digest.jsonl'}, {out / 'digest.md'}")
    print(f"  {len(structured)} events, {len(raw)} raw lines, {len(warnings)} distinct warnings")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
