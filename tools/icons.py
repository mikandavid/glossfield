"""Local-first icon catalog, agent workspace and contribution gates."""

import argparse
import hashlib
import json
import plistlib
import re
import shutil
import struct
import subprocess as sp
import tempfile
from pathlib import Path

from build import BUILD, ROOT, run
from session import DATA, HOME, LABEL, atomic, dock

PAINTER = ROOT / "tools/Atelier.swift"
PUBLIC = ROOT / "icons"
DRAFTS = ROOT / ".local/icons"
SLUG = r"[a-z0-9]+(?:-[a-z0-9]+)*"
BUNDLE_ID = r"[A-Za-z0-9_-]+(?:\.[A-Za-z0-9_-]+)*"
MAX_APPS = 25


def require(ok, message):
    if not ok:
        raise ValueError(message)


def png(path, sheet=False):
    require(path.is_file() and not path.is_symlink(), f"Missing regular file: {path}")
    require(path.stat().st_size <= (5_000_000 if sheet else 600_000), f"Too large: {path}")
    data = path.read_bytes()
    require(
        data.startswith(b"\x89PNG\r\n\x1a\n\0\0\0\rIHDR") and data.endswith(b"IEND\xaeB`\x82"),
        f"Not a PNG: {path}",
    )
    w, h, depth, mode = struct.unpack(">IIBB", data[16:26])
    if not sheet:
        require(
            w == h and 128 <= w <= 512 and depth == 8 and mode == 6,
            f"Expected square 128–512px RGBA8 artwork: {path}",
        )
    i = 8
    while i < len(data):
        length = int.from_bytes(data[i : i + 4], "big")
        key = data[i + 4 : i + 8]
        require(
            key not in [b"tEXt", b"iTXt", b"zTXt", b"eXIf", b"acTL"],
            f"Unexpected metadata or animation: {path}",
        )
        i += length + 12
    require(i == len(data), f"Invalid PNG framing: {path}")
    return w, h


def record(folder):
    require(re.fullmatch(SLUG, folder.name) and not folder.is_symlink(), f"Bad slug: {folder}")
    meta = folder / "app.json"
    require(
        meta.is_file() and not meta.is_symlink() and meta.stat().st_size < 2000, f"Invalid {meta}"
    )
    obj = json.loads(meta.read_text())
    require(isinstance(obj, dict) and set(obj) == {"name", "bundleIDs"}, f"Bad metadata: {meta}")
    name, ids = obj["name"], obj["bundleIDs"]
    require(
        isinstance(name, str)
        and name.isprintable()
        and 0 < len(name) <= 68
        and name.strip() == name
        and "/" not in name
        and "\\" not in name,
        f"Invalid display name in {meta}",
    )
    require(
        isinstance(ids, list)
        and all(isinstance(i, str) and re.fullmatch(BUNDLE_ID, i) for i in ids),
        f"Invalid bundle IDs in {meta}",
    )
    png(folder / "icon.png")
    for path in folder.rglob("*"):
        rel = path.relative_to(folder).as_posix()
        require(not path.is_symlink(), f"No symlinks: {path}")
        if rel in ("app.json", "icon.png", "variants", ".DS_Store"):
            continue
        require(re.fullmatch(f"variants/{SLUG}\\.png", rel), f"Unexpected icon file {path}")
        png(path)
    return obj


def index(root):
    result = {"names": {}, "bundles": {}}
    for folder in sorted(root.glob("*")):
        if folder.name in [".DS_Store", "catalog.json"]:
            continue
        app = record(folder)
        for field, keys in [("names", [app["name"]]), ("bundles", app["bundleIDs"])]:
            for key in keys:
                require(key.lower() not in result[field], f"Duplicate mapping: {key}")
                result[field][key.lower()] = folder.name + "/icon.png"
    return result


def sync(source=PUBLIC, target=None):
    target = target or DATA / "Icons"
    mapping = index(source)
    for rel in set(mapping["names"].values()):
        atomic(target / rel, (source / rel).read_bytes())
    atomic(target / "catalog.json", json.dumps(mapping, sort_keys=True).encode())
    print(f"Installed {len(mapping['names'])} mappings in {target.name}.")


