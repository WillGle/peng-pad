"""Check the shell's gesture decisions without a Wayland display."""
import runpy
import unittest
from pathlib import Path

SHELL = Path(__file__).resolve().parents[1] / "ipad-config/legacy/tablet/ipad-work-shell"
gesture_action = runpy.run_path(str(SHELL))["gesture_action"]


class GestureTests(unittest.TestCase):
    def test_up_opens_home(self):
        self.assertEqual(gesture_action(8, -42), "show")

    def test_down_dismisses_home(self):
        self.assertEqual(gesture_action(-3, 44), "hide")

    def test_taps_and_horizontal_drags_do_not_trigger_home(self):
        for dx, dy in ((0, 0), (0, -13), (70, -44), (90, 0)):
            with self.subTest(dx=dx, dy=dy):
                self.assertIsNone(gesture_action(dx, dy))


if __name__ == "__main__":
    unittest.main()
