#!/bin/bash
# Install the Dux "联想附加功能" plugin family. Run as root for the helper/udev
# step, then run the user plugin step as the desktop user.
set -euo pipefail
cd "$(dirname "$(readlink -f "$0")")"

if [[ ${1:-} == --system ]]; then
    install -Dm755 lenovo-extras-ctl /usr/local/bin/lenovo-extras-ctl
    install -Dm755 tb522fu-gaze-awake /usr/local/libexec/tb522fu-gaze-awake
    install -Dm644 tb522fu-gaze-awake.service /usr/lib/systemd/user/tb522fu-gaze-awake.service
    install -Dm644 70-lenovo-extras.rules /etc/udev/rules.d/70-lenovo-extras.rules
    install -Dm644 70-tb522fu-aon-cam.rules /etc/udev/rules.d/70-tb522fu-aon-cam.rules
    udevadm control --reload
    udevadm trigger --subsystem-match=leds
    udevadm trigger --subsystem-match=input
    udevadm trigger --subsystem-match=spi
    udevadm trigger --subsystem-match=misc --sysname-match=tb522fu-aon-cam || true
    echo "Installed helper, original AON attention daemon/unit and udev rules"
else
    root="$HOME/.config/dms/plugins"
    dest="$root/lenovoExtras"
    mkdir -p "$dest"
    install -m644 plugin.json LenovoExtrasDaemon.qml LenovoExtrasWidget.qml LenovoExtrasSettings.qml "$dest/"
    systemctl --user daemon-reload 2>/dev/null || true
    for companion in lenovoKbdLight lenovoRingLight; do
        mkdir -p "$root/$companion"
        install -m644 "companions/$companion/plugin.json" "companions/$companion"/*.qml "$root/$companion/"
    done
    echo "Installed plugin files to $root/lenovoExtras (+ lenovoKbdLight, lenovoRingLight)"
    echo "Enable with:"
    echo "  dms ipc call plugins enable lenovoExtras"
    echo "  dms ipc call plugins enable lenovoKbdLight"
    echo "  dms ipc call plugins enable lenovoRingLight"
fi
