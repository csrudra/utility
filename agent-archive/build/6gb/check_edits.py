#!/usr/bin/env python3
"""Checks a 6 GB edition patch table against the source tree it was written for.

The Windows side (`harness/patch-6gb.ps1`) does the same work in PowerShell; this
is the maintenance tool: it verifies every anchor, applies the table to a copy,
and re-applies it to prove the result is idempotent. Use it after an upstream
commit moves or after editing the table.

    python3 build/6gb/check_edits.py --source /path/to/VIctory-NVIDIA
    python3 build/6gb/check_edits.py --target ccs03 --source /path/to/CCS03
    python3 build/6gb/check_edits.py --source . --groups core,lto

Exit code 0 only when every edit matched exactly once, no marker was already
present, and a second application changed nothing.

If `tree_sitter` and `tree_sitter_rust` happen to be installed, every patched
Rust file is also parsed for syntax errors. That check is optional: it is not
what decides the exit code.
"""
from __future__ import annotations

import argparse
import json
import re
import pathlib
import shutil
import sys
import tempfile

HERE = pathlib.Path(__file__).resolve().parent


def targets() -> dict:
    return json.loads((HERE / "targets.json").read_text(encoding="utf-8"))


def target_dir(name: str) -> pathlib.Path:
    """The folder holding one target's table and new files."""
    folder = HERE / name
    if not (folder / "edits.json").is_file():
        known = ", ".join(t["id"] for t in targets()["targets"])
        sys.exit(f"no target {name!r} (have: {known})")
    return folder


def load_table(folder: pathlib.Path) -> list[dict]:
    table = json.loads((folder / "edits.json").read_text(encoding="utf-8"))
    if not isinstance(table, list) or not table:
        sys.exit("edits.json is not a non-empty array")
    for entry in table:
        for key in ("group", "file", "find", "replace", "why", "marker"):
            if key not in entry or not str(entry[key]):
                sys.exit(f"edits.json: entry for {entry.get('file')!r} lacks {key!r}")
    return table


def check_against_target(name: str, table: list[dict]) -> None:
    """What targets.json says this table must be.

    A table that parses is not the same as the shipped table: one entry from the
    other target parses fine and fails much later, in the build. These are the
    two invariants that catch it - the entry count and the group set.
    """
    spec = next((t for t in targets()["targets"] if t["id"] == name), None)
    if spec is None:
        sys.exit(f"target {name!r} is not in targets.json")
    expected = spec.get("expected_entries")
    if expected and len(table) != expected:
        sys.exit(
            f"edits.json for {name} has {len(table)} entries, targets.json expects {expected} "
            f"- this is not the table that ships (REPAIR-TABLES.bat restores it)"
        )
    allowed = set(spec.get("allowed_groups") or [])
    if allowed:
        used = {entry["group"] for entry in table}
        stray = sorted(used - allowed)
        if stray:
            sys.exit(
                f"edits.json for {name} uses groups this target does not: {', '.join(stray)} "
                f"(allowed: {', '.join(sorted(allowed))}) - another target's table?"
            )


def check_toml(table: list[dict], root: pathlib.Path, groups: set[str]) -> list[str] | None:
    """Parse every Cargo.toml the table edits.

    tree-sitter checked the Rust files and nothing checked the TOML, so an edit
    that inserted `lto` above the `lto` already in `[profile.release]` produced a
    duplicate key that only the compiler saw. tomllib rejects duplicate keys, so
    this is the check that belongs here.
    """
    try:
        import tomllib
    except ImportError:
        return None
    problems: list[str] = []
    for name in sorted({e["file"] for e in table if e["group"] in groups and e["file"].endswith(".toml")}):
        path = root / name
        if not path.is_file():
            problems.append(f"{name}: missing after patching")
            continue
        try:
            tomllib.loads(path.read_text(encoding="utf-8"))
        except Exception as exc:  # tomllib.TOMLDecodeError, plus duplicates
            problems.append(f"{name}: {exc}")
    return problems


def check_wiring(table: list[dict], root: pathlib.Path, folder: pathlib.Path) -> list[str]:
    """The module a table ships must be declared, and every symbol it calls must exist.

    A table can apply perfectly and still describe an edition that does nothing:
    budget.rs can be copied into the tree while lib.rs never declares it, so the
    crate has no `victory_core::budget` and the `Budget` command the table adds to
    main.rs cannot compile. Anchors, idempotence and syntax all pass in that state.
    """
    problems: list[str] = []
    new_root = folder / "new-files"
    for shipped in sorted(new_root.rglob("*.rs")) if new_root.is_dir() else []:
        rel = shipped.relative_to(new_root)
        target = root / rel
        if not target.is_file():
            problems.append(f"{rel.as_posix()} was not copied into the tree")
            continue
        # a module file is only a module if its parent declares it
        if rel.parent.as_posix() == "crates/victory-core/src":
            lib = root / "crates/victory-core/src/lib.rs"
            declaration = f"pub mod {rel.stem};"
            if not lib.is_file() or declaration not in lib.read_text(encoding="utf-8"):
                problems.append(
                    f"{rel.as_posix()} is shipped but {declaration!r} is not in "
                    f"crates/victory-core/src/lib.rs - the crate cannot see the module"
                )
        # every `budget::symbol` the tree calls must be defined in the module
        defined = set(
            re.findall(r"pub (?:fn|const|struct|enum|static) (\w+)", target.read_text(encoding="utf-8"))
        )
        for source in root.rglob("*.rs"):
            if "target" in source.parts:
                continue
            for used in re.findall(
                rf"victory_core::{re.escape(rel.stem)}::(\w+)", source.read_text(encoding="utf-8")
            ):
                if used not in defined:
                    problems.append(
                        f"{source.relative_to(root).as_posix()} calls "
                        f"victory_core::{rel.stem}::{used}, which {rel.as_posix()} does not define"
                    )
    return problems


