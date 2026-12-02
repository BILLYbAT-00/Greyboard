import json
import plistlib
import re
import runpy
import shutil
import subprocess
import sys
import tempfile
import time
from datetime import datetime
from pathlib import Path

PROJECT = Path.cwd()
SRC = PROJECT / "GreyboardInteraction.swift"
RELEASES = PROJECT / "releases"
INSTALL_DIR = Path.home() / "Applications"
INSTALLED = INSTALL_DIR / "Greyboard.app"
CERT_NAME = "Greyboard Local"
BUNDLE_ID = "local.greyboard.app"
STATUS_FILE = Path("/tmp/greyboard-hotkey-status.txt")
FRAMEWORKS = ["Cocoa", "CoreGraphics", "CryptoKit",
              "QuickLookThumbnailing", "QuickLookUI", "Carbon"]


def die(msg, code=1):
    print("STOP:", msg)
    sys.exit(code)


def find_identity():
    out = subprocess.run(["security", "find-identity", "-p", "codesigning"],
                         capture_output=True, text=True).stdout
    m = re.search(r'([0-9A-F]{40})\s+"%s"' % re.escape(CERT_NAME), out)
    return m.group(1) if m else None


AGENT_LABEL = "local.greyboard.app"
AGENT_PLIST = Path.home() / "Library/LaunchAgents" / (AGENT_LABEL + ".plist")


def _agent_domain():
    import os
    return f"gui/{os.getuid()}"


def agent_unload():
    # If the auto-restart agent is active, unload it first, so it does not
    # relaunch the old version in the middle of an update.
    if AGENT_PLIST.exists():
        subprocess.run(["launchctl", "bootout", f"{_agent_domain()}/{AGENT_LABEL}"],
                       capture_output=True)
        time.sleep(1)


def agent_load():
    if not AGENT_PLIST.exists():
        return False
    r = subprocess.run(["launchctl", "bootstrap", _agent_domain(), str(AGENT_PLIST)],
                       capture_output=True, text=True)
    if r.returncode != 0:
        print("Could not load the auto-restart agent:", r.stderr.strip())
        return False
    return True


def stop_app():
    agent_unload()
    _stop_app_raw()
    # A deliberate stop is not a crash: clear the "running" marker.
    (Path.home() / "Library/Logs/Greyboard/running.marker").unlink(missing_ok=True)


def _stop_app_raw():
    subprocess.run(["pkill", "-x", "Greyboard"], stderr=subprocess.DEVNULL)
    subprocess.run(["pkill", "-f", "Greyboard.hotkey-test"],
                   stderr=subprocess.DEVNULL)
    for _ in range(25):
        if subprocess.run(["pgrep", "-x", "Greyboard"],
                          capture_output=True).returncode != 0:
            return
        time.sleep(0.2)
    subprocess.run(["pkill", "-9", "-x", "Greyboard"],
                   stderr=subprocess.DEVNULL)
    time.sleep(0.5)


def launch_and_report():
    if not INSTALLED.exists():
        print("No installed app to launch.")
        return
    STATUS_FILE.unlink(missing_ok=True)
    if not agent_load():
        subprocess.run(["open", str(INSTALLED)])
    print("Launched", INSTALLED, "- waiting 6 seconds for startup ...")
    time.sleep(6)
    text = STATUS_FILE.read_text(errors="replace") if STATUS_FILE.exists() else ""
    lines = text.strip().splitlines()
    print("----- startup status (last lines) -----")
    for line in lines[-8:]:
        print(line)
    print("----- end -----")
    if "TAP INSTALLED enabled=true" in text:
        print("SHORTCUT READY: the keyboard shortcut is installed.")
    elif "CREATION FAILED" in text:
        print("ACCESSIBILITY NEEDED (one time only):")
        print("  System Settings > Privacy & Security > Accessibility >")
        print("  switch Greyboard ON (or click + and add it from", INSTALL_DIR, ").")
        print("  Then quit Greyboard from the Dock and open it again.")
    else:
        print("No shortcut status found yet. If Command + J does not work,")
        print("tell me and paste this output.")


