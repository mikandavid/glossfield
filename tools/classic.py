"""Reconstruct the original Aero desktop from pinned, separately credited artwork."""

import argparse
import hashlib
import json
import re
import shutil
import tempfile
import zipfile
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

from build import ROOT, run
from session import DATA, LABEL, atomic

from icons import require

SPEC = ROOT / "themes/microsoft"
NOTICE = (
    "Windows XP and Windows 7 icons and wallpapers © Microsoft and respective authors. "
    "Start artwork by TheRealBYK. External artwork is not open source or covered by MIT."
)
WALLS = {"Bliss.jpg", "Harmony.jpg", "ms.zip"}
NOSTALGIA = "Microsoft_Nostalgic_Windows_Wallpaper_4k.jpg"
NOSTALGIA_SHA = "8f9a38bfc0f5670eb8d92e92539719c1086abee4313930f4ad1fd1e7ad6d305e"


def load(name):
    return json.loads((SPEC / name).read_text())


def revision():
    digest = hashlib.sha256()
    for path in [*sorted(SPEC.glob("*.json")), ROOT / "tools/GlassArt.mm", Path(__file__)]:
        digest.update(path.read_bytes())
    return digest.hexdigest()


def fetch(url, destination):
    run(
        "/usr/bin/curl",
        "-q",
        "--fail",
        "--location",
        "--silent",
        "--show-error",
        "--retry",
        "2",
        "--max-time",
        "240",
        "--proto",
        "=https",
        "--proto-redir",
        "=https",
        "--user-agent",
        "Glossfield/0.2 (https://github.com/mikandavid/glossfield)",
        "--max-filesize",
        "180000000",
        "-o",
        destination,
        url,
    )


def download(temp, wallpapers):
    urls = {
        key + ".zip": f"https://codeload.github.com/{entry['repo']}/zip/{entry['commit']}"
        for key, entry in load("sources.json").items()
    }
    for name, (url, _) in load("artwork.json").items():
        if wallpapers or name not in WALLS:
            urls[name] = url
    print(
        "Fetching Microsoft icons, Start artwork and vintage app icons from pinned sources…",
        flush=True,
    )
    with ThreadPoolExecutor(max_workers=4) as pool:
        list(pool.map(lambda name: fetch(urls[name], temp / name), urls))


def materialize(output, temp, wallpapers):
    # Never extract arbitrary paths. Verify each selected Git blob rather than
    # relying on GitHub's generated zip container being byte-for-byte stable.
    raw = output / "Raw"
    raw.mkdir()
    for tag, entry in load("sources.json").items():
        with zipfile.ZipFile(temp / (tag + ".zip")) as z:
            for key, (path, sha) in entry["files"].items():
                item = z.getinfo(f"{tag}-{entry['commit']}/{path}")
                require(item.file_size < 4_000_000, "Unexpected icon size")
                data = z.read(item)
                content = b"blob " + str(len(data)).encode() + b"\0" + data
                require(
                    hashlib.sha1(content).hexdigest() == sha, "Unexpected upstream icon: " + key
                )
                (raw / (key + Path(path).suffix)).write_bytes(data)
    for name, (_, sha) in load("artwork.json").items():
        if name in WALLS and not wallpapers:
            continue
        src = temp / name
        require(
            hashlib.sha256(src.read_bytes()).hexdigest() == sha, "Unexpected upstream file: " + name
        )
        if name == "ms.zip":
            with zipfile.ZipFile(src) as z:
                photo = z.read(NOSTALGIA)
                require(
                    hashlib.sha256(photo).hexdigest() == NOSTALGIA_SHA, "Nostalgia image mismatch"
                )
                (output / "Wallpapers/Nostalgia.jpg").write_bytes(photo)
        else:
            shutil.copyfile(src, (output / "Wallpapers" if name in WALLS else raw) / name)
    renderer = temp / "GlassArt"
    run(
        "/usr/bin/clang++",
        "-std=c++17",
        "-fobjc-arc",
        "-framework",
        "AppKit",
        ROOT / "tools/GlassArt.mm",
        "-o",
        renderer,
    )
    run(renderer.resolve(), cwd=output)
    shutil.rmtree(raw)


def local_art(source, output, wallpapers):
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
    for key in ["Start_button", "Start_Button_hover", "Start_Button_pressed", "chrome2011"]:
        original = output / "Art" / (key + (".png.png" if key == "chrome2011" else ".svg.png"))
        if original.exists():
            original.rename(output / "Art" / (key + ".png"))


def catalog(root):
    mapping = load("mapping.json")

    def source(key):
        path = root / "Art" / (key + ".png")
        require(path.is_file(), f"Incomplete artwork: missing {key}")
        return path

    for name, key in mapping["shell"].items():
        shutil.copyfile(source(key), root / "Shell" / (name + ".png"))
    result = {"names": {}, "bundles": {}}
    for name, app in mapping["apps"].items():
        key = app["icons"][0]
        if key.startswith("library:"):
            # Keep original illustrations in the normal library. They can be
            # updated without reinstalling a theme or duplicating the images.
            continue
        rel = source(key).relative_to(root).as_posix()
        result["names"][name.lower()] = rel
        if app["bundleID"]:
            result["bundles"][app["bundleID"].lower()] = rel
    atomic(root / "catalog.json", json.dumps(result, sort_keys=True).encode())
    (root / "NOTICE.txt").write_text(NOTICE + "\n")
    (root / "version").write_text(revision())
    print(
        f"Ready: {len(list((root / 'Art').glob('*.png')))} images · {len(mapping['apps'])} app mappings"
    )


def prepare(output, temp, source=None, wallpapers=True, download_files=True):
    for directory in ["Art", "Wallpapers", "Shell"]:
        (output / directory).mkdir(parents=True, exist_ok=True)
    if source:
        local_art(source, output, wallpapers)
    else:
        if download_files:
            download(temp, wallpapers)
        materialize(output, temp, wallpapers)
    catalog(output)


def ensure(source=None, wallpapers=True):
    dest = DATA / "Classic"
    marker = dest / "version"
    if not source and marker.is_file() and marker.read_text() == revision():
        required = ["catalog.json", "Shell/orb.png", "Shell/orb-hover.png", "Shell/orb-pressed.png"]
        if wallpapers:
            required.extend("Wallpapers/" + n + ".jpg" for n in ("Bliss", "Harmony", "Nostalgia"))
        if all((dest / k).is_file() for k in required):
            return
    print(NOTICE, flush=True)
    DATA.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(dir=DATA) as work:
        tmp = Path(work)
        staged = tmp / "Classic"
        prepare(staged, tmp, source, wallpapers)
        # Preserve existing wallpapers and any user's additional files.
        (staged / "version").unlink()
        shutil.copytree(staged, dest, dirs_exist_ok=True)
        atomic(marker, revision().encode())


def cli(argv):
    parser = argparse.ArgumentParser(prog="./glossfield classic", description=NOTICE)
    parser.add_argument("--licensed", action="store_true", help=argparse.SUPPRESS)
    parser.add_argument("--from-zip", type=Path, help="Import a complete Aero art archive offline")
    parser.add_argument(
        "--wallpapers", action="store_true", help="Include all three original wallpapers"
    )
    parser.add_argument("--off", action="store_true", help="Disable Microsoft icons")
    args = parser.parse_args(argv)
    if not args.off:
        ensure(args.from_zip, args.wallpapers)
    run("/usr/bin/defaults", "write", LABEL, "UseClassic", "-bool", str(not args.off))
    print("Restart Glossfield to apply.")
