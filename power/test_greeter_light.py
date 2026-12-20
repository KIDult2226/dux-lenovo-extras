#!/usr/bin/python3
"""Decision tests for the other side of a blanked-display session change."""
import importlib.machinery
import importlib.util
from pathlib import Path
import tempfile
import unittest

import tb522fu_display as display


loader = importlib.machinery.SourceFileLoader(
    'greeter_light', str(Path(__file__).with_name('tb522fu-greeter-light')))
g = importlib.util.module_from_spec(importlib.util.spec_from_loader(loader.name, loader))
loader.exec_module(g)


class GreeterHandoff(unittest.TestCase):
    def test_button_and_hardware_wake_can_repeat_before_idle_timeout(self):
        for action in ('toggle', 'idle'):
            level = 1117
            for wake in ('resume', 'toggle', 'resume'):
                saved = level
                level = g.desired_level(action, False, level, 0, False)
                self.assertEqual(level, 0)
                level = g.desired_level(wake, False, level, saved, False)
                self.assertEqual(level, 1117)
                self.assertIsNone(g.desired_level('resume', False, level, 0, True))

    def test_disabled_or_incomplete_panel_never_enters_gesture_sleep(self):
        with tempfile.TemporaryDirectory() as root:
            old = display.BOE, display.DOUBLE_TAP
            try:
                display.BOE = Path(root)
                display.DOUBLE_TAP = display.BOE / 'double_tap'
                for line in ('iovdd', 'vsp', 'vsn'):
                    self.assertFalse(display.gesture_sleep())
                    (display.BOE / f'{line}-gpios').touch()
                self.assertFalse(display.gesture_sleep())
                display.DOUBLE_TAP.write_text('1\n')
                self.assertTrue(display.gesture_sleep())
                display.DOUBLE_TAP.write_text('0\n')
                self.assertFalse(display.gesture_sleep())
            finally:
                display.BOE, display.DOUBLE_TAP = old

    def test_handoff_does_not_override_a_lit_panel(self):
        self.assertIsNone(g.desired_level('handoff', False, 1200, 4095, False))
        self.assertIsNone(g.desired_level('handoff', False, 2, 4095, False))

    def test_lost_or_interrupted_save_does_not_strand_a_dark_screen(self):
        with tempfile.TemporaryDirectory() as tmp:
            state = Path(tmp) / 'saved'
            for text in (None, '', '0', '1', '-1', '4096', 'abc'):
                if text is not None:
                    state.write_text(text)
                saved = g.read_number(state, int)
                for level in (0, 1):
                    self.assertEqual(g.desired_level('handoff', False, level, saved, False), 331)

    def test_closed_cover_blocks_wake_for_every_source(self):
        for action in ('handoff', 'resume', 'toggle', 'idle', 'cover'):
            self.assertIsNone(g.desired_level(action, True, 0, 801, False))
            self.assertEqual(g.desired_level(action, True, 801, 0, False), 0)

    def test_late_cover_event_after_reopen_is_inert(self):
        self.assertIsNone(g.desired_level('cover', False, 901, 0, False))
        self.assertEqual(g.desired_level('resume', False, 0, 901, False), 901)

    def test_idle_and_button_both_orders(self):
        self.assertEqual(g.desired_level('idle', False, 781, 0, False), 0)
        self.assertEqual(g.desired_level('toggle', False, 0, 781, False), 781)
        self.assertIsNone(g.desired_level('resume', False, 781, 0, False))
        self.assertEqual(g.desired_level('resume', False, 0, 781, False), 781)
        self.assertIsNone(g.desired_level('toggle', False, 781, 0, True))
        self.assertEqual(g.desired_level('toggle', False, 781, 0, False), 0)

    def test_stale_idle_cannot_undo_wake_or_prevent_a_real_close(self):
        self.assertIsNone(g.desired_level('idle', False, 781, 0, True))
        self.assertEqual(g.desired_level('idle', False, 781, 0, False), 0)
        self.assertEqual(g.desired_level('cover', True, 781, 0, True), 0)
        self.assertEqual(g.desired_level('idle', True, 781, 0, True), 0)

    def test_driver_copy_precedes_logind_for_both_edges(self):
        with tempfile.TemporaryDirectory() as tmp:
            dev = Path(tmp) / 'serial1-0'
            dev.mkdir()
            for value in (1, 0):
                (dev / 'statistics').write_text(f'powered=1 lid_closed={value} frames=83\n')
                self.assertEqual(g.lid_closed(None, Path(tmp)), bool(value))


if __name__ == '__main__':
    unittest.main()
