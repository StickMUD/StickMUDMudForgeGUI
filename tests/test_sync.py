"""python3 -m unittest tests/test_sync.py: what the check says of a copy, with a small Mudlet GUI in a temporary folder."""
import os
import pathlib
import shutil
import subprocess
import sys
import tempfile
import unittest

ROOT = pathlib.Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / "tools"))
import sync  # noqa: E402

BUS, SHARED_BUS = "src/scripts/StickMUD/Core_Bus.lua", "src/shared/Core_Bus.lua"
# Nobody's own settings of git, such as signing, reach these repositories.
ENVIRONMENT = {**os.environ, "GIT_CONFIG_GLOBAL": os.devnull, "GIT_CONFIG_NOSYSTEM": "1",
               **{f"GIT_{who}_{what}": "test@example.invalid" for who in ("AUTHOR", "COMMITTER") for what in ("NAME", "EMAIL")}}


class Check(unittest.TestCase):
    maxDiff = None

    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.mudlet = pathlib.Path(folder.name, "StickMUDMudletGUI")
        self.forge = pathlib.Path(folder.name, "StickMUDMudForgeGUI")
        for name in ("src", "tools", "tests"):
            shutil.copytree(ROOT / name, self.forge / name, ignore=shutil.ignore_patterns("__pycache__"))
        shutil.copyfile(ROOT / "VERSION", self.forge / "VERSION")
        for path, copy in sync.FILES.items():
            (self.mudlet / path).parent.mkdir(parents=True, exist_ok=True)
            (shutil.copytree if (ROOT / copy).is_dir() else shutil.copyfile)(ROOT / copy, self.mudlet / path)
        self.write("src/resources/art/crest.png", "a crest")
        self.write("src/resources/fonts/text.ttf", "a font")
        self.git("init", "-q", "-b", "master")
        self.commit("The first")
        self.git("tag", sync.gui_ref(self.forge))
        self.name_source()

    def git(self, *args):
        return subprocess.run(["git", "-C", self.mudlet, *args], check=True, capture_output=True, text=True,
                              env=ENVIRONMENT).stdout.strip()

    def write(self, path, text):
        (self.mudlet / path).parent.mkdir(parents=True, exist_ok=True)
        (self.mudlet / path).write_text(text)

    def commit(self, subject):
        self.git("add", "-A")
        self.git("commit", "-q", "-m", subject)

    def name_source(self, commit=None):
        (self.forge / "src/shared/SOURCE").write_text(f"StickMUDMudletGUI {commit or self.git('rev-parse', 'HEAD')}\n")

    def broken(self):
        return sync.broken(self.mudlet, self.forge)

    def behind(self):
        return sync.behind(self.mudlet, self.forge)

    def run_tool(self, tool, *args):
        done = subprocess.run([sys.executable, "-B", self.forge / "tools" / tool, *args], capture_output=True, text=True,
                              env=ENVIRONMENT)
        self.assertNotIn("Traceback", done.stderr)
        return done.returncode, done.stdout + done.stderr

    def assertOne(self, said, *parts):
        self.assertEqual(len(said), 1, said)
        for part in parts:
            self.assertIn(part, said[0])

    def test_a_fresh_copy_is_fine(self):
        self.assertEqual((self.broken(), self.behind()), ([], []))
        self.assertEqual(self.run_tool("sync.py", "--check", self.mudlet)[0], 0)

    def test_a_copy_edited_by_hand_is_named(self):
        with (self.forge / SHARED_BUS).open("a") as file:
            file.write("-- a fix\n")
        self.assertOne(self.broken(), SHARED_BUS)
        code, said = self.run_tool("sync.py", "--check", self.mudlet)
        self.assertEqual(code, 1)
        self.assertIn(SHARED_BUS, said)

    def test_a_file_too_many_or_too_few_in_a_folder_is_named(self):
        (self.forge / "src/ui/icons/mine.svg").write_text("<svg/>")
        self.assertOne(self.broken(), "src/ui/icons/mine.svg")
        (self.forge / "src/ui/icons/mine.svg").unlink()
        (self.forge / "src/ui/icons/heart.svg").unlink()
        self.assertOne(self.broken(), "src/ui/icons/heart.svg")

    def test_a_source_that_is_not_merged_is_said(self):
        self.git("switch", "-q", "-c", "later")
        self.write("README.md", "More")
        self.commit("Not merged")
        self.name_source()
        self.assertOne(self.broken(), "master")
        code, said = self.run_tool("sync.py", self.mudlet)
        self.assertEqual(code, 1)
        self.assertIn("master", said)

    def test_a_checkout_without_the_commit_says_what_to_do(self):
        self.name_source("1" * 40)
        self.assertOne(self.broken(), "whole history")
        code, said = self.run_tool("sync.py", "--check", self.mudlet)
        self.assertEqual(code, 1)
        self.assertIn("whole history", said)

    def test_a_script_that_changed_since_is_behind(self):
        self.write(BUS, "-- new")
        self.commit("The bus is faster")
        self.assertEqual(self.broken(), [])
        self.assertOne(self.behind(), BUS, "The bus is faster")
        report = self.mudlet.parent / "behind.md"
        code, said = self.run_tool("sync.py", "--check", self.mudlet, "--report", report)
        self.assertEqual(code, 0)
        self.assertTrue(said.startswith("::warning::"), said)
        self.assertIn(BUS, report.read_text())

    def test_the_report_of_a_copy_that_is_up_to_date_is_empty(self):
        report = self.mudlet.parent / "behind.md"
        self.run_tool("sync.py", "--check", self.mudlet, "--report", report)
        self.assertEqual(report.read_text(), "")

    def test_a_script_that_was_renamed_or_removed_is_behind(self):
        self.git("mv", BUS, "src/scripts/StickMUD/Core_Events.lua")
        self.commit("The bus has another name")
        self.assertEqual(self.broken(), [])
        self.assertOne(self.behind(), BUS, "no longer there")

    def test_a_change_that_was_taken_back_is_not_behind(self):
        self.write(BUS, "-- new")
        self.commit("Faster")
        self.git("revert", "--no-edit", "HEAD")
        self.assertEqual(self.behind(), [])

    def test_another_file_of_the_mudlet_gui_does_not_matter(self):
        self.write("src/scripts/StickMUD/Panel_Map.lua", "-- new")
        self.commit("The map")
        self.assertEqual((self.broken(), self.behind()), ([], []))

    def test_a_picture_that_the_package_would_not_find_is_said(self):
        self.write("src/resources/art/new.png", "a new crest")
        self.commit("One more crest")
        self.assertEqual(self.broken(), [])
        self.name_source()
        self.assertOne(self.broken(), "src/resources/art", "GUI_FILES")

    def test_the_master_of_the_repository_counts_and_not_that_of_a_fork(self):
        old = self.git("rev-parse", "HEAD")
        self.write(BUS, "-- new")
        self.commit("The bus is faster")
        self.git("update-ref", "refs/remotes/upstream/master", "HEAD")
        self.git("update-ref", "refs/remotes/origin/master", old)
        self.assertOne(self.behind(), BUS)

    def test_a_release_stops_when_it_is_behind_unless_there_is_a_reason(self):
        self.write(BUS, "-- new")
        self.commit("The bus is faster")
        address = "https://example.invalid/1"
        code, said = self.run_tool("build.py", address)
        self.assertEqual(code, 1)
        self.assertIn(BUS, said)
        self.assertFalse((self.forge / "dist").exists())
        code, said = self.run_tool("build.py", address, "--behind", "urgent fix")
        self.assertEqual(code, 0, said)
        self.assertIn("urgent fix", said)
        self.assertEqual(self.run_tool("build.py")[0], 0)

    def test_a_release_never_goes_out_with_a_broken_copy(self):
        with (self.forge / SHARED_BUS).open("a") as file:
            file.write("-- a fix\n")
        code, said = self.run_tool("build.py", "https://example.invalid/1", "--behind", "urgent fix")
        self.assertEqual(code, 1)
        self.assertIn(SHARED_BUS, said)

    def test_a_release_needs_the_mudlet_gui(self):
        elsewhere = self.mudlet.rename(self.mudlet.with_name("elsewhere"))
        code, said = self.run_tool("build.py", "https://example.invalid/1")
        self.assertEqual(code, 1)
        self.assertIn("--mudlet", said)
        self.assertEqual(self.run_tool("build.py", "https://example.invalid/1", "--mudlet", elsewhere)[0], 0)

    def test_copying_does_not_lose_what_was_edited_here(self):
        with (self.forge / SHARED_BUS).open("a") as file:
            file.write("-- a fix\n")
        (self.forge / "src/ui/icons/mine.svg").write_text("<svg/>")
        code, said = self.run_tool("sync.py", self.mudlet)
        self.assertEqual(code, 1)
        self.assertIn(SHARED_BUS, said)
        self.assertIn("src/ui/icons/mine.svg", said)
        self.assertIn("--overwrite", said)
        self.assertTrue((self.forge / SHARED_BUS).read_text().endswith("-- a fix\n"))
        self.assertTrue((self.forge / "src/ui/icons/mine.svg").exists())
        self.assertEqual(self.run_tool("sync.py", self.mudlet, "--overwrite")[0], 0)
        self.assertEqual(self.broken(), [])

    def test_overwriting_works_without_a_source(self):
        source = self.forge / "src/shared/SOURCE"
        before = source.read_text()
        for lose in (source.unlink, lambda: source.write_text("")):
            lose()
            self.assertEqual(self.run_tool("sync.py", "--overwrite", self.mudlet)[0], 0)
            self.assertEqual(source.read_text(), before)

    def test_copying_takes_the_newest_master_and_not_what_is_checked_out(self):
        old = self.git("rev-parse", "HEAD")
        self.write(BUS, "-- new")
        self.commit("The bus is faster")
        self.name_source(old)
        self.git("checkout", "-q", old)
        self.write(BUS, "-- not committed")
        self.assertEqual(self.run_tool("sync.py", self.mudlet)[0], 0)
        self.assertEqual((self.forge / SHARED_BUS).read_text(), "-- new")
        self.assertEqual((self.broken(), self.behind()), ([], []))

    def test_copying_never_goes_back_to_an_older_master(self):
        old = self.git("rev-parse", "HEAD")
        self.write(BUS, "-- new")
        self.commit("The bus is faster")
        self.assertEqual(self.run_tool("sync.py", self.mudlet)[0], 0)
        self.git("update-ref", "refs/heads/master", old)
        code, said = self.run_tool("sync.py", self.mudlet)
        self.assertEqual(code, 1)
        self.assertIn("master", said)
        self.assertEqual((self.forge / SHARED_BUS).read_text(), "-- new")

    def test_copying_a_script_that_is_gone_says_so_and_copies_nothing(self):
        self.write(BUS, "-- new")
        self.git("mv", "src/scripts/StickMUD/Panel_Help.lua", "src/scripts/StickMUD/Panel_Pages.lua")
        self.commit("Help has another name")
        before = (self.forge / SHARED_BUS).read_text()
        code, said = self.run_tool("sync.py", self.mudlet)
        self.assertEqual(code, 1)
        self.assertIn("src/scripts/StickMUD/Panel_Help.lua", said)
        self.assertEqual((self.forge / SHARED_BUS).read_text(), before)

    def test_a_script_that_nobody_copies_any_more_is_named(self):
        (self.forge / "src/shared/Core_Old.lua").write_text("-- old")
        self.assertOne(self.broken(), "src/shared/Core_Old.lua")

    def test_the_check_says_what_it_compared_with(self):
        self.assertIn(self.git("rev-parse", "--short", "HEAD"), self.run_tool("sync.py", "--check", self.mudlet)[1])

    def test_copying_brings_all_and_leaves_nothing_else(self):
        self.write(BUS, "-- new")
        self.write("src/resources/icons/new.svg", "<svg/>")
        self.git("rm", "-q", "src/resources/icons/heart.svg")
        self.commit("New")
        self.assertEqual(self.run_tool("sync.py", self.mudlet)[0], 0)
        self.assertEqual((self.broken(), self.behind()), ([], []))
        self.assertFalse((self.forge / "src/ui/icons/heart.svg").exists())


if __name__ == "__main__":
    unittest.main()
