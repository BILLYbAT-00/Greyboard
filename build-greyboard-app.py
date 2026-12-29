import subprocess, sys
raise SystemExit(subprocess.run(["python3", "greyboard-update.py", "--sync"]).returncode)