def scan():
    """List user-facing apps only; do not crawl inside bundles or send paths anywhere."""
    known = index(PUBLIC)
    catalogs = [DATA / "Local/catalog.json"]
    if (
        sp.run(
            ["/usr/bin/defaults", "read", LABEL, "UseClassic"], check=False, capture_output=True
        ).stdout.strip()
        != b"0"
    ):
        catalogs.append(DATA / "Classic/catalog.json")
    for local in [index(DRAFTS), *[json.loads(p.read_text()) for p in catalogs if p.exists()]]:
        for k in known:
            known[k].update(local[k])
    roots = [Path("/Applications"), HOME / "Applications", Path("/System/Applications")]
    seen = set()
    pinned = {
        t.get("tile-data", {}).get("bundle-identifier", "")
        for t in dock().get("persistent-apps", [])
    }
    result = []
    for root in roots:
        for path in [*root.glob("*.app"), *(root / "Utilities").glob("*.app")]:
            try:
                p = plistlib.loads((path / "Contents/Info.plist").read_bytes())
            except (OSError, ValueError, plistlib.InvalidFileException):
                continue
            bid, name = p.get("CFBundleIdentifier", ""), path.stem
            if not isinstance(bid, str) or not re.fullmatch(BUNDLE_ID, bid) or bid in seen:
                continue
            seen.add(bid)
            if (
                bid == "io.github.glossfield.desktop"
                or p.get("LSBackgroundOnly")
                or p.get("LSUIElement")
            ):
                continue
            if bid.lower() in known["bundles"] or name.lower() in known["names"]:
                continue
            result.append({"name": name, "bundleID": bid, "pinned": bid in pinned})
    print(json.dumps(sorted(result, key=lambda a: (not a["pinned"], a["name"].lower())), indent=2))


def atelier(action, src, dest):
    swift, exe = PAINTER, BUILD / "atelier"
    BUILD.mkdir(exist_ok=True)
    if not exe.exists() or swift.stat().st_mtime > exe.stat().st_mtime:
        run("/usr/bin/swiftc", swift, "-o", exe)
    dest.parent.mkdir(parents=True, exist_ok=True)
    run(exe, action, src, dest)
    if action == "validate":
        return
    # Strip AppKit's generated textual chunks (including build timestamps).
    data = dest.read_bytes()
    clean = bytearray(data[:8])
    i = 8
    while i < len(data):
        end = i + int.from_bytes(data[i : i + 4], "big") + 12
        if data[i + 4 : i + 8] in (b"IHDR", b"IDAT", b"IEND", b"sRGB", b"gAMA", b"cHRM", b"iCCP"):
            clean.extend(data[i:end])
        i = end
    atomic(dest, bytes(clean))


def draft(args):
    require(re.fullmatch(SLUG, args.slug), "Use a lowercase, hyphenated slug.")
    require(args.art.suffix.lower() in [".png", ".json"], "Use transparent PNG or Atelier JSON")
    DRAFTS.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(dir=DRAFTS.parent) as temp:
        folder = Path(temp) / args.slug
        folder.mkdir()
        meta = {"name": args.name, "bundleIDs": [args.bundle_id]}
        (folder / "app.json").write_text(json.dumps(meta, indent=2, ensure_ascii=False) + "\n")
        atelier(
            "paint" if args.art.suffix.lower() == ".json" else "normalize",
            args.art,
            folder / "icon.png",
        )
        record(folder)
        listing = Path(temp) / "validate.json"
        listing.write_text(json.dumps([str(folder / "icon.png")]))
        atelier("validate", listing, Path(temp) / "ok")
        shutil.copytree(folder, DRAFTS / args.slug, dirs_exist_ok=True)
    print(f"Private draft: .local/icons/{args.slug}")


