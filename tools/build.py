"""Local, native macOS build. No package resolution or downloads."""

import hashlib
import os
import plistlib
import shutil
import subprocess as sp
from pathlib import Path

from session import APP, LABEL

ROOT = Path(__file__).resolve().parents[1]
BUILD = ROOT / ".build"
BUNDLE = BUILD / "Glossfield.app"
VERSION = "0.2.0"


def run(*args, **kwargs):
    sp.run(args, check=True, **kwargs)


def fingerprint(identity):
    # Icon contributions are external data. An icon-only change never re-signs
    # the application or invalidates a folder access grant.
    h = hashlib.sha256(identity.encode())
    h.update(sp.check_output(["/usr/bin/swiftc", "-version"], stderr=sp.STDOUT))
    files = [Path(__file__), ROOT / "tools/session.py"]
    for directory in ["Sources", "Resources"]:
        files += sorted((ROOT / directory).rglob("*"))
    for path in files:
        if path.is_file() and not path.name.startswith("."):
            h.update(str(path.relative_to(ROOT)).encode())
            h.update(path.read_bytes())
    return h.hexdigest()


def verify(bundle):
    run("/usr/bin/codesign", "--verify", "--strict", bundle)


def build(identity="-", force=False):
    digest = fingerprint(identity)
    if not force:
        for candidate in [APP, BUNDLE]:
            stamp = candidate / "Contents/Resources/build-id"
            if stamp.exists() and stamp.read_text() == digest:
                verify(candidate)
                return candidate
    print("Building Glossfield locally…", flush=True)
    if BUNDLE.exists():
        shutil.rmtree(BUNDLE)
    contents = BUNDLE / "Contents"
    mac = contents / "MacOS"
    mac.mkdir(parents=True)
    resources = contents / "Resources"
    shutil.copytree(
        ROOT / "Resources", resources, ignore=shutil.ignore_patterns(".*", "AppIcon.png")
    )
    shutil.copyfile(ROOT / "tools/session.py", resources / "session.py")
    (resources / "build-id").write_text(digest)
    info = {
        "CFBundleName": "Glossfield",
        "CFBundleIdentifier": LABEL,
        "CFBundleVersion": "1",
        "CFBundleShortVersionString": VERSION,
        "CFBundlePackageType": "APPL",
        "CFBundleInfoDictionaryVersion": "6.0",
        "CFBundleExecutable": "Glossfield",
        "CFBundleIconFile": "Glossfield.icns",
        "LSUIElement": True,
        "NSHighResolutionCapable": True,
        "LSMinimumSystemVersion": "14.2",
        "NSDownloadsFolderUsageDescription": "Show recent downloads and accept files dropped on Downloads.",
    }
    (contents / "Info.plist").write_bytes(plistlib.dumps(info))
    iconset = BUILD / "Glossfield.iconset"
    iconset.mkdir(exist_ok=True)
    for side in (16, 32, 128, 256, 512):
        for scale, suffix in [(1, ""), (2, "@2x")]:
            name = f"icon_{side}x{side}{suffix}.png"
            run(
                "/usr/bin/sips",
                "-Z",
                str(side * scale),
                ROOT / "Resources/AppIcon.png",
                "--out",
                iconset / name,
                stdout=sp.DEVNULL,
            )
    run("/usr/bin/iconutil", "-c", "icns", iconset, "-o", resources / "Glossfield.icns")
    env = dict(os.environ, MACOSX_DEPLOYMENT_TARGET="14.2")
    run(
        "/usr/bin/clang",
        "-Os",
        ROOT / "Sources/ConfirmLevel.c",
        "-framework",
        "CoreAudio",
        "-framework",
        "CoreFoundation",
        "-o",
        mac / "ConfirmLevel",
        env=env,
    )
    run(
        "/usr/bin/swiftc",
        "-swift-version",
        "5",
        "-Osize",
        "-whole-module-optimization",
        *sorted((ROOT / "Sources").glob("*.swift")),
        "-o",
        mac / "Glossfield",
        env=env,
    )
    for target in [mac / "ConfirmLevel", BUNDLE]:
        run("/usr/bin/codesign", "--force", "--sign", identity, "--timestamp=none", target)
        verify(target)
    return BUNDLE
