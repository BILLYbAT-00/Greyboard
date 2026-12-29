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
              "QuickLookThumbnailing", "QuickLookUI", "Metal",
              "LocalAuthentication", "ImageIO"]
HELPER_FRAMEWORKS = ["Cocoa", "CoreGraphics", "CoreImage", "Metal",
                     "ImageIO", "ScreenCaptureKit", "Vision", "VisionKit"]


def die(msg, code=1):
    print("STOP:", msg)
    sys.exit(code)


def resolve_sdk_path():
    try:
        out = subprocess.check_output(["xcrun", "--show-sdk-path"], text=True).strip()
        if out and Path(out).exists():
            return out
    except Exception:
        pass
    fallback = "/Library/Developer/CommandLineTools/SDKs/MacOSX15.5.sdk"
    if Path(fallback).exists():
        return fallback
    die("macOS SDK not found. Install Xcode Command Line Tools (xcode-select --install).")


def find_identity():
    override = os.environ.get("GREYBOARD_SIGN_IDENTITY", "").strip()
    if override:
        return override
    out = subprocess.run(
        ["security", "find-identity", "-p", "codesigning"],
        capture_output=True, text=True
    ).stdout
    m = re.search(r'([0-9A-F]{40})\s+"%s"' % re.escape(CERT_NAME), out)
    if m:
        return m.group(1)
    return "-"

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


def read_auto_version():
    state_f = PROJECT / ".version-state.json"
    if state_f.exists():
        try:
            return json.loads(state_f.read_text()).get("version", "1.2.0")
        except Exception:
            pass
    return "1.2.0"


def build_app(candidate, app_dir, version, identity):
    macos = app_dir / "Contents" / "MacOS"
    macos.mkdir(parents=True)
    short_ver = read_auto_version()
    plist = {
        "CFBundleName": "Greyboard",
        "CFBundleDisplayName": "Greyboard",
        "CFBundleIdentifier": BUNDLE_ID,
        "CFBundleExecutable": "Greyboard",
        "CFBundlePackageType": "APPL",
        "CFBundleShortVersionString": short_ver,
        "CFBundleVersion": str(version),
        "LSMinimumSystemVersion": "15.0",
        "NSPrincipalClass": "NSApplication",
        "NSHighResolutionCapable": True,
    }
    icon_src = PROJECT / "Greyboard.icns"
    if icon_src.exists():
        resources = app_dir / "Contents" / "Resources"
        resources.mkdir(parents=True, exist_ok=True)
        shutil.copy2(icon_src, resources / "Greyboard.icns")
        plist["CFBundleIconFile"] = "Greyboard"
    with open(app_dir / "Contents" / "Info.plist", "wb") as f:
        plistlib.dump(plist, f)
    sources = [str(candidate)]
    typecase_mod = PROJECT / "GreyboardTypecaseModule.swift"
    if typecase_mod.exists():
        sources.append(str(typecase_mod))
    sources_dir = PROJECT / "Sources"
    if sources_dir.exists():
        for extra in sorted(sources_dir.glob("*.swift")):
            sources.append(str(extra))
    cmd = ["swiftc", *sources, "-O", "-parse-as-library", "-o", str(macos / "Greyboard"),
           "-target", "arm64-apple-macosx15.0",
           "-sdk", resolve_sdk_path()]
    for fw in FRAMEWORKS:
        cmd += ["-framework", fw]
    print("Compiling ...")
    if subprocess.run(cmd).returncode != 0:
        die("BUILD FAILED. Nothing was changed.")
    bin_path = macos / "Greyboard"
    RELEASES.mkdir(exist_ok=True)
    dsym_out = RELEASES / f"Greyboard-r{version}-v{short_ver}.app.dSYM"
    if dsym_out.exists():
        shutil.rmtree(dsym_out, ignore_errors=True)
    if subprocess.run(["dsymutil", str(bin_path), "-o", str(dsym_out)]).returncode != 0:
        die("DSYMUTIL FAILED. Nothing was changed.")
    if subprocess.run(["strip", str(bin_path)]).returncode != 0:
        die("STRIP FAILED. Nothing was changed.")
    helper_dir = PROJECT / "HelperSources"
    if helper_dir.exists():
        helper_sources = [str(p) for p in sorted(helper_dir.glob("*.swift"))]
        if helper_sources:
            helper_bin = macos / "GreyboardScreenScanHelper"
            hcmd = ["swiftc", *helper_sources, "-O", "-parse-as-library", "-o", str(helper_bin),
                    "-target", "arm64-apple-macosx15.0",
                    "-sdk", resolve_sdk_path()]
            for fw in HELPER_FRAMEWORKS:
                hcmd += ["-framework", fw]
            print("Compiling ScreenScan helper ...")
            if subprocess.run(hcmd).returncode != 0:
                die("HELPER BUILD FAILED. Nothing was changed.")
            subprocess.run(["strip", str(helper_bin)])
    print("Signing with", "ad-hoc (-)" if identity == "-" else CERT_NAME, "...")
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


