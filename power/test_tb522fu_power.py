#!/usr/bin/python3
"""Focused decision tests for the candidate tb522fu-power.

Run with the system interpreter (the board's), not a conda one:
    /usr/bin/python3 -m unittest -v test_tb522fu_power.py
No D-Bus, compositor, backlight, or lid device is touched.
"""
from contextlib import redirect_stdout
import importlib.machinery
import importlib.util
import io
import os
from pathlib import Path
import shutil
import tempfile
import time
import unittest

HERE = Path(__file__).resolve().parent
TMP = HERE / 'tmp'
RUNTIME_TMP = TMP / 'runtime'
RUNTIME_TMP.mkdir(parents=True, exist_ok=True)


def load_module():
    os.environ.setdefault('XDG_RUNTIME_DIR', str(RUNTIME_TMP))
    loader = importlib.machinery.SourceFileLoader('tb522fu_power', str(HERE / 'tb522fu-power'))
    spec = importlib.util.spec_from_loader(loader.name, loader)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


class PowerActions(unittest.TestCase):
    def setUp(self):
        self.mod = load_module()
        self.root = Path(tempfile.mkdtemp(dir=TMP))
        self.addCleanup(shutil.rmtree, self.root, True)
        self.mod.RUNTIME = self.root
        self.mod.SAVED = self.root / 'saved'
        self.mod.RESUMED = self.root / 'resumed'
        self.level = 331
        self.is_locked = True
        self.lid = None
        self.calls = []

        def change(value):
            self.calls.append(('change', value))
            self.level = value

        self.mod.brightness = lambda: self.level
        self.mod.change = change
        self.outputs = []
        self.mod.monitor_power = lambda on: self.outputs.append((on, self.level))
        self.mod.gesture_sleep = lambda: True
        self.mod.locked = lambda: self.is_locked
        self.mod.request_lock = lambda: self.calls.append(('lock',))
        self.panel_events = []
        self.mod.panel_blanked = lambda dark: self.panel_events.append((dark, self.level))

        def start_unit():
            self.calls.append(('start',))
            if self.level > 1:
                self.mod.SAVED.write_text(str(self.level))
            self.level = 0
        self.mod.start_unit = start_unit
        self.mod.stop_unit = lambda: self.calls.append(('stop',))
        self.original_wait_lid = self.mod.wait_lid
        self.mod.wait_lid = lambda expected: self.lid

    def test_repeated_power_wake_rearms_only_while_open(self):
        self.lid = False
        def start():
            self.mod.write_saved(self.level)
            self.mod.sleep_panel()
        self.mod.start_unit = start
        self.mod.stop_unit = self.mod.wake
        for action in ('resume', 'toggle', 'resume'):
            self.mod.handle('toggle', time.monotonic() + 1)
            self.assertEqual((self.level, self.mod.read_saved()), (0, 331))
            self.mod.handle(action, time.monotonic() + 2)
            self.assertEqual((self.level, self.mod.read_saved()), (331, None))
            self.assertTrue(self.is_locked)
        self.assertEqual(self.outputs, [(False, 0), (True, 0)] * 3)

    def test_no_gesture_sleep_with_closed_or_unknown_cover_or_rollback(self):
        for self.lid, enabled in ((True, True), (None, True), (False, False)):
            self.level = 331
            self.mod.gesture_sleep = lambda: enabled
            self.mod.sleep_panel()
            self.assertEqual(self.level, 0)
            self.assertEqual(self.outputs, [])

    # cover -------------------------------------------------------------

    def test_cover_closed_locks_then_blanks(self):
        self.lid = True
        self.mod.handle('cover')
        self.assertEqual(self.calls, [('lock',), ('start',)])
        self.assertEqual(self.panel_events, [(True, 331)])

    def test_cover_lid_open_does_not_blank(self):
        self.lid = False
        self.mod.handle('cover')
        self.assertEqual(self.calls, [('lock',)])
        self.assertEqual(self.panel_events, [(True, 331), (False, 331)])

    def test_cover_unknown_state_does_not_blank(self):
        self.lid = None
        self.mod.handle('cover')
        self.assertEqual(self.calls, [('lock',)])

    def test_cover_clears_stale_saved_level_before_blanking(self):
        self.lid = True
        self.mod.SAVED.write_text('120')
        self.mod.handle('cover')
        self.assertEqual(self.calls, [('lock',), ('stop',), ('start',)])
        self.assertEqual(self.mod.SAVED.read_text(), '331')

    def test_cover_after_idle_preserves_the_original_level_and_lock(self):
        self.lid = False
        self.mod.handle('idle')
        self.lid = True
        self.mod.handle('cover')
        self.mod.handle('resume')
        self.assertEqual((self.level, self.mod.read_saved()), (0, 331))
        self.assertEqual(self.calls, [('start',), ('lock',)])
        self.lid = False
        self.mod.handle('resume')
        self.assertEqual((self.level, self.mod.read_saved()), (331, None))
        self.assertEqual(self.calls[-2:], [('stop',), ('change', 331)])

    def test_dark_cover_notification_needs_the_driver_and_never_changes_light(self):
        dev = self.root / 'serial1-0'
        dev.mkdir()
        self.mod.SERDEV = self.root
        self.level = 0
        manager = self.mod.BUS + '.Manager'
        changed = self.mod._dark_lid_changed
        with redirect_stdout(io.StringIO()) as log:
            changed(manager, {'LidClosed': True}, [])
            (dev / 'statistics').write_text('lid_closed=0')
            changed(manager, {'LidClosed': True}, [])
            (dev / 'statistics').write_text('lid_closed=1')
            changed(manager, {'LidClosed': False}, [])
            changed(manager, {}, ['LidClosed'])
            changed(self.mod.BUS + '.Session', {'LidClosed': True}, [])
            self.level = 331
            changed(manager, {'LidClosed': True}, [])
            self.assertEqual(log.getvalue(), '')
            self.level = 0
            changed(manager, {'LidClosed': True}, [])
            self.assertEqual(log.getvalue(), 'Lid closed while blank\n')
        self.assertEqual(self.calls, [])

    def test_cover_fails_loudly_if_the_panel_stays_lit(self):
        self.lid = True
        self.mod.start_unit = lambda: self.calls.append(('start',))
        with self.assertRaises(RuntimeError):
            self.mod.handle('cover')
        self.assertEqual(self.panel_events, [(True, 331), (False, 331)])

    def test_no_ack_still_locks_but_does_not_start_blank(self):
        def notify(dark):
            if dark:
                raise RuntimeError('missing acknowledgement')

        self.mod.panel_blanked = notify
        with self.assertRaisesRegex(RuntimeError, 'missing acknowledgement'):
            self.mod.handle('toggle')
        self.assertEqual(self.calls, [('lock',)])
        self.assertEqual(self.level, 331)

    def test_side_key_pauses_before_lock_and_notifies_once_after_restore(self):
        def lock():
            self.assertEqual(self.panel_events, [(True, 331)])
            self.is_locked = True

        self.is_locked = False
        self.mod.request_lock = lock
        self.mod.stop_unit = self.mod.wake
        self.mod.handle('toggle')
        self.assertEqual(self.level, 0)
        self.mod.handle('toggle')
        self.assertEqual(self.panel_events, [(True, 331), (False, 331)])
        self.assertTrue(self.is_locked)

    # resume ------------------------------------------------------------

    def test_resume_open_restores_and_marks_resume(self):
        self.lid = False
        self.level = 0
        self.mod.SAVED.write_text('331')
        self.mod.handle('resume')
        self.assertEqual(self.calls, [('stop',), ('change', 331)])
        self.assertFalse(self.mod.SAVED.exists())
        self.assertTrue(self.mod.RESUMED.exists())
        self.assertEqual(self.level, 331)

    def test_resume_does_not_light_a_closed_lid(self):
        # The regression: swayidle's resume carries a still-open logind value.
        self.lid = True
        self.level = 0
        self.mod.SAVED.write_text('331')
        self.mod.handle('resume')
        self.assertEqual(self.outputs, [])
        self.assertEqual(self.calls, [])
        self.assertEqual(self.level, 0)
        self.assertTrue(self.mod.SAVED.exists())

    def test_resume_reblanks_a_closed_lid_that_is_lit(self):
        self.lid = True
        self.level = 331
        self.mod.SAVED.write_text('331')
        self.mod.handle('resume')
        self.assertEqual(self.calls, [('stop',), ('start',)])

    def test_resume_unknown_lid_state_stays_dark(self):
        self.lid = None
        self.level = 0
        self.mod.SAVED.write_text('331')
        self.mod.handle('resume')
        self.assertEqual(self.calls, [])
        self.assertEqual(self.level, 0)
        self.assertFalse(self.mod.RESUMED.exists())

    def test_resume_without_saved_level_does_not_guess(self):
        self.lid = False
        self.level = 331
        self.mod.handle('resume')
        self.assertEqual(self.calls, [])
        self.assertFalse(self.mod.RESUMED.exists())

    def test_lid_open_after_a_different_session_blanked_the_panel(self):
        self.lid = False
        self.level = 0
        self.mod.handle('resume')
        self.mod.handle('toggle')
        self.assertEqual(self.calls, [('change', self.mod.DEFAULT_BRIGHTNESS)])

    def test_closed_lid_blocks_side_key_and_stop_post_wake(self):
        self.lid = True
        self.level = 0
        self.mod.SAVED.write_text('411')
        self.fake_dbus(self.foreground_state())
        self.mod.handle('toggle')
        self.mod.main(['tb522fu-power', 'wake'])
        self.assertEqual(self.calls, [])
        self.assertEqual(self.level, 0)
        self.assertEqual(self.panel_events, [])
        self.assertEqual(self.mod.SAVED.read_text(), '411')

    def test_new_desktop_recovers_dark_open_screen_but_not_a_lock(self):
        self.level = 0
        self.lid = False
        self.mod.props = self
        self.Get = lambda *_: self.is_locked
        self.mod.handle('watch')
        self.assertEqual(self.calls, [])
        self.is_locked = False
        self.mod.handle('watch')
        self.mod.handle('watch')
        self.assertEqual(self.calls, [('change', self.mod.DEFAULT_BRIGHTNESS)])

    def test_new_desktop_under_cover_locks_before_blanking(self):
        self.lid = True
        self.mod.props = self
        self.Get = lambda *_: False
        self.mod.handle('watch')
        self.assertEqual(self.calls, [('lock',), ('start',)])
        self.assertEqual(self.level, 0)

    def test_unusable_levels_during_handoff_restore_a_visible_panel(self):
        self.lid = False
        for level in ('1', '4096'):
            self.level = 0
            self.mod.SAVED.write_text(level)
            self.mod.handle('resume')
            self.assertEqual(self.level, self.mod.DEFAULT_BRIGHTNESS)
            self.assertFalse(self.mod.SAVED.exists())

    def test_resume_restores_when_stop_consumed_the_saved_file(self):
        # ExecStopPost wake can take the file before systemctl stop returns.
        def stop_without_restore():
            self.calls.append(('stop',))
            self.mod.SAVED.unlink(missing_ok=True)
        self.mod.stop_unit = stop_without_restore
        self.lid = False
        self.level = 0
        self.mod.SAVED.write_text('331')
        self.mod.handle('resume')
        self.assertEqual(self.calls, [('stop',), ('change', 331)])
        self.assertEqual(self.level, 331)

    def test_reclose_during_stop_preserves_level_until_next_open(self):
        for action in ('resume', 'toggle'):
            with self.subTest(action=action):
                self.mod.RESUMED.unlink(missing_ok=True)
                self.level, self.lid = 0, False
                self.mod.write_saved(413)

                def reclose():
                    self.lid = True
                    self.mod.wake()  # stop helper sees the new switch state first

                self.mod.stop_unit = reclose
                self.mod.handle(action)
                self.assertEqual(self.level, 0)
                self.assertEqual(self.mod.read_saved(), 413)
                self.assertFalse(self.mod.RESUMED.exists())
                self.lid = False
                self.mod.stop_unit = self.mod.wake
                self.mod.handle('resume')
                self.assertEqual(self.level, 413)
                self.assertFalse(self.mod.SAVED.exists())
                self.assertTrue(self.mod.RESUMED.exists())

    def test_brightness_write_under_cover_is_not_a_wake(self):
        self.lid = True
        self.mod.handle('cover')
        self.level = 907
        self.assertTrue(self.mod._keep_blank(907))
        self.assertEqual(self.level, 0)
        self.assertTrue(self.mod._keep_blank(907))  # delayed actual_brightness
        self.assertEqual(self.calls.count(('change', 0)), 1)
        self.assertEqual(self.mod.read_saved(), 331)
        self.lid = False
        self.mod.handle('resume')
        self.assertEqual(self.level, 331)

    def test_side_key_cannot_leave_a_closed_panel_lit(self):
        self.lid = True
        self.mod.write_saved(402)
        self.mod.handle('toggle')
        self.assertEqual(self.level, 0)
        self.assertIn(('lock',), self.calls)

    def test_explicit_brightness_releases_blank_on_open_or_unlock(self):
        for self.lid, self.is_locked in ((False, True), (None, True), (True, False)):
            with self.subTest(lid=self.lid, locked=self.is_locked):
                self.assertFalse(self.mod._keep_blank(331))
                self.assertEqual(self.level, 331)
                self.assertEqual(self.calls, [])

    # idle --------------------------------------------------------------

    def test_wake_supersedes_queued_idle_but_not_the_next_timeout(self):
        for wake in ('resume', 'toggle'):
            with self.subTest(wake=wake):
                self.mod.RESUMED.unlink(missing_ok=True)
                self.lid, self.level = False, 617
                self.mod.handle('idle')
                queued = time.monotonic()
                self.mod.handle(wake)
                restored = float(self.mod.RESUMED.read_text())
                for when in (queued, restored + .2):
                    self.mod.handle('idle', when)
                    self.assertEqual(self.level, 617)
                    self.assertFalse(self.mod.SAVED.exists())
                self.mod.handle('idle', restored + 20)
                self.assertEqual(self.level, 0)
                self.assertEqual(self.mod.read_saved(), 617)
                self.mod.handle('resume')

    def test_cover_during_wake_still_blanks_and_restores_on_open(self):
        self.lid, self.level = False, 0
        self.mod.write_saved(512)
        self.mod.handle('resume')
        self.lid = True
        self.mod.handle('cover')
        self.assertEqual(self.level, 0)
        self.mod.handle('resume')
        self.assertEqual(self.level, 0)
        self.lid = False
        self.mod.handle('resume')
        self.assertEqual(self.level, 512)

    def test_idle_blanks_locked_lit_session(self):
        self.mod.handle('idle')
        self.assertEqual(self.calls, [('start',)])

    def test_idle_never_locks_the_session(self):
        self.is_locked = False
        self.mod.handle('idle')
        self.assertEqual(self.calls, [])

    def test_idle_on_dark_session_is_a_no_op(self):
        self.level = 0
        self.mod.handle('idle')
        self.assertEqual(self.calls, [])

    # toggle (side key) -------------------------------------------------

    def test_toggle_from_blank_restores(self):
        self.level = 0
        self.mod.SAVED.write_text('331')
        self.mod.handle('toggle')
        self.assertEqual(self.calls, [('stop',), ('change', 331)])

    def test_toggle_dark_without_saved_level_uses_default(self):
        self.level = 0
        self.mod.handle('toggle')
        self.assertEqual(self.calls, [('change', self.mod.DEFAULT_BRIGHTNESS)])
        self.assertEqual(self.panel_events, [(False, self.mod.DEFAULT_BRIGHTNESS)])

    def test_toggle_lit_locks_and_blanks(self):
        self.mod.handle('toggle')
        self.assertEqual(self.calls, [('lock',), ('start',)])

    def test_toggle_is_ignored_right_after_a_resume(self):
        self.mod.RESUMED.write_text(str(time.monotonic()))
        self.level = 0
        self.mod.SAVED.write_text('331')
        self.mod.handle('toggle')
        self.assertEqual(self.calls, [])

    def test_stale_resume_stamp_does_not_block_toggle(self):
        self.mod.RESUMED.write_text(str(time.monotonic() - 5))
        self.mod.handle('toggle')
        self.assertEqual(self.calls, [('lock',), ('start',)])

    # saved level and lid source ---------------------------------------

    def test_saved_level_rejects_and_removes_junk(self):
        self.mod.SAVED.write_text('x')
        self.assertIsNone(self.mod.read_saved())
        self.assertFalse(self.mod.SAVED.exists())
        self.mod.SAVED.write_text('0')
        self.assertIsNone(self.mod.read_saved())
        self.assertFalse(self.mod.SAVED.exists())

    def test_driver_lid_reads_the_published_switch_state(self):
        dev = self.root / 'serial1-0'
        dev.mkdir()
        (dev / 'statistics').write_text(
            'powered=1 lid_closed=1 frames=4 rejected=0 keys=0 touch=0 sync=3\n'
            'echoes=1 tx_errors=0 replies=0\n')
        self.mod.SERDEV = self.root
        self.assertIs(self.mod.driver_lid(), True)
        (dev / 'statistics').write_text('powered=1 lid_closed=0 frames=4\n')
        self.assertIs(self.mod.driver_lid(), False)

    def test_driver_lid_absent_is_unknown(self):
        self.mod.SERDEV = self.root
        (self.root / 'serial1-0').mkdir()
        self.assertIsNone(self.mod.driver_lid())

    def test_wait_lid_prefers_the_driver_copy(self):
        self.mod.wait_lid = self.original_wait_lid
        self.mod.driver_lid = lambda: True
        self.mod.logind_lid = lambda: self.fail('logind must not be consulted')
        self.assertIs(self.mod.wait_lid(True), True)

    def test_wait_lid_polls_logind_until_it_settles(self):
        self.mod.wait_lid = self.original_wait_lid
        self.mod.driver_lid = lambda: None
        self.mod.LID_WAIT = .3
        values = [False, False, True]

        def logind():
            return values.pop(0) if values else True
        self.mod.logind_lid = logind
        self.assertIs(self.mod.wait_lid(True), True)

    def test_wait_lid_returns_the_settled_value_on_timeout(self):
        self.mod.wait_lid = self.original_wait_lid
        self.mod.driver_lid = lambda: None
        self.mod.LID_WAIT = .05
        self.mod.logind_lid = lambda: False
        self.assertIs(self.mod.wait_lid(True), False)

    # CLI wiring --------------------------------------------------------

    def fake_dbus(self, state):
        class Bus:
            def get_object(self, name, path):
                return object()

        class Manager:
            def GetSession(self, sid):
                return '/org/freedesktop/login1/session/1'

        class Props:
            def GetAll(self, iface):
                return state

        self.mod.dbus.SystemBus = lambda: Bus()
        self.mod.dbus.Interface = lambda obj, iface: (
            Manager() if iface.endswith('.Manager') else
            Props() if iface.endswith('.Properties') else object())
        self.mod.DBusGMainLoop = lambda **kwargs: None

    def foreground_state(self):
        return {'Active': True, 'Remote': False, 'Type': 'wayland',
                'Seat': ['seat0'], 'User': [os.getuid()]}

    def test_main_runs_actions_under_the_lock(self):
        self.fake_dbus(self.foreground_state())
        seen = []
        self.mod.handle = lambda action, requested: seen.append(action)
        self.assertEqual(self.mod.main(['tb522fu-power', 'cover']), 0)
        self.assertEqual(seen, ['cover'])
        self.assertTrue((self.root / 'tb522fu-power.lock').exists())

    def test_main_rejects_a_background_session(self):
        state = self.foreground_state()
        state['Active'] = False
        self.fake_dbus(state)
        with self.assertRaises(SystemExit):
            self.mod.main(['tb522fu-power', 'cover'])


if __name__ == '__main__':
    unittest.main()