def build_app(candidate, app_dir, version, identity):
    macos = app_dir / "Contents" / "MacOS"
    macos.mkdir(parents=True)
    plist = {
        "CFBundleName": "Greyboard",
        "CFBundleDisplayName": "Greyboard",
        "CFBundleIdentifier": BUNDLE_ID,
        "CFBundleExecutable": "Greyboard",
        "CFBundlePackageType": "APPL",
        "CFBundleShortVersionString": "0.7",
        "CFBundleVersion": str(version),
        "LSMinimumSystemVersion": "15.0",
        "NSPrincipalClass": "NSApplication",
        "NSHighResolutionCapable": True,
    }
    with open(app_dir / "Contents" / "Info.plist", "wb") as f:
        plistlib.dump(plist, f)
    cmd = ["swiftc", str(candidate), "-o", str(macos / "Greyboard"),
           "-target", "arm64-apple-macosx15.0"]
    for fw in FRAMEWORKS:
        cmd += ["-framework", fw]
    print("Compiling ...")
    if subprocess.run(cmd).returncode != 0:
        die("BUILD FAILED. Nothing was changed.")
    print("Signing with", CERT_NAME, "...")
    if subprocess.run(["codesign", "--force", "--deep", "--sign", identity,
                       str(app_dir)]).returncode != 0:
        die("SIGNING FAILED. Nothing was changed.")
    if subprocess.run(["codesign", "--verify", "--deep", "--strict",
                       str(app_dir)]).returncode != 0:
        die("SIGNATURE CHECK FAILED. Nothing was changed.")
    libs = subprocess.run(["otool", "-L", str(macos / "Greyboard")],
                          capture_output=True, text=True).stdout
    if "DarwinFoundation3" in libs:
        die("This build needs libswift_DarwinFoundation3, which macOS 15 does "
            "not have, so it would crash at launch. Nothing was changed.")


def read_metas():
    metas = []
    for p in sorted(RELEASES.glob("*/meta.json")):
        try:
            metas.append((p.parent, json.loads(p.read_text())))
        except Exception:
            pass
    return metas