def apply(table: list[dict], root: pathlib.Path, groups: set[str], write: bool) -> dict:
    stats = {"applied": 0, "already": 0, "skipped": 0, "failed": []}
    for entry in table:
        if entry["group"] not in groups:
            stats["skipped"] += 1
            continue
        path = root / entry["file"]
        if not path.is_file():
            stats["failed"].append((entry["file"], "file is missing"))
            continue
        text = path.read_text(encoding="utf-8")
        if entry["marker"] in text:
            stats["already"] += 1
            continue
        count = text.count(entry["find"])
        if count != 1:
            stats["failed"].append(
                (entry["file"], f"anchor occurs {count} times, expected exactly 1")
            )
            continue
        if write:
            path.write_text(text.replace(entry["find"], entry["replace"]), encoding="utf-8")
        stats["applied"] += 1
    return stats


def copy_new_files(root: pathlib.Path, folder: pathlib.Path) -> list[str]:
    copied = []
    for source in (folder / "new-files").rglob("*"):
        if source.is_file():
            dest = root / source.relative_to(folder / "new-files")
            dest.parent.mkdir(parents=True, exist_ok=True)
            shutil.copyfile(source, dest)
            copied.append(str(dest.relative_to(root)))
    return copied


def rust_syntax(files: list[str], root: pathlib.Path) -> list[str] | None:
    """Syntax problems per file, or None when the optional parser is absent."""
    try:
        import tree_sitter
        import tree_sitter_rust
    except ImportError:
        return None
    parser = tree_sitter.Parser(tree_sitter.Language(tree_sitter_rust.language()))
    problems = []
    for name in files:
        if not name.endswith(".rs"):
            continue
        data = (root / name).read_bytes()
        tree = parser.parse(data)
        stack = [tree.root_node]
        while stack:
            node = stack.pop()
            if node.type == "ERROR" or node.is_missing:
                line = node.start_point[0] + 1
                problems.append(f"{name}:{line}: {node.type}")
            stack.extend(node.children)
    return problems


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--source", required=True, help="root of the extracted source tree")
    parser.add_argument(
        "--target",
        default=None,
        help="which target in targets.json (default: its 'default' entry)",
    )
    parser.add_argument(
        "--groups", default="core,levels,lto", help="comma separated groups (default: all)"
    )
    args = parser.parse_args()

    source = pathlib.Path(args.source).resolve()
    if not (source / "Cargo.toml").is_file():
        print(f"not a source tree (no Cargo.toml): {source}", file=sys.stderr)
        return 2
    groups = {g.strip() for g in args.groups.split(",") if g.strip()}

    name = args.target or targets()["default"]
    folder = target_dir(name)
    table = load_table(folder)
    check_against_target(name, table)
    print(f"target: {name}  ({folder.name}/edits.json)")
    print(f"{len(table)} edits in the table; groups: {', '.join(sorted(groups))}")

    first = apply(table, source, groups, write=False)
    if first["failed"]:
        print("FAILED against this tree:", file=sys.stderr)
        for name, why in first["failed"]:
            print(f"  {name}: {why}", file=sys.stderr)
        return 1
    fresh = len(table) - first["already"] - first["skipped"]
    print(f"  would apply {fresh}, already present {first['already']}, skipped {first['skipped']}")

    with tempfile.TemporaryDirectory() as tmp:
        copy = pathlib.Path(tmp) / "tree"
        shutil.copytree(source, copy, ignore=shutil.ignore_patterns("target", ".git"))
        one = apply(table, copy, groups, write=True)
        copied = copy_new_files(copy, folder)
        two = apply(table, copy, groups, write=True)
        print(f"  applied to a copy: {one['applied']} edits, {len(copied)} new files")
        if one["failed"] or two["applied"]:
            print("FAILED: the table is not idempotent", file=sys.stderr)
            for name, why in one["failed"]:
                print(f"  {name}: {why}", file=sys.stderr)
            return 1
        print(f"  second pass applied {two['applied']} (must be 0), "
              f"{two['already']} recognised as already applied")

        touched = sorted({e["file"] for e in table if e["group"] in groups}) + [
            f for f in copied if f.endswith(".rs")
        ]
        toml_problems = check_toml(table, copy, groups)
        if toml_problems is None:
            print("  toml: skipped (python < 3.11, no tomllib)")
        elif toml_problems:
            print("the TOML the table edits does not parse:", file=sys.stderr)
            for problem in toml_problems:
                print(f"  {problem}", file=sys.stderr)
            return 1
        else:
            print("  toml: every edited Cargo.toml parses, no duplicate keys")

        wiring = check_wiring(table, copy, folder)
        if wiring:
            print("the table does not wire what it ships:", file=sys.stderr)
            for problem in wiring:
                print(f"  {problem}", file=sys.stderr)
            return 1
        else:
            print(f"  wiring: {len(list((folder / 'new-files').rglob('*.rs'))) } new module(s) declared and reachable")

        problems = rust_syntax(touched, copy)
        if problems is None:
            print("  syntax: skipped (install tree_sitter + tree_sitter_rust to check)")
        elif problems:
            print("syntax errors in patched files:", file=sys.stderr)
            for problem in problems[:20]:
                print(f"  {problem}", file=sys.stderr)
            return 1
        else:
            print(f"  syntax: {len(touched)} files parsed, no errors")

    print("OK")
    return 0


if __name__ == "__main__":
    sys.exit(main())