def batch(slugs):
    require(1 <= len(slugs) <= MAX_APPS, "Choose 1–25 apps per PR or sheet.")
    require(
        len(set(slugs)) == len(slugs) and all(re.fullmatch(SLUG, s) for s in slugs),
        "Supply unique lowercase slugs, not paths.",
    )
    return sorted(slugs)


def screenshot_path(root, slugs):
    digest = hashlib.sha256()
    for slug in batch(slugs):
        digest.update(slug.encode())
        for f in sorted((root / slug).rglob("*")):
            if f.is_file() and f.name != ".DS_Store":
                digest.update(f.relative_to(root).as_posix().encode())
                digest.update(f.read_bytes())
    return ROOT / "previews" / (digest.hexdigest()[:16] + ".png")


def sheet(root, slugs, dest):
    rows = [
        {"name": record(root / s)["name"], "path": str(root / s / "icon.png")} for s in batch(slugs)
    ]
    with tempfile.TemporaryDirectory() as temp:
        listing = Path(temp) / "sheet.json"
        listing.write_text(json.dumps(rows))
        atelier("sheet", listing, dest)
    png(dest, sheet=True)
    print(dest.relative_to(ROOT))


def export(slugs):
    chosen = batch(slugs)
    known = index(PUBLIC)
    for slug in chosen:
        require(
            not (PUBLIC / slug).exists(), f"Already public: {slug}. Use a separate revision PR."
        )
        app = record(DRAFTS / slug)
        for field, keys in [("names", [app["name"]]), ("bundles", app["bundleIDs"])]:
            for key in keys:
                require(key.lower() not in known[field], f"Duplicate mapping: {key}")
                known[field][key.lower()] = slug
    path = screenshot_path(DRAFTS, chosen)
    sheet(DRAFTS, chosen, path)
    for slug in chosen:
        shutil.copytree(DRAFTS / slug, PUBLIC / slug, ignore=shutil.ignore_patterns(".DS_Store"))
    print("Prepared only the selected apps. Review the diff before committing.")


