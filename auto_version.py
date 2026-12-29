#!/usr/bin/env python3
import argparse, datetime, json, os, re, sys
from pathlib import Path
from typing import Dict, List, Tuple

STATE_FILE = ".version-state.json"
TARGETS_FILE = "version-targets.json"
DEFAULT_EXTENSIONS = {
    ".swift", ".py", ".kt", ".kts", ".java", ".ts", ".tsx", ".js", ".jsx",
    ".rs", ".go", ".c", ".cpp", ".cc", ".h", ".hpp", ".html", ".css", ".sh"
}
IGNORE_DIRS = {
    ".git", ".svn", ".hg", "node_modules", "__pycache__", ".venv", "venv",
    "build", "dist", "releases", ".Trash", ".gradle", ".idea", ".vscode",
    "DerivedData", "Pods"
}
IGNORE_SUFFIXES = (".app", ".dmg", ".dSYM", ".xcarchive", ".framework")

def parse_version(v: str) -> Tuple[int, int, int]:
    parts = v.strip().split(".")
    if len(parts) != 3 or not all(p.isdigit() for p in parts):
        raise ValueError(f"Invalid version '{v}'. Expected MAJOR.MINOR.PATCH.")
    return int(parts[0]), int(parts[1]), int(parts[2])

def format_version(major: int, minor: int, patch: int) -> str:
    return f"{major}.{minor}.{patch}"

def count_non_blank_lines(path: Path) -> int:
    try:
        return sum(1 for l in path.read_text(encoding="utf-8", errors="ignore").splitlines() if l.strip())
    except OSError:
        return 0

def collect_source_files(root: Path, extensions: set, exclude_files: set) -> Dict[str, int]:
    snapshot: Dict[str, int] = {}
    for dirpath, dirnames, filenames in os.walk(root):
        dirnames[:] = [d for d in dirnames if d not in IGNORE_DIRS and not d.endswith(IGNORE_SUFFIXES)]
        for fname in filenames:
            if fname in exclude_files or fname.startswith(".") or "_before-" in fname:
                continue
            fpath = Path(dirpath) / fname
            if fpath.suffix.lower() in extensions:
                snapshot[fpath.relative_to(root).as_posix()] = count_non_blank_lines(fpath)
    return dict(sorted(snapshot.items()))

def compute_line_delta(old_files: Dict[str, int], new_files: Dict[str, int]) -> Tuple[int, List[str]]:
    total_delta, changed = 0, []
    for k in sorted(set(old_files) | set(new_files)):
        diff = abs(new_files.get(k, 0) - old_files.get(k, 0))
        if diff > 0:
            total_delta += diff
            signed = new_files.get(k, 0) - old_files.get(k, 0)
            changed.append(f"{k} ({'+' if signed > 0 else ''}{signed})")
    return total_delta, changed

def advance_version(current: Tuple[int, int, int], delta: int, patch_step=50, minor_step=500, patch_cap=99, minor_cap=26, bump_major=False) -> Tuple[int, int, int]:
    major, minor, patch = current
    if bump_major:
        return major + 1, 0, 0
    if delta <= 0:
        return major, minor, patch
    if delta >= minor_step:
        minor_inc, patch_inc = delta // minor_step, (delta % minor_step) // patch_step
    elif delta >= patch_step:
        minor_inc, patch_inc = 0, delta // patch_step
    else:
        minor_inc, patch_inc = 0, 1
    patch += patch_inc
    if patch > patch_cap:
        minor_inc += patch // (patch_cap + 1)
        patch %= (patch_cap + 1)
    return major, min(minor_cap, minor + minor_inc), patch

