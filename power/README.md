# Y900 (TB522FU) userspace power policy

This directory contains the display policy for the Lenovo Y900 (TB522FU): blanking on the lock
screen and greeter, cover-close locking/blanking, and wake-key/lid-open/side-key
restore. It is a userspace policy only; it does not implement system suspend
(s2idle) or kernel power management.

## Files

| File | Installed destination | Mode |
| --- | --- | --- |
| `tb522fu-power` | `~/.local/libexec/tb522fu-power` (user) | `0755` |
| `tb522fu-media-key` | `~/.local/libexec/tb522fu-media-key` (user) | `0755` |
| `tb522fu_display.py` | `/usr/local/libexec/tb522fu_display.py` (root) plus `~/.local/libexec/tb522fu_display.py` symlink to it | `0644` |
| `tb522fu-greeter-light` | `/usr/local/libexec/tb522fu-greeter-light` (root) | `0755` |
| `niri_overrides.kdl` | `/etc/greetd/niri_overrides.kdl` (root) | `0644` |
| `tb522fu-lock-idle.service` | `~/.config/systemd/user/tb522fu-lock-idle.service` (user) | `0644` |
| `tb522fu-blank.service` | `~/.config/systemd/user/tb522fu-blank.service` (user) | `0644` |
| `niri-user-binds.kdl` | merge into `~/.config/niri/config.kdl` | `0644` |
| `test_tb522fu_power.py`, `test_greeter_light.py` | host-side unit tests only | `0755` |

Install the files above, merge the bindings and apply the matching Dux patch
before starting a new session. Install both units and run
`systemctl --user daemon-reload`. `tb522fu-lock-idle.service` is
`WantedBy=graphical-session.target` and is enabled for the user session;
`tb522fu-blank.service` has no `[Install]` section and is started/stopped on
demand by `tb522fu-power`.

## Niri user configuration (merge only)

`niri-user-binds.kdl` contains the power-policy subset of the tested user
`config.kdl`: `XF86PowerOff` (side key), `XF86WakeUp`, and `lid-close`/`lid-open`
switch events. Merge it into the existing user niri config; do not replace the
user's config with the raw CP279 `config.kdl`. The existing user config must also
contain (once):

```kdl
input {
    disable-power-key-handling
}
debug {
    keep-laptop-panel-on-when-lid-is-closed
}
```

The greeter include (`niri_overrides.kdl`) is installed at
`/etc/greetd/niri_overrides.kdl`. On the tested system `dms-greeter` generates
the greeter niri config with `include "/etc/greetd/niri_overrides.kdl"` when the
file exists.

## External dependencies and integration points

- **User niri/Dux stack**: user `dms.service` must be active for the user units
  (`After=`/`Requisite=dms.service`) and must expose the Dux lock IPC used by
  the scripts: `dms ipc call lock status` (including `sessionLockSecure`,
  `sessionLockLocked`, `pendingLock`, `lockInitiatedLocally`, `loginctlLocked`,
  `panelBlanked`), `dms ipc call lock lock`, and
  `dms ipc call lock setPanelBlanked true|false`. Current
  `DankMaterialShell` `main` (`bacd849ab4`) already provides these IPC methods
  and double-tap sleep; older DMS 2.1 needs the legacy
  `dux-core-tap-to-sleep.patch` applied with `patch -p1`.
  Do not reload a running shell while it owns the secure lock surface.
- **Side key**: `XF86PowerOff` calls `tb522fu-media-key`, which delegates a single
  press to `tb522fu-power toggle`. The optional screenshot chord also requires
  the physical volume-up binding and `mark-shot`. It is disabled while locked.
- **Greeter**: `swayidle` (tested 1.9.1-1) is spawned from `niri_overrides.kdl`
  for the 120 s greeter timeout, and `tb522fu-greeter-light` signals that
  process with `pkill` on a side-key toggle. `/usr/bin/niri` must exist because
  `tb522fu_display.py` calls it for `power-on-monitors`/`power-off-monitors`.
  `dms-greeter`/greetd integration and the `/usr/local/lib/y900-handoff/guard`
  are external to this export; its `original.sha256` must match the installed
  `/etc/greetd/niri_overrides.kdl`, `/usr/local/libexec/tb522fu-greeter-light`
  and `/usr/local/libexec/tb522fu_display.py` (regenerate or verify with the
  shipped files).
- **Runtime**: `/usr/bin/python3` with `dbus-python` and PyGObject (`gi.repository.GLib`,
  `GLibUnix`), systemd user manager (`systemctl --user`, `systemd-notify`),
  logind D-Bus (`org.freedesktop.login1`), and `XDG_RUNTIME_DIR`/
  `XDG_SESSION_ID` in the session environment. The scripts only act in a
  foreground `seat0`, wayland, non-remote logind session owned by the same UID.
- **Hardware sysfs**: `/sys/class/backlight/ktz8866-backlight/{brightness,actual_brightness}`;
  `/sys/bus/serial/devices/*/statistics` (`lid_closed=0|1` from the keyboard/cover
  MCU, used before logind as lid source); `/sys/bus/spi/devices/spi0.0/double_tap`;
  `/sys/bus/mipi-dsi/devices/ae94000.dsi.0/of_node/{iovdd,vsp,vsn}-gpios`.
  Gesture sleep is skipped when any of those three BOE enable GPIOs is absent
  (rollback devicetree).

## Residual limits

- This is display blanking/locking, not system suspend. A hardware double tap
  wakes the screen but does not authenticate or change the system sleep policy.
- Device-specific paths and names (`ktz8866-backlight`, `ae94000.dsi.0`,
  `spi0.0`, serial statistics, `dms` IPC, `/usr/bin/niri`) are not portable to
  other hardware or DMS versions.