def backup_greyboard_user_data(keep_last=15):
    import time
    app_sup = Path.home() / "Library" / "Application Support" / "Greyboard"
    if not app_sup.exists():
        return
    backups_root = app_sup / "Backups"
    backups_root.mkdir(parents=True, exist_ok=True)
    dest = backups_root / f"pre-update-{time.strftime('%Y%m%d-%H%M%S')}"
    dest.mkdir(parents=True, exist_ok=True)
    copied = 0
    for name in [
        "clipboard-history.json",
        "pinned-ids-v1.json",
        "clipboard-bin.json",
        "cleared-screenshot-keys-v1.json",
        "typecase-stats-v1.json",
        "bundles-backup.json",
    ]:
        p = app_sup / name
        if p.is_file():
            shutil.copy2(p, dest / name)
            copied += 1
    b_src = app_sup / "Clipboard" / "bundles.json"
    if b_src.is_file():
        shutil.copy2(b_src, dest / "Clipboard-bundles.json")
        copied += 1
    if copied:
        print(f"Data backup saved ({copied} files) -> {dest}")
    olds = sorted(p for p in backups_root.glob("pre-update-*") if p.is_dir())
    for stale in olds[:-keep_last]:
        shutil.rmtree(stale, ignore_errors=True)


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
    backup_greyboard_user_data()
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
        mod_src = PROJECT / "GreyboardTypecaseModule.swift"
        if mod_src.exists():
            shutil.copy2(mod_src, rel / "before-module.swift")
            shutil.copy2(mod_src, PROJECT / f"GreyboardTypecaseModule_before-{name}-{stamp}.swift")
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
    mod_src = PROJECT / "GreyboardTypecaseModule.swift"
    before_mod = rel / "before-module.swift"
    if before_mod.exists():
        if mod_src.exists():
            shutil.copy2(mod_src, rel / "module-at-rollback.swift")
        shutil.copy2(before_mod, mod_src)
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


def sync_current_source(note="Direct source sync"):
    if not SRC.exists():
        die("GreyboardInteraction.swift not found. Run this from the project folder.")
    backup_greyboard_user_data()
    identity = find_identity()
    if not identity:
        die(f"signing identity '{CERT_NAME}' not found in your keychain.")
    if (PROJECT / "auto_version.py").exists():
        subprocess.run(["python3", "auto_version.py", "--force", "--note", note], check=False)

    RELEASES.mkdir(exist_ok=True)
    stamp = datetime.now().strftime("%Y%m%d-%H%M%S")
    rel = RELEASES / f"{stamp}-sync"
    root_checkpoint = PROJECT / f"GreyboardInteraction_before-sync-{stamp}.swift"
    version = len(read_metas()) + 1

    work = Path(tempfile.mkdtemp(prefix="work-", dir=str(RELEASES)))
    try:
        candidate = work / "candidate.swift"
        shutil.copy2(SRC, candidate)
        new_app = work / "Greyboard.app"
        build_app(candidate, new_app, version, identity)

        rel.mkdir()
        shutil.copy2(SRC, rel / "before-source.swift")
        shutil.copy2(SRC, root_checkpoint)
        mod_src = PROJECT / "GreyboardTypecaseModule.swift"
        if mod_src.exists():
            shutil.copy2(mod_src, rel / "before-module.swift")
            shutil.copy2(mod_src, PROJECT / f"GreyboardTypecaseModule_before-sync-{stamp}.swift")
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
            sys.exit(1)

        shutil.copy2(SRC, rel / "after-source.swift")
        (rel / "meta.json").write_text(json.dumps({
            "name": "sync", "stamp": stamp, "version": version,
            "before_app": before_app, "rolled_back": False}, indent=2))
    finally:
        shutil.rmtree(work, ignore_errors=True)

    print()
    print(f"UPDATE INSTALLED TO {INSTALLED} (v{read_auto_version()}, release {version})")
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


def main():
    if len(sys.argv) != 2:
        die("usage: greyboard-update.py patches/NAME.py | --sync | --rollback | --list")
    arg = sys.argv[1]
    if arg == "--sync":
        sync_current_source()
    elif arg == "--rollback":
        rollback()
    elif arg == "--list":
        list_releases()
    else:
        apply_update(arg)


main()
