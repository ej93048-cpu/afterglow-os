"""Tests for rollback and the What's new card in Afterglow Updates
(system_files/usr/lib/afterglow-updates/core.py).

    python3 -m unittest discover -s tests -v
"""
import importlib.util
import sys
import tempfile
import unittest
from pathlib import Path
from unittest import mock

ROOT = Path(__file__).resolve().parents[1]
APP = ROOT / "system_files/usr/lib/afterglow-updates"
sys.path.insert(0, str(APP))
# Loaded under its own name: Afterglow Controllers also has a core.py.
_spec = importlib.util.spec_from_file_location("afterglow_updates_core", APP / "core.py")
core = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(core)

DAY = 86400
T = 1_800_000_000


def dep(version, stamp, booted=False, staged=False, digest=None):
    return {"version": version, "base-timestamp": stamp, "booted": booted, "staged": staged,
            "checksum": "c" + version, "container-image-reference-digest": digest or "sha256:" + version}


NEW = dep("27.02.2", T, booted=True)
OLD = dep("27.02", T - 7 * DAY)

NOTES = """# comment
## 27.02.2
- Rollback in one click
  and a What's new card.
## 27.02.1
- Goodbye animation
## 27.02
- Islands taskbar
## 27.01.3
- Lock screen
"""

DIFF = """ostree diff commit from: rollback deployment (cabc)
ostree diff commit to:   booted deployment (cdef)
Upgraded:
  bash 5.2-1.fc45 -> 5.2-2.fc45
  kernel 6.18.1-200.fc45 -> 6.18.2-200.fc45
Removed:
  foo-1.0-1.fc45.x86_64
Added:
  bar-2.0-1.fc45.x86_64
  baz-1.0-1.fc45.x86_64
"""


class NotesTests(unittest.TestCase):
    def test_releases_between_old_and_new(self):
        notes = core.release_notes(NOTES, "27.02", "27.02.2")
        self.assertEqual([n["version"] for n in notes], ["27.02.2", "27.02.1"])
        self.assertEqual(notes[0]["items"], ["Rollback in one click and a What's new card."])

    def test_rebuild_with_same_version_has_no_notes(self):
        self.assertEqual(core.release_notes(NOTES, "27.02.2", "27.02.2"), [])

    def test_unknown_previous_version_shows_only_current(self):
        notes = core.release_notes(NOTES, "", "27.02.1")
        self.assertEqual([n["version"] for n in notes], ["27.02.1"])

    def test_dev_build_has_no_notes(self):
        self.assertEqual(core.release_notes(NOTES, "27.02", "dev"), [])

    def test_version_order_is_numeric(self):
        self.assertLess(core._version_key("27.02.9"), core._version_key("27.02.10"))


class PackageTests(unittest.TestCase):
    def test_counts(self):
        c = core.package_changes(DIFF)
        self.assertEqual(c, {"upgraded": 2, "downgraded": 0, "removed": 1, "added": 2})
        self.assertEqual(core.describe_changes(c), "2 packages updated, 2 added, 1 removed")

    def test_only_added(self):
        self.assertEqual(core.describe_changes({"upgraded": 0, "downgraded": 0, "removed": 0, "added": 1}),
                         "1 package added")

    def test_nothing(self):
        self.assertEqual(core.describe_changes(core.package_changes("")), "")


class RollbackTests(unittest.TestCase):
    def test_target_is_previous_deployment(self):
        self.assertEqual(core.rollback_target([NEW, OLD]), core.describe_deployment(OLD))

    def test_no_target_on_fresh_install(self):
        self.assertEqual(core.rollback_target([NEW]), "")

    def test_no_target_while_update_waits_for_restart(self):
        # `rpm-ostree rollback` would only drop the waiting update.
        staged = dep("27.02.3", T + DAY, staged=True)
        self.assertEqual(core.rollback_target([staged, NEW, OLD]), "")
        self.assertEqual(core.going_back([staged, NEW, OLD]), "")

    def test_going_back_after_rollback(self):
        # After `rpm-ostree rollback` the older deployment is first (boots next).
        deps = [OLD, NEW]
        self.assertEqual(core.going_back(deps), core.describe_deployment(OLD))
        result = {"apps": [], "os": "", "staged": "", "going_back": core.going_back(deps)}
        self.assertTrue(core.needs_restart(result))
        self.assertTrue(core.summary(result).startswith("Restart to go back to Afterglow OS 27.02"))


class WhatsNewTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        notes = Path(self.tmp.name) / "whats-new.md"
        notes.write_text(NOTES)
        self.patches = [mock.patch.object(core, "WHATS_NEW", notes),
                        mock.patch.object(core, "run", return_value=(0, DIFF, ""))]
        for p in self.patches:
            p.start()

    def tearDown(self):
        for p in self.patches:
            p.stop()
        self.tmp.cleanup()

    def test_card_after_update(self):
        card = core.whats_new([NEW, OLD])
        self.assertFalse(card["rolled_back"])
        self.assertEqual(card["key"], NEW["container-image-reference-digest"])
        self.assertEqual([n["version"] for n in card["notes"]], ["27.02.2", "27.02.1"])
        self.assertEqual(card["changes"], "2 packages updated, 2 added, 1 removed")
        core.run.assert_called_once_with(["rpm-ostree", "db", "diff", "c27.02", "c27.02.2"], timeout=120)

    def test_dismissed_card_stays_hidden(self):
        self.assertIsNone(core.whats_new([NEW, OLD], seen=NEW["container-image-reference-digest"]))

    def test_no_card_on_fresh_install(self):
        self.assertIsNone(core.whats_new([NEW]))

    def test_background_check_skips_package_diff(self):
        card = core.whats_new([NEW, OLD], packages=False)
        self.assertEqual(card["changes"], "")
        core.run.assert_not_called()

    def test_still_shown_with_a_newer_update_waiting(self):
        staged = dep("27.02.3", T + DAY, staged=True)
        self.assertIsNotNone(core.whats_new([staged, NEW, OLD]))

    def test_hidden_while_going_back(self):
        self.assertIsNone(core.whats_new([OLD, NEW]))

    def test_card_after_rolling_back(self):
        old_booted = dict(OLD, booted=True)
        new_kept = dict(NEW, booted=False)
        card = core.whats_new([old_booted, new_kept])
        self.assertTrue(card["rolled_back"])
        self.assertEqual(card["notes"], [])
        self.assertEqual(core.rollback_target([old_booted, new_kept]), core.describe_deployment(new_kept))

    def test_shipped_notes_parse(self):
        text = (ROOT / "system_files/usr/share/afterglow/whats-new.md").read_text()
        release = [l.split('"')[1] for l in (ROOT / "build_files/release.conf").read_text().splitlines()
                   if l.startswith("RELEASE=")][0]
        notes = core.release_notes(text, "27.01", release)
        self.assertTrue(notes and notes[0]["version"] == release and notes[0]["items"],
                        f"whats-new.md needs a section for {release}")


if __name__ == "__main__":
    unittest.main()


GNOME49 = ("The GNOME 49 runtime is no longer supported as of October 18, 2026. "
           "Please ask your application developer to migrate to a supported platform.")
FLATPAK_LIST = "\n".join([
    "fr.handbrake.ghb/x86_64/stable\tHandBrake\torg.gnome.Platform/x86_64/49\tcurrent",
    "org.x.Warpinator/x86_64/stable\tWarpinator\torg.gnome.Platform/x86_64/49\tcurrent",
    "com.vysp3r.ProtonPlus/x86_64/stable\tProtonPlus\torg.gnome.Platform/x86_64/51\tcurrent",
    "com.example.Old/x86_64/stable\tOld App\torg.gnome.Platform/x86_64/51\tcurrent,eol=Unmaintained, sorry",
    "org.gnome.Platform/x86_64/49\tGNOME Application Platform version 49\t\teol=" + GNOME49,
    "org.gnome.Platform/x86_64/51\tGNOME Application Platform version 51\t\t",
    "org.kde.Platform/x86_64/5.15-23.08\tKDE Application Platform\t\teol=old,eol-rebase=org.kde.Platform/x86_64/5.15-24.08",
]) + "\n"