def sync_markers(root: Path, version: str, dry_run: bool = False) -> List[str]:
    updated = []
    block_re = re.compile(r"(<!--\s*AUTO-VERSION\s*-->)\s*\d+\.\d+\.\d+\s*(<!--\s*/AUTO-VERSION\s*-->)")
    line_re = re.compile(r'(\b\d+\.\d+\.\d+\b)([^\n]*@auto-version\b)')
    scan_exts = DEFAULT_EXTENSIONS | {".md", ".plist", ".json", ".toml", ".yaml", ".yml", ".xml"}
    for dirpath, dirnames, filenames in os.walk(root):
        dirnames[:] = [d for d in dirnames if d not in IGNORE_DIRS and not d.endswith(IGNORE_SUFFIXES)]
        for fname in filenames:
            if fname in {STATE_FILE, TARGETS_FILE, "auto_version.py"} or "_before-" in fname:
                continue
            fpath = Path(dirpath) / fname
            if fpath.suffix.lower() not in scan_exts:
                continue
            try:
                orig = fpath.read_text(encoding="utf-8")
            except (OSError, UnicodeDecodeError):
                continue
            if "AUTO-VERSION" not in orig and "@auto-version" not in orig:
                continue
            mod = line_re.sub(rf"{version}\g<2>", block_re.sub(rf"\g<1>{version}\g<2>", orig))
            if mod != orig:
                updated.append(fpath.relative_to(root).as_posix())
                if not dry_run:
                    fpath.write_text(mod, encoding="utf-8")
    targets_path = root / TARGETS_FILE
    if targets_path.exists():
        cfg = json.loads(targets_path.read_text(encoding="utf-8"))
        for rule in cfg.get("targets", []):
            fpath = root / rule.get("file", "")
            if fpath.is_file():
                orig = fpath.read_text(encoding="utf-8")
                mod, n = re.subn(rule["pattern"], rule["replacement"].replace("{version}", version), orig, flags=re.M)
                if n > 0 and mod != orig:
                    updated.append(rule["file"])
                    if not dry_run:
                        fpath.write_text(mod, encoding="utf-8")
    return sorted(set(updated))

def main() -> int:
    p = argparse.ArgumentParser(description="Universal Auto-Versioning Counter")
    p.add_argument("--root", default=".")
    p.add_argument("--init", metavar="VERSION")
    p.add_argument("--major", action="store_true")
    p.add_argument("--force", action="store_true")
    p.add_argument("--dry-run", action="store_true")
    p.add_argument("--status", action="store_true")
    p.add_argument("--note", default="")
    args = p.parse_args()

    root = Path(args.root).resolve()
    state_path = root / STATE_FILE
    rules = {"patch_step_lines": 50, "minor_step_lines": 500, "patch_cap": 99, "minor_cap": 26}
    exclude = {STATE_FILE, TARGETS_FILE, "auto_version.py", "GreyboardTypecaseLab.swift"}
    cur_files = collect_source_files(root, DEFAULT_EXTENSIONS, exclude)
    now = datetime.datetime.now(datetime.timezone.utc).isoformat()

    if args.init or not state_path.exists():
        ver_str = format_version(*parse_version(args.init or "1.0.0"))
        state = {
            "version": ver_str, "rules": rules, "updated_at": now, "files": cur_files,
            "history": [{"version": ver_str, "delta_lines": 0, "note": args.note or "Initialized baseline", "timestamp": now}]
        }
        synced = sync_markers(root, ver_str, args.dry_run)
        if not args.dry_run:
            state_path.write_text(json.dumps(state, indent=2) + "\n", encoding="utf-8")
        print(f"Initialized version: {ver_str} (tracked {len(cur_files)} files, synced {len(synced)} targets)")
        return 0

    state = json.loads(state_path.read_text(encoding="utf-8"))
    rules = {**rules, **state.get("rules", {})}
    old_ver = state.get("version", "1.0.0")
    delta, changed = compute_line_delta(state.get("files", {}), cur_files)
    eff_delta = delta if delta > 0 else (1 if args.force else 0)
    new_ver = format_version(*advance_version(
        parse_version(old_ver), eff_delta,
        rules["patch_step_lines"], rules["minor_step_lines"], rules["patch_cap"], rules["minor_cap"], args.major
    ))
    if args.status:
        print(f"Current: {old_ver} | Pending delta: {delta} lines | Next: {new_ver}")
        return 0
    synced = sync_markers(root, new_ver, args.dry_run)
    if new_ver == old_ver and not synced:
        print(f"Version unchanged at {old_ver} (0 changed lines).")
        return 0
    if not args.dry_run:
        state.update({"version": new_ver, "updated_at": now, "files": cur_files})
        state.setdefault("history", []).append({
            "version": new_ver, "delta_lines": delta, "changed_files": changed[:12],
            "note": args.note or f"Auto-bump ({delta} lines changed)", "timestamp": now
        })
        state["history"] = state["history"][-50:]
        state_path.write_text(json.dumps(state, indent=2) + "\n", encoding="utf-8")
    print(f"{'[DRY RUN] ' if args.dry_run else ''}Version: {old_ver} -> {new_ver} (delta: {delta} lines, synced: {synced})")
    return 0

if __name__ == "__main__":
    raise SystemExit(main())
