import json
import os
from pathlib import Path
import subprocess
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]

LAPTOP = {"id": 0, "name": "eDP-1", "description": "BOE 0x06B3", "make": "BOE", "model": "0x06B3", "width": 1366, "height": 768,
          "refreshRate": 60, "scale": 1, "x": 0, "y": 0, "transform": 0, "disabled": False, "mirrorOf": "none", "focused": False}
MSI = {"id": 1, "name": "HDMI-A-2", "description": "Microstep MSI MP252 PC4T", "make": "Microstep", "model": "MSI MP252",
       "width": 1920, "height": 1080, "refreshRate": 60, "scale": 1, "x": 1366, "y": 0, "transform": 0, "disabled": False,
       "mirrorOf": "none", "focused": True}
LINES = ('hl.monitor({ output = "eDP-1", position = "auto", vrr = 0, mode = "1366x768@60", scale = 1 })\n'
         'hl.monitor({ output = "HDMI-A-2", position = "auto", vrr = 0, mode = "1920x1080@60", scale = 1 })\n')


class MultiMonitor(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.home = Path(tmp.name)
        self.config = self.home / ".config/hypr/monitors.lua"
        self.config.parent.mkdir(parents=True)
        self.config.write_text(LINES)
        (self.home / "systemd-run").write_text("#!/bin/sh\nexit 0\n")
        (self.home / "systemd-run").chmod(0o755)
        self.monitors([LAPTOP, MSI])

    def monitors(self, mons):
        hyprctl = self.home / "hyprctl"
        hyprctl.write_text("#!/bin/sh\n[ \"$1\" = reload ] && exit 0\nprintf '%s' '" + json.dumps(mons) + "'\n")
        hyprctl.chmod(0o755)

    def run_display(self, *args, check=True):
        env = {**os.environ, "HOME": str(self.home), "PATH": str(self.home) + ":" + os.environ["PATH"]}
        return subprocess.run([ROOT / "bin/display", *args], env=env, capture_output=True, text=True, check=check)

    def test_list_names_every_monitor_with_its_place(self):
        out = json.loads(self.run_display("list").stdout)
        self.assertEqual([(m["name"], m["label"], m["number"], m["x"], m["logicalWidth"]) for m in out],
                         [("eDP-1", "Built-in display", 1, 0, 1366), ("HDMI-A-2", "MSI MP252", 2, 1366, 1920)])

    def test_output_flag_edits_the_named_monitor(self):
        self.run_display("-o", "eDP-1", "set", "scale", "1.25")
        lines = self.config.read_text().splitlines()
        self.assertIn("scale = 1.25", lines[0])
        self.assertIn("scale = 1 ", lines[1])

    def test_rotating_moves_the_neighbour_to_the_new_edge(self):
        self.run_display("-o", "eDP-1", "set", "rotation", "90")
        self.assertIn('position = "768x0"', self.config.read_text().splitlines()[1])

    def test_arrange_moves_several_monitors_in_one_change(self):
        self.run_display("arrange", "HDMI-A-2=0x0", "eDP-1=1920x312")
        lines = self.config.read_text().splitlines()
        self.assertIn('position = "1920x312"', lines[0])
        self.assertIn('position = "0x0"', lines[1])

    def test_turning_off_and_on_again(self):
        self.run_display("-o", "eDP-1", "set", "enabled", "off")
        self.assertIn("disabled = true", self.config.read_text().splitlines()[0])
        self.run_display("-o", "eDP-1", "set", "enabled", "on")
        self.assertEqual(self.config.read_text(), LINES)

    def test_the_last_monitor_stays_on(self):
        self.monitors([{**LAPTOP, "disabled": True}, MSI])
        result = self.run_display("-o", "HDMI-A-2", "set", "enabled", "off", check=False)
        self.assertNotEqual(result.returncode, 0)
        self.assertEqual(self.config.read_text(), LINES)

    def test_mirror_and_back(self):
        self.run_display("-o", "eDP-1", "set", "mirror", "HDMI-A-2")
        self.assertIn('mirror = "HDMI-A-2"', self.config.read_text().splitlines()[0])
        self.assertNotEqual(self.run_display("-o", "HDMI-A-2", "set", "mirror", "HDMI-A-2", check=False).returncode, 0)
        self.run_display("-o", "eDP-1", "set", "mirror", "none")
        self.assertEqual(self.config.read_text(), LINES)

    def test_removing_a_setting_from_a_multiline_rule(self):
        self.config.write_text('hl.monitor({\n    output = "eDP-1",\n    mirror = "HDMI-A-2",\n    scale = 1,\n})\n')
        self.run_display("-o", "eDP-1", "set", "mirror", "none")
        self.assertEqual(self.config.read_text(), 'hl.monitor({\n    output = "eDP-1",\n    scale = 1,\n})\n')

    def test_layouts(self):
        self.run_display("-o", "HDMI-A-2", "layout", "only")
        lines = self.config.read_text().splitlines()
        self.assertIn("disabled = true", lines[0])
        self.assertIn('position = "0x0"', lines[1])
        self.monitors([{**LAPTOP, "disabled": True}, {**MSI, "x": 0}])
        self.run_display("layout", "extend")
        lines = self.config.read_text().splitlines()
        self.assertNotIn("disabled", lines[0])
        self.assertIn('position = "0x0"', lines[1])
        self.assertIn('position = "1920x0"', lines[0])
        self.run_display("-o", "HDMI-A-2", "layout", "mirror")
        self.assertIn('mirror = "HDMI-A-2"', self.config.read_text().splitlines()[0])
        self.assertNotIn("mirror", self.config.read_text().splitlines()[1])


if __name__ == "__main__":
    unittest.main()