class Offer(unittest.TestCase):
    GOOD = '{"id": "a", "name": "Halflight OS", "guide": "https://github.com/ej93048-cpu/afterglow-os/blob/main/x.md"}'

    def test_shown_until_dismissed(self):
        self.assertEqual(core.parse_offer(self.GOOD)["name"], "Halflight OS")
        self.assertIsNone(core.parse_offer(self.GOOD, dismissed="a"))

    def test_other_links_and_broken_files_are_ignored(self):
        self.assertIsNone(core.parse_offer(self.GOOD.replace("ej93048-cpu", "someone")))
        for text in ("Not Found", "[]", "{}"):
            self.assertIsNone(core.parse_offer(text))

    def test_the_file_we_publish_is_valid(self):
        self.assertIsNotNone(core.parse_offer((ROOT / "cachyos/offer.json").read_text()))


class EndOfLife(unittest.TestCase):
    def check(self, system, user=""):
        def run(cmd, timeout=600):
            return 0, (system if "--system" in cmd else user), ""
        with mock.patch.object(core, "run", run):
            return core.check_end_of_life()

    def test_apps_grouped_by_runtime(self):
        groups = self.check(FLATPAK_LIST)
        self.assertEqual(groups[0], {"name": "GNOME 49", "ref": "org.gnome.Platform/x86_64/49",
                                     "reason": GNOME49, "apps": ["HandBrake", "Warpinator"]})

    def test_end_of_life_app_itself(self):
        old = self.check(FLATPAK_LIST)[1]
        self.assertEqual((old["name"], old["reason"], old["apps"]),
                         ("Old App", "Unmaintained, sorry", ["Old App"]))

    def test_unused_and_supported_runtimes_left_out(self):
        self.assertEqual(len(self.check(FLATPAK_LIST)), 2)

    def test_nothing_end_of_life(self):
        self.assertEqual(self.check(FLATPAK_LIST.replace("eol=", "x=")), [])

    def test_rebase_hint_not_part_of_reason(self):
        self.assertEqual(core._eol_reason("runtime,eol=old,eol-rebase=org.kde.Platform/x86_64/5.15-24.08"), "old")
        self.assertEqual(core._eol_reason("partial (/fr),eol=a, b"), "a, b")

    def test_labels(self):
        self.assertEqual(core.runtime_label("org.gnome.Platform/x86_64/49"), "GNOME 49")
        self.assertEqual(core.runtime_label("org.kde.Platform/x86_64/6.10"), "KDE 6.10")
        self.assertEqual(core.runtime_label("org.freedesktop.Platform/x86_64/25.08"), "Freedesktop 25.08")


class SavedStatusTests(unittest.TestCase):
    """The taskbar shows the saved status, so it must not outlive the updates it is about."""

    def outdated(self, state, changed):
        with tempfile.TemporaryDirectory() as d:
            path = Path(d) / "state.json"
            if state is not None:
                path.write_text(state)
            with mock.patch.object(core, "STATE", path), \
                    mock.patch.object(core, "installed_since", lambda when: changed > when):
                return core.state_outdated()

    def test_update_installed_some_other_way(self):
        self.assertTrue(self.outdated('{"available": true, "time": 100}', changed=200))

    def test_nothing_installed_since(self):
        self.assertFalse(self.outdated('{"available": true, "time": 100}', changed=50))

    def test_nothing_was_waiting(self):
        self.assertFalse(self.outdated('{"available": false, "time": 100}', changed=200))

    def test_no_saved_status(self):
        self.assertTrue(self.outdated(None, changed=0))
        self.assertTrue(self.outdated("broken", changed=0))
