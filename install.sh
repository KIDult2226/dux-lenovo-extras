#!/bin/bash
# Install the Dux "联想附加功能" plugin family. Run as root for the helper/udev
# step, then run the user plugin step as the desktop user.
set -euo pipefail
cd "$(dirname "$(readlink -f "$0")")"

if [[ ${1:-} == --system ]]; then
    install -Dm755 lenovo-extras-ctl /usr/local/bin/lenovo-extras-ctl
    install -Dm644 70-lenovo-extras.rules /etc/udev/rules.d/70-lenovo-extras.rules
    udevadm control --reload
    udevadm trigger --subsystem-match=leds
    echo "Installed helper and udev rule"
else
    root="$HOME/.config/dms/plugins"
    dest="$root/lenovoExtras"
    mkdir -p "$dest"
    install -m644 plugin.json LenovoExtrasDaemon.qml LenovoExtrasWidget.qml LenovoExtrasSettings.qml "$dest/"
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
