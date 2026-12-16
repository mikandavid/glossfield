"""Optional, local-only import. Microsoft icons are NOT open-source artwork."""

import argparse
import hashlib
import json
import re
import shutil
import subprocess as sp
import tempfile
import zipfile
from pathlib import Path
from urllib.parse import quote

from build import ROOT, run
from session import DATA, LABEL, atomic

from icons import require

SPEC = ROOT / "themes/microsoft"
NOTICE = (
    "Microsoft Windows icons and wallpapers © Microsoft and respective authors. "
    "Start artwork by TheRealBYK. Not open source. No license is granted by Glossfield."
)


def fetch(url, destination):
    run(
        "/usr/bin/curl",
        "--fail",
        "--location",
        "--silent",
        "--show-error",
        "--retry",
        "2",
        "--max-time",
        "180",
        "--proto",
        "=https",
        "--proto-redir",
        "=https",
        "--max-filesize",
        "180000000",
        "-o",
        destination,
        url,
    )


def save_blob(blob, digest, path):
    # Compare against the pinned Git object IDs, not mutable branch tips.
    content = b"blob " + str(len(blob)).encode() + b"\0" + blob
    require(hashlib.sha1(content).hexdigest() == digest, f"Upstream file mismatch: {path.name}")
    path.write_bytes(blob)


def fetch_art(output, temp, wallpapers):
    sources = json.loads((SPEC / "sources.json").read_text())
    for tag, source in sources.items():
        repo, rev = source["repo"], source["commit"]
        base = f"https://raw.githubusercontent.com/{repo}/{rev}/"
        if tag in ("WindowsResources", "win7-start-orbs"):
            if tag == "WindowsResources" and not wallpapers:
                continue
            for key, (member, digest) in source["files"].items():
                raw = temp / "download"
                fetch(base + quote(member), raw)
                folder = "Shell" if key == "orb" else "Wallpapers"
                path = output / folder / (key + Path(member).suffix)
                save_blob(raw.read_bytes(), digest, path)
                if key == "orb":
                    run(
                        "/usr/bin/sips",
                        "-s",
                        "format",
                        "png",
                        "-Z",
                        "180",
                        path,
                        "--out",
                        output / "Shell/orb.png",
                    )
            continue
        print(f"Importing {len(source['files'])} Microsoft icons from {repo}…", flush=True)
        archive = temp / (tag + ".zip")
        fetch(f"https://codeload.github.com/{repo}/zip/{rev}", archive)
        with zipfile.ZipFile(archive) as z:
            for key, (member, digest) in source["files"].items():
                item = z.getinfo(f"{tag}-{rev}/{member}")
                require(item.file_size < 4_000_000, "Unexpected icon size")
                save_blob(z.read(item), digest, output / "Art" / (key + Path(member).suffix))


def local_art(source, output, wallpapers):
    # Read images individually. Never extract paths or run code from the archive.
    with zipfile.ZipFile(source) as z:
        require(len(z.infolist()) < 1600, "Unexpected collection size")
        total = 0
        for item in z.infolist():
            name = item.filename
            if not (
                re.fullmatch(r"Art/[A-Za-z0-9._()-]+\.png", name)
                or (wallpapers and re.fullmatch(r"Wallpapers/[A-Za-z0-9_-]+\.jpg", name))
            ):
                continue
            total += item.file_size
            require(total < 120_000_000 and item.file_size < 15_000_000, "Unexpected artwork size")
            (output / name).write_bytes(z.read(item))
        shutil.copyfile(output / "Art/Start_button.svg.png", output / "Shell/orb.png")


def catalog(root):
    mapping = json.loads((SPEC / "mapping.json").read_text())
    files = {f.stem: f for f in (root / "Art").iterdir()}
    for shell, key in mapping["shell"].items():
        if shell == "orb":
            continue
        path = files[key]
        # AppKit sniffs ICO files, but shell images use a consistent PNG format.
        dest = root / "Shell" / (shell + ".png")
        if path.suffix == ".ico":
            run("/usr/bin/sips", "-s", "format", "png", path, "--out", dest, stdout=sp.DEVNULL)
        else:
            shutil.copyfile(path, dest)
    result = {"names": {}, "bundles": {}}
    for name, app in mapping["apps"].items():
        if not app.get("useByDefault", True):
            continue
        rel = files[app["icons"][0]].relative_to(root).as_posix()
        result["names"][name.lower()] = rel
        result["bundles"][app["bundleID"].lower()] = rel
    atomic(root / "catalog.json", json.dumps(result, sort_keys=True).encode())
    (root / "NOTICE.txt").write_text(NOTICE + "\n")
    print(f"Imported {len(files)} images • {len(result['names'])} active mappings")


def prepare(output, temp, source=None, wallpapers=False):
    for directory in ["Art", "Wallpapers", "Shell"]:
        (output / directory).mkdir(parents=True, exist_ok=True)
    if source:
        local_art(source, output, wallpapers)
    else:
        fetch_art(output, temp, wallpapers)
    catalog(output)


def cli(argv):
    parser = argparse.ArgumentParser(prog="./glossfield classic", description=NOTICE)
    parser.add_argument("--licensed", action="store_true", help="Confirm you may use these assets")
    parser.add_argument(
        "--from-zip", type=Path, help="Import your own Art/*.png collection, offline"
    )
    parser.add_argument(
        "--wallpapers", action="store_true", help="Include Bliss and Harmony in the wallpaper menu"
    )
    parser.add_argument("--off", action="store_true", help="Disable the Microsoft icon layer")
    args = parser.parse_args(argv)
    print(NOTICE)
    if not args.off:
        require(args.licensed, "Only if authorized, run again with --licensed.")
        DATA.mkdir(parents=True, exist_ok=True)
        with tempfile.TemporaryDirectory(dir=DATA) as work:
            temp = Path(work)
            output = temp / "Classic"
            prepare(output, temp, args.from_zip, args.wallpapers)
            dest = DATA / "Classic"
            # Keep any existing wallpaper still in use.
            shutil.copytree(output, dest, dirs_exist_ok=True)
    run("/usr/bin/defaults", "write", LABEL, "UseClassic", "-bool", str(not args.off))
    print("Restart Glossfield to apply.")
