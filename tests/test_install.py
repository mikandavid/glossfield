"""Exercise the complete installer without changing a real login session."""

import argparse
import contextlib
import plistlib
import runpy
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[1]
commands = runpy.run_path(str(ROOT / "glossfield"))
job = commands["job"]


class Installer(unittest.TestCase):
    def setUp(self):
        stack = contextlib.ExitStack()
        self.addCleanup(stack.close)
        home = Path(stack.enter_context(tempfile.TemporaryDirectory()))
        self.dest = home / "Applications/Glossfield.app"
        self.data = home / "Data"
        self.plist = home / "LaunchAgents/desktop.plist"
        self.stage = home / "built.app"
        self.exe = self.dest / "Contents/MacOS/Glossfield"
        files = {
            "MacOS/Glossfield": b"fixture",
            "Resources/build-id": b"1",
            "Info.plist": plistlib.dumps({"CFBundleIdentifier": job.LABEL}),
        }
        for name, value in files.items():
            job.atomic(self.stage / "Contents" / name, value)
        paths = {"APP": self.dest, "EXE": self.exe, "PLIST": self.plist, "DATA": self.data}
        stack.enter_context(
            patch.dict(commands["install"].__globals__, **paths, check_running=lambda: None)
        )
        stack.enter_context(
            patch.multiple(
                job,
                **paths,
                SNAPSHOT=home / "snapshot",
                loaded=lambda: False,
                stop=lambda: None,
                dock=lambda: dict(job.PREFS),
            )
        )
        stack.enter_context(patch.object(commands["build"], "build", return_value=self.stage))
        stack.enter_context(patch.object(commands["build"], "verify"))
        stack.enter_context(patch.object(commands["icons"], "sync"))
        self.run = stack.enter_context(patch.object(job.sp, "run"))
        self.run.return_value.returncode = 0
        self.art = stack.enter_context(patch.object(commands["classic"], "ensure"))
        self.args = argparse.Namespace(identity="-", wallpaper="keep", dry_run=False, offline=False)

    def test_uses_bliss_on_first_install_only(self):
        self.args.wallpaper = None
        commands["install"](self.args)
        self.art.assert_called_once()
        self.run.assert_called_with([self.exe, "--wallpaper", "Bliss"], check=False)
        self.run.reset_mock()
        commands["install"](self.args)
        self.assertNotIn("--wallpaper", str(self.run.call_args_list))

    def test_offline_skips_art(self):
        self.args.offline = True
        self.args.wallpaper = None
        commands["install"](self.args)
        self.art.assert_not_called()
        self.assertNotIn("--wallpaper", str(self.run.call_args_list))

    def test_roundtrip(self):
        commands["install"](self.args)
        self.assertEqual(self.exe.read_bytes(), b"fixture")
        self.assertEqual(
            plistlib.loads(self.plist.read_bytes())["ProgramArguments"], [str(self.exe)]
        )
        commands["uninstall"]()
        self.assertFalse(self.plist.exists() or self.dest.exists())
        self.assertTrue(self.data.exists())

    def test_rollback(self):
        commands["install"](self.args)
        self.exe.write_bytes(b"original")
        with (
            patch.object(job, "start", side_effect=ValueError("failed bootstrap")),
            self.assertRaises(ValueError),
        ):
            commands["install"](self.args)
        self.assertEqual(self.exe.read_bytes(), b"original")
        self.assertTrue(self.plist.exists())

    def test_conflict(self):
        job.atomic(self.plist, plistlib.dumps({"Label": "someone.else"}))
        with self.assertRaises(ValueError):
            job.assert_owned()


if __name__ == "__main__":
    unittest.main()
