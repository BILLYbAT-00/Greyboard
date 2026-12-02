import os
import plistlib
import shutil
import subprocess
import sys
import time
from datetime import datetime
from pathlib import Path

LABEL = "local.greyboard.app"
APP = Path.home() / "Applications" / "Greyboard.app"
EXE = APP / "Contents" / "MacOS" / "Greyboard"
AGENTS = Path.home() / "Library" / "LaunchAgents"
PLIST = AGENTS / (LABEL + ".plist")
LOGDIR = Path.home() / "Library" / "Logs" / "Greyboard"
DOMAIN = f"gui/{os.getuid()}"


def launchctl(*args):
    return subprocess.run(["launchctl", *args], capture_output=True, text=True)


def loaded():
    return launchctl("print", f"{DOMAIN}/{LABEL}").returncode == 0


def stop_running():
    subprocess.run(["pkill", "-x", "Greyboard"], stderr=subprocess.DEVNULL)
    for _ in range(25):
        if subprocess.run(["pgrep", "-x", "Greyboard"],
                          capture_output=True).returncode != 0:
            break
        time.sleep(0.2)
    else:
        subprocess.run(["pkill", "-9", "-x", "Greyboard"],
                       stderr=subprocess.DEVNULL)
        time.sleep(0.5)
    (LOGDIR / "running.marker").unlink(missing_ok=True)


def report():
    print("----- launchd view of the agent -----")
    r = launchctl("print", f"{DOMAIN}/{LABEL}")
    if r.returncode != 0:
        print("agent is NOT loaded")
    else:
        for line in r.stdout.splitlines():
            s = line.strip()
            if s.startswith(("state =", "pid =", "runs =", "last exit")):
                print(" ", s)
    p = subprocess.run(["pgrep", "-lx", "Greyboard"], capture_output=True, text=True)
    print("running:", p.stdout.strip() or "no")
    log = LOGDIR / "greyboard.log"
    if log.exists():
        print("----- last lines of greyboard.log -----")
        for line in log.read_text(errors="replace").splitlines()[-6:]:
            print(line[:200])
    print("----- end -----")


def install():
    if not EXE.exists():
        print("STOP: Greyboard is not installed at", APP)
        sys.exit(1)
    LOGDIR.mkdir(parents=True, exist_ok=True)
    AGENTS.mkdir(parents=True, exist_ok=True)
    stamp = datetime.now().strftime("%Y%m%d-%H%M%S")

    if loaded():
        launchctl("bootout", f"{DOMAIN}/{LABEL}")
        time.sleep(1)
    if PLIST.exists():
        aside = AGENTS / f"{LABEL}.plist.previous-{stamp}"
        shutil.move(str(PLIST), str(aside))
        print("Existing agent file moved aside to", aside)

    # A copy already running outside the agent would make the new agent's
    # copy quit as a duplicate, leaving nothing managing it. Stop it first.
    stop_running()

    plist = {
        "Label": LABEL,
        "ProgramArguments": [str(EXE)],
        "RunAtLoad": True,
        "KeepAlive": {"SuccessfulExit": False},
        "ThrottleInterval": 10,
        "ProcessType": "Interactive",
        "LimitLoadToSessionType": "Aqua",
        "StandardOutPath": str(LOGDIR / "launchd-out.log"),
        "StandardErrorPath": str(LOGDIR / "launchd-err.log"),
    }
    with open(PLIST, "wb") as f:
        plistlib.dump(plist, f)
    print("Agent file written:", PLIST)

    r = launchctl("bootstrap", DOMAIN, str(PLIST))
    if r.returncode != 0:
        print("STOP: launchctl could not load the agent:")
        print(r.stderr.strip() or r.stdout.strip())
        sys.exit(1)
    print("Agent loaded. Waiting 8 seconds for Greyboard to start ...")
    time.sleep(8)
    report()
    print()
    print("Greyboard now starts at login and restarts itself after a crash.")
    print("Quit from the Dock stays quit. To stop it for good: "
          "python3 greyboard-agent.py uninstall")


def uninstall():
    if loaded():
        launchctl("bootout", f"{DOMAIN}/{LABEL}")
        time.sleep(1)
    if PLIST.exists():
        stamp = datetime.now().strftime("%Y%m%d-%H%M%S")
        aside = AGENTS / f"{LABEL}.plist.disabled-{stamp}"
        shutil.move(str(PLIST), str(aside))
        print("Agent file moved aside to", aside)
    stop_running()
    print("Auto-restart is off and Greyboard is stopped.")
    print("Open it again any time with: open ~/Applications/Greyboard.app")


def main():
    if len(sys.argv) != 2 or sys.argv[1] not in ("install", "uninstall", "status"):
        print("usage: greyboard-agent.py install | uninstall | status")
        sys.exit(1)
    {"install": install, "uninstall": uninstall, "status": report}[sys.argv[1]]()


main()
