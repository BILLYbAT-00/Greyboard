import plistlib
import shutil
import subprocess
import sys
from datetime import datetime
from pathlib import Path

SRC = Path("GreyboardInteraction.swift")
NEW = Path("Greyboard.app.new")
FINAL = Path("Greyboard.app")
stamp = datetime.now().strftime("%Y%m%d-%H%M%S")

if not SRC.exists():
    print("STOP: GreyboardInteraction.swift not found here. Nothing changed.")
    sys.exit(1)
if NEW.exists():
    print(f"STOP: {NEW} already exists from an earlier attempt. Nothing changed.")
    sys.exit(1)

checkpoint = Path(f"GreyboardInteraction_before-app-bundle-{stamp}.swift")
if checkpoint.exists():
    print("STOP: checkpoint name already exists; refusing to overwrite.")
    sys.exit(1)
shutil.copy2(SRC, checkpoint)
print(f"Source checkpoint: {checkpoint}")

macos = NEW / "Contents" / "MacOS"
macos.mkdir(parents=True)

plist = {
    "CFBundleName": "Greyboard",
    "CFBundleDisplayName": "Greyboard",
    "CFBundleIdentifier": "local.greyboard.app",
    "CFBundleExecutable": "Greyboard",
    "CFBundlePackageType": "APPL",
    "CFBundleShortVersionString": "0.7",
    "CFBundleVersion": "1",
    "LSMinimumSystemVersion": "15.0",
    "NSPrincipalClass": "NSApplication",
    "NSHighResolutionCapable": True,
}
with open(NEW / "Contents" / "Info.plist", "wb") as f:
    plistlib.dump(plist, f)

command = [
    "swiftc", str(SRC),
    "-o", str(macos / "Greyboard"),
    "-target", "arm64-apple-macosx15.0",
    "-framework", "Cocoa",
    "-framework", "CoreGraphics",
    "-framework", "CryptoKit",
    "-framework", "QuickLookThumbnailing",
    "-framework", "QuickLookUI",
    "-framework", "Carbon",
]
print("Compiling ...")
result = subprocess.run(command)
if result.returncode != 0:
    print("BUILD FAILED. Nothing was swapped in.")
    sys.exit(result.returncode)

print("Signing (ad-hoc) ...")
if subprocess.run(["codesign", "--force", "--deep", "--sign", "-", str(NEW)]).returncode != 0:
    print("SIGNING FAILED. Nothing was swapped in.")
    sys.exit(1)
if subprocess.run(["codesign", "--verify", "--deep", "--strict", str(NEW)]).returncode != 0:
    print("SIGNATURE VERIFY FAILED. Nothing was swapped in.")
    sys.exit(1)

if FINAL.exists():
    moved = Path(f"Greyboard.app.previous-{stamp}")
    if moved.exists():
        print("STOP: backup name already exists; refusing to overwrite.")
        sys.exit(1)
    FINAL.rename(moved)
    print(f"Existing Greyboard.app moved aside to {moved}")

NEW.rename(FINAL)
print()
print("APP BUILT AND SIGNED: Greyboard.app")
print("Old 'Greyboard' executable and Greyboard.hotkey-test were not touched.")
