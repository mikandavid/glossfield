"""Per-user Dock settings. Also bundled so Restore works without the checkout."""

import json
import os
import plistlib
import subprocess as sp
import sys
import tempfile
from pathlib import Path

LABEL = "io.github.glossfield.desktop"
HOME = Path.home()
DATA = HOME / "Library/Application Support/Glossfield"
PLIST = HOME / "Library/LaunchAgents" / (LABEL + ".plist")
APP = HOME / "Applications/Glossfield.app"
EXE = APP / "Contents/MacOS/Glossfield"
GUI = f"gui/{os.getuid()}"
DEFAULTS = "/usr/bin/defaults"
SNAPSHOT = DATA / "dock.json"
PREFS = {"orientation": "bottom", "autohide": False, "magnification": False, "tilesize": 35}


def atomic(file, data):
    file.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.NamedTemporaryFile(dir=file.parent, delete=False) as temp:
        temp.write(data)
    Path(temp.name).replace(file)


def dock():
    raw = sp.check_output([DEFAULTS, "export", "com.apple.dock", "-"])
    return plistlib.loads(raw)


def write(key, value):
    if value is None:
        args = ["delete", "com.apple.dock", key]
    else:
        kind = {str: "-string", bool: "-bool", int: "-int", float: "-float"}[type(value)]
        args = ["write", "com.apple.dock", key, kind, str(value)]
    sp.run([DEFAULTS, *args], check=True)


def configure(restore=False):
    if restore and not SNAPSHOT.exists():
        return
    current = dock()
    if not SNAPSHOT.exists():
        # Never back up a list of installed apps or a whole preferences domain.
        original = {key: current.get(key) for key in PREFS}
        atomic(SNAPSHOT, json.dumps(original).encode())
    original = json.loads(SNAPSHOT.read_text())
    changed = False
    try:
        for key, target in PREFS.items():
            value = current.get(key)
            if restore:
                if value != target:  # Keep later manual changes.
                    continue
                target = original[key]
            if value != target:
                write(key, target)
                changed = True
    finally:
        if changed:
            sp.run(["/usr/bin/killall", "-u", str(os.getuid()), "Dock"], check=False)
    if restore:
        SNAPSHOT.unlink()


def restore_session():
    assert_owned()
    configure(restore=True)
    if PLIST.exists():
        PLIST.unlink()


def assert_owned():
    if PLIST.exists():
        job = plistlib.loads(PLIST.read_bytes())
        if job.get("Label") != LABEL or job.get("ProgramArguments") != [str(EXE)]:
            raise ValueError(f"Another job owns {PLIST}. Not overwriting.")
    if APP.exists():
        info = plistlib.loads((APP / "Contents/Info.plist").read_bytes())
        if APP.is_symlink() or info.get("CFBundleIdentifier") != LABEL:
            raise ValueError(f"Another app owns {APP}. Not overwriting.")


def loaded():
    return (
        sp.run(
            ["/bin/launchctl", "print", GUI + "/" + LABEL],
            stdout=sp.DEVNULL,
            stderr=sp.DEVNULL,
            check=False,
        ).returncode
        == 0
    )


def stop():
    if loaded():
        sp.run(["/bin/launchctl", "bootout", GUI + "/" + LABEL], check=True)


def start():
    if not EXE.exists():
        raise ValueError("Install Glossfield first.")
    job = {
        "Label": LABEL,
        "ProgramArguments": [str(EXE)],
        "RunAtLoad": True,
        "LimitLoadToSessionType": "Aqua",
        "ProcessType": "Interactive",
        "StandardErrorPath": str(DATA / "Glossfield.log"),
    }
    atomic(PLIST, plistlib.dumps(job))
    sp.run(["/bin/launchctl", "bootstrap", GUI, PLIST], check=True)


if __name__ == "__main__" and sys.argv[1:] == ["restore"]:
    os.umask(0o077)
    restore_session()