def apply_update(spec_path):
    spec_path = Path(spec_path)
    if not spec_path.exists():
        die(f"patch file not found: {spec_path}")
    if not SRC.exists():
        die("GreyboardInteraction.swift not found. Run this from the project folder.")
    identity = find_identity()
    if not identity:
        die(f"signing identity '{CERT_NAME}' not found in your keychain.")

    spec = runpy.run_path(str(spec_path))
    name = spec["NAME"]
    edits = spec.get("EDITS", [])
    forbid = spec.get("FORBID", [])
    repeatable = spec.get("REPEATABLE", False)

    text = SRC.read_text()
    problems = []
    for label, old, _ in edits:
        n = text.count(old)
        if n != 1:
            problems.append(f"{label}: expected exactly 1 match, found {n}")
    for s in forbid:
        if s in text:
            problems.append(f"already present: {s[:60]!r}")
    if not repeatable:
        for _, m in read_metas():
            if m.get("name") == name and not m.get("rolled_back"):
                problems.append(f"update '{name}' is already applied")
    if problems:
        print("STOP: source does not match what this update expects. Nothing changed.")
        for p in problems:
            print("  -", p)
        sys.exit(1)

    new = text
    for _, old, repl in edits:
        new = new.replace(old, repl, 1)

    RELEASES.mkdir(exist_ok=True)
    stamp = datetime.now().strftime("%Y%m%d-%H%M%S")
    rel = RELEASES / f"{stamp}-{name}"
    root_checkpoint = PROJECT / f"GreyboardInteraction_before-{name}-{stamp}.swift"
    if rel.exists() or root_checkpoint.exists():
        die("release or checkpoint name already exists; refusing to overwrite.")
    version = len(read_metas()) + 1

    work = Path(tempfile.mkdtemp(prefix="work-", dir=str(RELEASES)))
    try:
        candidate = work / "candidate.swift"
        candidate.write_text(new)
        new_app = work / "Greyboard.app"
        build_app(candidate, new_app, version, identity)

        rel.mkdir()
        shutil.copy2(SRC, rel / "before-source.swift")
        shutil.copy2(SRC, root_checkpoint)
        shutil.copy2(spec_path, rel / "patch.py")
        print(f"Source checkpoint: {root_checkpoint.name}")

        stop_app()
        INSTALL_DIR.mkdir(exist_ok=True)
        before_app = False
        if INSTALLED.exists():
            (rel / "before-app").mkdir()
            shutil.move(str(INSTALLED), str(rel / "before-app" / "Greyboard.app"))
            before_app = True
        try:
            shutil.copytree(new_app, INSTALLED, symlinks=True)
            if subprocess.run(["codesign", "--verify", "--deep", "--strict",
                               str(INSTALLED)]).returncode != 0:
                raise RuntimeError("installed copy failed signature check")
        except Exception as e:
            print("INSTALL FAILED:", e)
            if INSTALLED.exists():
                shutil.rmtree(INSTALLED, ignore_errors=True)
            if before_app:
                shutil.move(str(rel / "before-app" / "Greyboard.app"), str(INSTALLED))
                print("Previous app restored.")
            sys.exit(1)

        shutil.copy2(candidate, SRC)
        shutil.copy2(SRC, rel / "after-source.swift")
        (rel / "meta.json").write_text(json.dumps({
            "name": name, "stamp": stamp, "version": version,
            "before_app": before_app, "rolled_back": False}, indent=2))
    finally:
        shutil.rmtree(work, ignore_errors=True)

    print()
    print(f"UPDATE APPLIED: {name} (release {version})")
    print(f"Previous version kept in: {rel}")
    print("To undo this update:  python3 greyboard-update.py --rollback")
    print()
    launch_and_report()
    time.sleep(2)
    if subprocess.run(["pgrep", "-x", "Greyboard"],
                      capture_output=True).returncode != 0:
        print()
        print("NEW VERSION IS NOT RUNNING (it stopped right after launch).")
        print("Rolling back automatically to the previous working version ...")
        print()
        rollback()
        print()
        print("The update was undone. Send me the newest file in")
        print("~/Library/Logs/DiagnosticReports that starts with Greyboard, or this output.")


def rollback():
    metas = [(d, m) for d, m in read_metas() if not m.get("rolled_back")]
    if not metas:
        die("no update to roll back.")
    rel, meta = metas[-1]
    print(f"Rolling back: {meta['name']} ({rel.name})")
    stop_app()
    if INSTALLED.exists():
        (rel / "rolled-back-app").mkdir(exist_ok=True)
        shutil.move(str(INSTALLED), str(rel / "rolled-back-app" / "Greyboard.app"))
    if meta.get("before_app"):
        shutil.move(str(rel / "before-app" / "Greyboard.app"), str(INSTALLED))
    shutil.copy2(SRC, rel / "source-at-rollback.swift")
    shutil.copy2(rel / "before-source.swift", SRC)
    meta["rolled_back"] = True
    (rel / "meta.json").write_text(json.dumps(meta, indent=2))
    print("Rolled back: previous app and source restored.")
    if not meta.get("before_app"):
        print("(This was the first install, so there is no earlier app to restore.)")
    launch_and_report()


def list_releases():
    metas = read_metas()
    if not metas:
        print("No releases yet.")
    for d, m in metas:
        flag = " (rolled back)" if m.get("rolled_back") else ""
        print(f"{m['version']:>3}  {d.name}{flag}")


def main():
    if len(sys.argv) != 2:
        die("usage: greyboard-update.py patches/NAME.py | --rollback | --list")
    arg = sys.argv[1]
    if arg == "--rollback":
        rollback()
    elif arg == "--list":
        list_releases()
    else:
        apply_update(arg)


main()
