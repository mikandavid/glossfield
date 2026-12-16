import json
import subprocess as sp
import sys
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "tools"))
import session

import icons


class Workflows(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.work = Path(temp.name)

    def test_restore_keeps_later_changes(self):
        state = {"orientation": "left", "tilesize": 52, "other": True}

        def write(key, value):
            if value is None:
                state.pop(key, None)
            else:
                state[key] = value

        with (
            patch.object(session, "SNAPSHOT", self.work / "state.json"),
            patch.object(session, "dock", return_value=state),
            patch.object(session, "write", side_effect=write),
            patch.object(sp, "run"),
        ):
            session.configure()
            self.assertEqual(state["orientation"], "bottom")
            session.configure()
            state["tilesize"] = 48
            session.configure(restore=True)
            session.configure(restore=True)
            self.assertEqual(state, {"orientation": "left", "tilesize": 48, "other": True})

    def test_batch(self):
        self.assertEqual(len(icons.batch([str(i) for i in range(25)])), 25)
        for batch in [
            [],
            ["same", "same"],
            ["../private"],
            ["--flag"],
            [str(i) for i in range(26)],
        ]:
            with self.assertRaises(ValueError):
                icons.batch(batch)

    def test_workshop(self):
        def git(*args):
            sp.run(
                ["git", "-c", "user.name=Test", "-c", "user.email=test@example.invalid", *args],
                cwd=self.work,
                check=True,
                stdout=sp.DEVNULL,
            )

        git("init", "-q", "-b", "main")
        git("commit", "--allow-empty", "-m", "base")
        git("tag", "base")
        drafts = self.work / ".local/icons"
        with patch.multiple(icons, ROOT=self.work, PUBLIC=self.work / "icons", DRAFTS=drafts):
            icons.cli(["add", "spark", "Spark", "org.example.Spark", str(ROOT / "docs/bolt.json")])
            icons.cli(
                ["add", "other", "Other", "org.example.Other", str(ROOT / "icons/slack/icon.png")]
            )
            icons.export(["spark"])
            self.assertFalse((icons.PUBLIC / "other").exists())
            git("add", "icons", "previews")
            git("commit", "-m", "icons")
            icons.check_pr("base")
            original = next((self.work / "previews").glob("*.png"))
            original.unlink()
            git("add", "-u")
            git("commit", "-m", "no preview")
            with self.assertRaises(ValueError):
                icons.check_pr("base")

    def test_catalog(self):
        with patch.object(icons, "PUBLIC", self.work):
            f = self.work / "a"
            f.mkdir()
            (f / "app.json").write_text(
                json.dumps({"name": "test", "bundleIDs": ["com.example.test"]})
            )
            (f / "icon.png").symlink_to(ROOT / "icons/slack/icon.png")
            with self.assertRaises(ValueError):
                icons.index(self.work)

    def test_manifest(self):
        spec = ROOT / "themes/microsoft"
        data = json.loads((spec / "sources.json").read_text())
        keys = {k for repo in data.values() for k in repo["files"]}
        mapping = json.loads((spec / "mapping.json").read_text())
        self.assertTrue(set(mapping["shell"].values()).issubset(keys))
        for a in mapping["apps"].values():
            self.assertTrue(set(a["icons"]).issubset(keys))


if __name__ == "__main__":
    unittest.main()
