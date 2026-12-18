pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import qs.Common
import qs.Modules.Plugins
import qs.Modules.ControlCenter
import qs.Modules.ControlCenter.Widgets
import qs.DCommon.Widgets

// Control Center tile for the detachable keyboard RGB light. Single tap
// anywhere toggles it; long press opens the quick effect menu. Settings are
// persisted under the main lenovoExtras plugin so the "联想附加功能" page stays
// the single configuration home.
PluginComponent {
    id: root

    readonly property var ctlPath: "/usr/local/bin/lenovo-extras-ctl"
    readonly property var modeOptions: [
        { label: "常亮", value: "always", icon: "light_mode" },
        { label: "彩色律动", value: "color_pulse", icon: "auto_awesome" },
        { label: "白色呼吸", value: "breathe", icon: "air" }
    ]

    property bool available: false
    property bool lightOn: false
    property string rgb: "#ffffff"
    property string lightMode: "always"
    property string lightSpeed: "medium"

    function modeLabel(mode) {
        for (var i = 0; i < modeOptions.length; i++)
            if (modeOptions[i].value === mode)
                return modeOptions[i].label;
        return mode;
    }

    function saveMain(key, value) {
        if (!pluginService)
            return;
        try {
            pluginService.savePluginData("lenovoExtras", key, value);
        } catch (e) {}
    }

    function loadStatus() {
        Proc.runCommand("lenovoKbd.status", [ctlPath, "status"], function(out, code) {
            if (code !== 0) {
                root.available = false;
                return;
            }
            try {
                const state = JSON.parse(out);
                const kb = state.keyboard || {};
                root.available = !!kb.available;
                if (!root.available)
                    return;
                root.lightOn = !!kb.enabled;
                root.rgb = "#" + (kb.rgb || "ffffff");
                const rawMode = kb.mode === "pulse" ? "color_pulse" : kb.mode;
                root.lightMode = rawMode === "flash" || rawMode === "blink" ? "color_pulse" : (rawMode || "always");
                root.lightSpeed = kb.speed || "medium";
            } catch (e) {
                root.available = false;
            }
        }, 0, 5000, root);
    }

    function apply() {
        if (!root.available)
            return;
        const allowed = ["always", "color_pulse", "breathe"];
        const mode = allowed.indexOf(root.lightMode) !== -1 ? root.lightMode : "always";
        Quickshell.execDetached([ctlPath, "keyboard", "apply", root.rgb, mode,
                                 root.lightOn ? "1" : "0", root.lightSpeed]);
        saveMain("keyboardEnabled", root.lightOn);
        saveMain("keyboardMode", mode);
        saveMain("keyboardSpeed", root.lightSpeed);
    }

    function toggle() {
        if (!root.available)
            return;
        root.lightOn = !root.lightOn;
        apply();
    }

    function setMode(mode) {
        root.lightMode = mode;
        root.lightOn = true;
        apply();
    }

    ccWidgetIcon: "keyboard"
    ccWidgetPrimaryText: "键盘彩灯"
    ccWidgetSecondaryText: !available ? "未连接" : (lightOn ? "已开启 · " + modeLabel(lightMode) : "已关闭")
    ccWidgetIsActive: available && lightOn
    ccWidgetIsToggle: true
    ccWidgetToggleOnTap: true
    ccDetailHeight: 280

    onCcWidgetToggled: root.toggle()

    Timer {
        interval: 2000
        running: true
        repeat: true
        onTriggered: root.loadStatus()
    }
    Timer {
        interval: 250
        running: true
        repeat: false
        onTriggered: root.loadStatus()
    }

    ccDetailContent: Component {
        Item {
            readonly property string title: "键盘彩灯"

            DFlickable {
                anchors.fill: parent
                contentHeight: detailColumn.height
                clip: true

                Column {
                    id: detailColumn
                    width: parent.width
                    spacing: CcMetrics.detailContentGap

                    CcGroup {
                        Repeater {
                            model: root.modeOptions

                            CcListRow {
                                required property var modelData

                                iconName: modelData.icon
                                title: modelData.label
                                active: root.lightMode === modelData.value
                                clickable: true
                                onClicked: root.setMode(modelData.value)
                            }
                        }
                    }
                }
            }
        }
    }
}
