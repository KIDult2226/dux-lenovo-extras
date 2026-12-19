#!/bin/bash
# Install the Dux "联想附加功能" plugin family. Run as root for the helper/udev
# step, then run the user plugin step as the desktop user.
set -euo pipefail
cd "$(dirname "$(readlink -f "$0")")"

if [[ ${1:-} == --system ]]; then
    install -Dm755 lenovo-extras-ctl /usr/local/bin/lenovo-extras-ctl
    install -Dm755 tb522fu-gaze-awake /usr/local/libexec/tb522fu-gaze-awake
    install -Dm644 tb522fu-gaze-awake.service /usr/lib/systemd/user/tb522fu-gaze-awake.service
    install -Dm644 data/face_detection_yunet_2023mar.onnx /usr/local/share/tb522fu/face_detection_yunet_2023mar.onnx
    if [[ ! -x tb522fu-face-presence || tb522fu-face-presence.cpp -nt tb522fu-face-presence ]]; then
        g++ -O2 -std=c++17 tb522fu-face-presence.cpp -o tb522fu-face-presence \
            $(pkg-config --cflags gstreamer-1.0 gstreamer-app-1.0 gstreamer-video-1.0) -I/usr/include/opencv5 \
            $(pkg-config --libs gstreamer-1.0 gstreamer-app-1.0 gstreamer-video-1.0) \
            -lopencv_objdetect -lopencv_dnn -lopencv_imgcodecs -lopencv_imgproc -lopencv_core
    fi
    install -Dm755 tb522fu-face-presence /usr/local/libexec/tb522fu-face-presence
    install -Dm644 70-lenovo-extras.rules /etc/udev/rules.d/70-lenovo-extras.rules
    udevadm control --reload
    udevadm trigger --subsystem-match=leds
    udevadm trigger --subsystem-match=input
    udevadm trigger --subsystem-match=spi
    echo "Installed helper, attention service unit and udev rule"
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
