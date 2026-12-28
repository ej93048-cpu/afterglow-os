"""Read-only performance telemetry and non-destructive panel migration tests."""
import importlib.machinery
import importlib.util
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[1] / "cachyos/overlay/usr/libexec"


def load(name):
    loader = importlib.machinery.SourceFileLoader(name, str(ROOT / name))
    mod = importlib.util.module_from_spec(importlib.util.spec_from_loader(name, loader))
    loader.exec_module(mod)
    return mod


perf = load("halflight-performance")
panel = load("halflight-performance-panel")


class TelemetryTests(unittest.TestCase):
    def test_cpu_load_and_missing_samples(self):
        self.assertEqual(perf.cpu_load((100, 40), (200, 85)), 55)
        self.assertIsNone(perf.cpu_load((100, 40), (100, 40)))
        self.assertIsNone(perf.cpu_load(None, (200, 85)))

    def test_ram_uses_available_and_returns_bytes(self):
        with tempfile.TemporaryDirectory() as tmp:
            path = Path(tmp)
            (path / "meminfo").write_text("MemTotal: 1000 kB\nMemAvailable: 250 kB\n")
            with patch.object(perf, "PROC", path):
                self.assertEqual(perf.memory(), {"total": 1024000, "used": 768000, "percent": 75})

    def test_nvidia_parses_units_and_missing_fields(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            dev = root / "class/drm/card0/device"
            dev.mkdir(parents=True)
            (dev / "vendor").write_text("0x10de")
            with patch.object(perf, "SYS", root), patch.object(perf, "command", return_value="RTX 5070, 20, 50, 2048, 12288\nRTX 2, N/A, N/A, N/A, N/A") as cmd:
                a, b = perf.nvidia_gpus()
            self.assertEqual(a["percent"], 20)
            self.assertEqual(a["temperature"], 50)
            self.assertEqual(a["vram"]["total"], 12288 * 1048576)
            self.assertIsNone(b["percent"])
            self.assertEqual(cmd.call_args.args[0], "nvidia-smi")

    def test_amd_reads_sysfs(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            dev = root / "class/drm/card1/device"
            hw = dev / "hwmon/hwmon0"
            hw.mkdir(parents=True)
            for file, value in {"vendor":"0x1002", "gpu_busy_percent":"70", "mem_info_vram_used":"100", "mem_info_vram_total":"200"}.items():
                (dev / file).write_text(value)
            (hw / "temp1_input").write_text("57000")
            (hw / "temp1_label").write_text("edge")
            with patch.object(perf, "SYS", root):
                gpu, = perf.amd_gpus()
            self.assertEqual((gpu["percent"], gpu["temperature"], gpu["vram"]["percent"]), (70, 57, 50))

    def test_closed_pill_reads_status_only(self):
        with patch.object(perf, "command", side_effect=["balanced", '{"on": true, "playing": false}']) as cmd:
            self.assertEqual(perf.status()["profile"], "balanced")
            self.assertEqual([c.args for c in cmd.call_args_list],
                             [("powerprofilesctl", "get"), ("/usr/libexec/halflight-game-mode", "status")])

    def test_absent_hardware_has_no_misleading_percentages(self):
        with tempfile.TemporaryDirectory() as tmp, patch.object(perf, "SYS", Path(tmp)), patch.object(perf, "PROC", Path(tmp)), patch.object(perf, "command", return_value=""), patch.object(perf.time, "sleep"):
            data = perf.snapshot()
        self.assertIsNone(data["gpu"])
        self.assertIsNone(data["cpu"]["percent"])
        self.assertIsNone(data["memory"]["percent"])
        self.assertIsNone(data["profile"])


class PanelTests(unittest.TestCase):
    def layout(self, custom=False):
        widgets = [panel.MUSIC, panel.SPACER, panel.START, panel.TASKS, panel.SPACER, "org.kde.plasma.systemtray"]
        if custom:
            widgets.append("org.kde.plasma.weather")
        text = "# Preserve me\n[Containments][2]\nplugin=org.kde.panel\nlocation=4\n"
        text += "\n[Containments][2][General]\nAppletOrder=" + ";".join(str(i) for i in range(3, 3 + len(widgets))) + "\n"
        for i, widget in enumerate(widgets, 3):
            text += f"\n[Containments][2][Applets][{i}]\nplugin={widget}\nimmutability=1\n"
        text += "\n[Containments][2][Applets][6][Configuration][General]\nlaunchers=applications:steam.desktop,applications:custom.desktop\n"
        return text

    def test_inserts_only_one_widget_and_preserves_other_configuration(self):
        before = self.layout()
        after = panel.migrate(before)
        self.assertIn("AppletOrder=9;3;4;5;6;7;8", after)
        self.assertEqual(after.count("plugin=" + panel.PLUGIN), 1)
        self.assertEqual(after.split("\n\n[Containments][2][Applets][9]")[0].replace("AppletOrder=9;", "AppletOrder="), before.rstrip("\n"))
        self.assertEqual(panel.migrate(after), after)

    def test_custom_panel_is_untouched(self):
        before = self.layout(custom=True)
        self.assertEqual(panel.migrate(before), before)

    def test_non_bottom_panel_is_untouched(self):
        before = self.layout().replace("location=4", "location=3")
        self.assertEqual(panel.migrate(before), before)


if __name__ == "__main__":
    unittest.main()
