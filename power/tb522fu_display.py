"""Shared display policy for the Y900 greeter and locked user seat."""
from pathlib import Path
import subprocess


BOE = Path('/sys/bus/mipi-dsi/devices/ae94000.dsi.0/of_node')
DOUBLE_TAP = Path('/sys/bus/spi/devices/spi0.0/double_tap')


def gesture_sleep():
    # A rollback DT lacks the three external enables needed to recover the
    # shared BOE/Novatek die after DCS Sleep In. Don't power it down there.
    if not all((BOE / f'{rail}-gpios').exists() for rail in ('iovdd', 'vsp', 'vsn')):
        return False
    try:
        return DOUBLE_TAP.read_text().strip() == '1'
    except FileNotFoundError:
        return False


def monitor_power(on):
    # niri already wakes on a key press, but not on lid-open or handoff.
    # Its power-on action is idempotent; bl_power is not a DSI state.
    action = 'power-on-monitors' if on else 'power-off-monitors'
    subprocess.run(['/usr/bin/niri', 'msg', 'action', action], check=True, timeout=3)
