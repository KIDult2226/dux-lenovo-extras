pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import qs.Common
import qs.Modules.Plugins
import qs.Modules.ControlCenter
import qs.Modules.ControlCenter.Widgets
import qs.DCommon.Widgets

// Control Center quick tile for the rear PM8550 flashlight. The icon box
// toggles torch on/off; tapping the label opens the five-level detail page.
PluginComponent {
    id: root

    property bool torchOn: false
    property string torchLevel: "5"
    property bool userInteracted: false

    readonly property string ctlPath: "/usr/local/bin/lenovo-extras-ctl"
    readonly property var levelValues: ({ "1": 51, "2": 102, "3": 153, "4": 204, "5": 255 })
    readonly property var levelPercents: ({ "1": 20, "2": 40, "3": 60, "4": 80, "5": 100 })

    ccWidgetIcon: "flashlight_on"
    ccWidgetPrimaryText: "手电筒"
    ccWidgetSecondaryText: torchOn ? ("亮度 " + torchLevel + " 档 · " + levelPercents[torchLevel] + "%") : "已关闭"
    ccWidgetIsActive: torchOn
    ccWidgetIsToggle: true
    // Tap anywhere toggles; long-press/right-click opens the 5-level detail menu.
    ccWidgetToggleOnTap: true
    ccDetailHeight: 330

    function runCtl(action, args, done) {
        const command = [ctlPath, action].concat(args);
        Proc.runCommand("lenovoExtras.widget." + action, command, function(out, code) {
            if (done)
                done(out, code);
        }, 0, 5000, root);
    }

    function loadState() {
        if (pluginService && pluginId) {
            const savedLevel = pluginService.loadPluginData(pluginId, "torchLevel", "5");
            if (["1", "2", "3", "4", "5"].indexOf(String(savedLevel)) !== -1)
                torchLevel = String(savedLevel);
        }
        runCtl("status", [], function(out, code) {
            if (code !== 0)
                return;
            if (root.userInteracted)
                return;
            try {
                const state = JSON.parse(out);
                const t = state.torch || {};
                if (t.available) {
                    if (t.brightness > 0) {
                        torchOn = true;
                        if (["1", "2", "3", "4", "5"].indexOf(String(t.level)) !== -1)
                            torchLevel = String(t.level);
                    } else {
                        torchOn = false;
                    }
                }
            } catch (e) {
                // Keep the last known state if the helper output is malformed.
            }
        });
    }

    function saveState() {
        if (pluginService && pluginId) {
            pluginService.savePluginData(pluginId, "torchEnabled", torchOn);
            pluginService.savePluginData(pluginId, "torchLevel", torchLevel);
        }
    }

    function applyTorch() {
        // execDetached launches immediately and survives the Control Center
        // tile being destroyed when the popup closes. Proc.runCommand owned
        // by this Item can be aborted before its debounce timer fires.
        if (torchOn)
            Quickshell.execDetached([ctlPath, "torch", "level", torchLevel]);
        else
            Quickshell.execDetached([ctlPath, "torch", "set", "0"]);
    }

    function setTorchLevel(level) {
        if (["1", "2", "3", "4", "5"].indexOf(String(level)) === -1)
            return;
        root.userInteracted = true;
        torchLevel = String(level);
        if (torchOn)
            applyTorch();
        saveState();
    }

    onCcWidgetToggled: {
        root.userInteracted = true;
        torchOn = !torchOn;
        applyTorch();
        saveState();
    }

    Timer {
        interval: 250
        repeat: false
        running: true
        onTriggered: root.loadState()
    }

    ccDetailContent: Component {
        Item {
            readonly property string title: "手电筒亮度"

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
                            model: [
                                { level: "1", icon: "brightness_low", text: "1 档 · 20% (约 100 mA)" },
                                { level: "2", icon: "brightness_low", text: "2 档 · 40% (约 200 mA)" },
                                { level: "3", icon: "brightness_medium", text: "3 档 · 60% (约 300 mA)" },
                                { level: "4", icon: "brightness_high", text: "4 档 · 80% (约 400 mA)" },
                                { level: "5", icon: "brightness_high", text: "5 档 · 100% (约 500 mA)" }
                            ]

                            CcListRow {
                                required property var modelData

                                iconName: modelData.icon
                                title: modelData.text
                                active: root.torchLevel === modelData.level
                                clickable: true
                                onClicked: root.setTorchLevel(modelData.level)
                            }
                        }
                    }
                }
            }
        }
    }
}