def check_pr(base):
    # Compare with the merge base, not the most recent commit: the cap is per PR.
    raw = sp.check_output(
        ["git", "diff", "--name-only", "--no-renames", "-z", base + "...HEAD"], cwd=ROOT
    )
    paths = [Path(p.decode()) for p in raw.split(b"\0") if p]
    changed = {p.parts[1] for p in paths if len(p.parts) > 1 and p.parts[0] == "icons"}
    if not changed:
        require(
            not any(p.parts[0] == "previews" for p in paths),
            "Screenshots must accompany icon changes.",
        )
        return
    slugs = batch(changed)
    expected = screenshot_path(PUBLIC, slugs)
    require(
        expected.relative_to(ROOT) in paths,
        f"Missing fresh preview. Run: ./glossfield icons sheet --pr {' '.join(slugs)}",
    )
    require(
        all(p.parts[0] == "icons" or p == expected.relative_to(ROOT) for p in paths),
        "Separate code changes and icon contributions.",
    )
    require(
        all((PUBLIC / s / "icon.png").exists() for s in slugs), "Deletion needs maintainer review."
    )
    n = len(slugs)
    require(
        png(expected, True) == (432 * min(n, 5), 2 * (56 + 191 * ((n + 4) // 5))),
        "Incorrect preview size",
    )


def codex_login():
    """Detect the CLI auth method only. Do not expose or parse account credentials."""
    exe = shutil.which("codex")
    if not exe:
        return False
    try:
        result = sp.run([exe, "login", "status"], capture_output=True, timeout=8, check=False)
    except (OSError, sp.TimeoutExpired):
        return False
    status = result.stdout + b"\n" + result.stderr
    return result.returncode == 0 and bool(
        re.search(rb"logged in (?:using|with) chatgpt\b", status, re.IGNORECASE)
    )


def provider():
    print(
        "Codex CLI: ChatGPT login detected."
        if codex_login()
        else "Codex CLI: no confirmed ChatGPT login."
    )
    print(
        "Prefer built-in image_gen in a signed-in Codex session if included usage is available and approved."
    )
    print(
        "Login does not verify plan or quota. Otherwise use the local painter. No API billing fallback."
    )
    print("Instructions: .agents/skills/glossfield-icons/SKILL.md")


def cli(argv):
    parser = argparse.ArgumentParser(prog="./glossfield icons")
    sub = parser.add_subparsers(dest="command", required=True)
    sub.add_parser(
        "provider", help="Check for Codex ChatGPT login without starting image generation"
    )
    pick = sub.add_parser("choose", help="Use a bundled variant locally, or select primary")
    pick.add_argument("slug")
    pick.add_argument("variant")
    sub.add_parser("scan", help="Print local apps missing artwork as JSON")
    add = sub.add_parser(
        "add", help="Generate a private draft from layer JSON or a transparent PNG"
    )
    add.add_argument("slug")
    add.add_argument("name")
    add.add_argument("bundle_id")
    add.add_argument("art", type=Path)
    sub.add_parser("apply", help="Install private drafts locally; then restart Glossfield")
    sub.add_parser("sync", help="Install public catalog changes without rebuilding")
    review = sub.add_parser("sheet", help="Render selected apps at 96, 44, 32 and 24 pt")
    review.add_argument("slugs", nargs="+")
    review.add_argument("--public", action="store_true")
    review.add_argument(
        "--pr", action="store_true", help="Use tracked icons and create a commit-ready preview"
    )
    sub.add_parser(
        "export", help="Copy approved drafts and their screenshot to the repo"
    ).add_argument("slugs", nargs="+")
    sub.add_parser("check", help="Validate public icons and optional PR diff").add_argument(
        "--base"
    )
    args = parser.parse_args(argv)
    if args.command == "provider":
        provider()
    if args.command == "choose":
        batch([args.slug])
        batch([args.variant])
        folder = PUBLIC / args.slug
        source = (
            folder / "icon.png"
            if args.variant == "primary"
            else folder / "variants" / (args.variant + ".png")
        )
        record(folder)
        png(source)
        target = DATA / "Local" / args.slug
        if (target / "icon.png").exists() and (target / "icon.png").read_bytes() not in [
            f.read_bytes() for f in folder.rglob("*.png")
        ]:
            raise ValueError(
                "A custom local icon exists. Back it up and remove it before choosing a variant."
            )
        atomic(target / "app.json", (folder / "app.json").read_bytes())
        atomic(target / "icon.png", source.read_bytes())
        atomic(target.parent / "catalog.json", json.dumps(index(target.parent)).encode())
        print("Local variant saved. Run ./glossfield restart.")
    if args.command == "scan":
        scan()
    if args.command == "add":
        draft(args)
    if args.command == "apply":
        require(DRAFTS.is_dir(), "No private drafts here.")
        target = DATA / "Local"
        for slug in index(DRAFTS)["names"].values():
            folder = Path(slug).parent
            shutil.copytree(DRAFTS / folder, target / folder, dirs_exist_ok=True)
        atomic(target / "catalog.json", json.dumps(index(target)).encode())
        print("Local overrides updated. Run ./glossfield restart.")
    if args.command == "sync":
        sync()
    if args.command == "sheet":
        slugs = batch(args.slugs)
        root = PUBLIC if args.public or args.pr else DRAFTS
        sheet(root, slugs, screenshot_path(root, slugs) if args.pr else ROOT / ".local/review.png")
    if args.command == "export":
        export(args.slugs)
    if args.command == "check":
        mapping = index(PUBLIC)
        paths = sorted(PUBLIC.rglob("*.png"))
        with tempfile.TemporaryDirectory() as work:
            manifest = Path(work) / "paths.json"
            manifest.write_text(json.dumps(list(map(str, paths))))
            atelier("validate", manifest, Path(work) / "ok")
        if args.base:
            check_pr(args.base)
        print(f"{len(mapping['names'])} apps • {len(list(PUBLIC.rglob('*.png')))} icons validated")
