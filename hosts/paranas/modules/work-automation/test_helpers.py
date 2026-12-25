"""Offline regression checks for the scheduled vault helpers."""

from datetime import datetime, timedelta
import hashlib
import json
import os
from pathlib import Path
import subprocess
import tempfile
import unittest
from zoneinfo import ZoneInfo

@unittest.skipUnless(os.environ.get("ARCHIVE_HELPER"), "Set ARCHIVE_HELPER to the built executable")
class ArchiveTests(unittest.TestCase):
    def test_previous_week_only_and_collision_preservation(self):
        today = datetime.now(ZoneInfo("Asia/Tehran")).date()
        week_start = today - timedelta(days=(today.weekday() + 2) % 7)
        last_week = week_start - timedelta(days=7)
        old = last_week - timedelta(days=1)
        with tempfile.TemporaryDirectory() as directory:
            vault = Path(directory)
            for name in ["Daily", "Briefings", "Archive"]:
                (vault / name).mkdir()
            name = f"{last_week}.md"
            (vault / "Daily" / name).write_text("- [ ] Carry this task\n")
            (vault / "Daily" / f"{today}.md").write_text("Current\n")
            (vault / "Daily" / f"{old}.md").write_text("Outside previous week\n")
            archived = vault / "Archive" / str(last_week)[:7] / "Daily"
            archived.mkdir(parents=True)
            earlier = "Earlier version\n"
            (archived / name).write_text(earlier)
            env = {**os.environ, "OBSIDIAN_VAULT_ROOT": directory}
            command = [os.environ["ARCHIVE_HELPER"]]
            result = json.loads(subprocess.check_output(command, env=env, text=True))
            self.assertEqual(result["archivedDaily"], 1)
            self.assertEqual((archived / name).read_text(), "- [ ] Carry this task\n")
            digest = hashlib.sha256(earlier.encode()).hexdigest()
            conflict = vault / "Archive" / str(last_week)[:7] / "Conflicts" / digest / "Daily" / name
            self.assertEqual(conflict.read_text(), earlier)
            self.assertTrue((vault / "Daily" / f"{today}.md").exists())
            self.assertTrue((vault / "Daily" / f"{old}.md").exists())
            rerun = json.loads(subprocess.check_output(command, env=env, text=True))
            self.assertEqual(rerun["archivedDaily"], 0)
            self.assertEqual(len(rerun["remainingTodos"]), 1)

            dated_brief = vault / "Briefings" / f"{today}.md"
            dated_brief.write_text("Old briefing\n")
            cutover = subprocess.check_output([*command, "--cutover"], env=env, text=True)
            self.assertIn("Archived 1 daily notes and 1 dated briefings", cutover)
            self.assertEqual(
                (vault / "Archive" / str(old)[:7] / "Daily" / f"{old}.md").read_text(),
                "Outside previous week\n",
            )
            self.assertEqual(
                (vault / "Archive" / str(today)[:7] / "Briefings" / dated_brief.name).read_text(),
                "Old briefing\n",
            )
            self.assertTrue((vault / "Daily" / f"{today}.md").exists())
            rerun = subprocess.check_output([*command, "--cutover"], env=env, text=True)
            self.assertIn("Archived 0 daily notes and 0 dated briefings", rerun)


if __name__ == "__main__":
    unittest.main()
