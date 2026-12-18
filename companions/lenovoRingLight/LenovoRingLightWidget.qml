pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import qs.Common
import qs.Modules.Plugins
import qs.Modules.ControlCenter
import qs.Modules.ControlCenter.Widgets
import qs.DCommon.Widgets

// Control Center master switch for the AW22127 rear ring. Tap anywhere toggles
// the user's ring setting; long press opens the quick effect menu. The
// lenovoExtras daemon observes the same setting and yields while master is off.
PluginComponent {
    id: root

    readonly property var ctlPath: "/usr/local/bin/lenovo-extras-ctl"
    readonly property var effectOptions: [
        { label: "常亮", value: "steady", icon: "light_mode" },
        { label: "旋转", value: "rotation", icon: "rotate_right" },
        { label: "循环", value: "cycle", icon: "sync" }
    ]

    property bool ringEnabled: false
    property string ringColor: "#00ffcc"
    property string ringEffect: "steady"
    property int ringBrightness: 180

    function effectLabel(effect) {
        for (var i = 0; i < effectOptions.length; i++)
            if (effectOptions[i].value === effect)
                return effectOptions[i].label;
        return effect;
    }

    function loadState() {
        if (!pluginService)
            return;
        try {
            ringEnabled = !!pluginService.loadPluginData("lenovoExtras", "ringEnabled", false);
            ringColor = String(pluginService.loadPluginData("lenovoExtras", "ringColor", "#00ffcc"));
            ringEffect = String(pluginService.loadPluginData("lenovoExtras", "ringEffect", "steady"));
            const raw = Number(pluginService.loadPluginData("lenovoExtras", "ringBrightness", 180));
            ringBrightness = isNaN(raw) ? 180 : Math.max(0, Math.min(255, Math.round(raw)));
        } catch (e) {}
    }

    function saveMain(key, value) {
        if (!pluginService)
            return;
        try {
            pluginService.savePluginData("lenovoExtras", key, value);
        } catch (e) {}
    }

    function applyBase() {
        const allowed = ["steady", "rotation", "cycle"];
        const effect = allowed.indexOf(ringEffect) !== -1 ? ringEffect : "steady";
        const brightness = ringEnabled ? ringBrightness : 0;
        Quickshell.execDetached([ctlPath, "ring", "apply", ringColor, effect, String(brightness)]);
    }

    function toggle() {
        ringEnabled = !ringEnabled;
        saveMain("ringEnabled", ringEnabled);
        applyBase();
    }

    function setEffect(effect) {
        ringEffect = effect;
        ringEnabled = true;
        saveMain("ringEffect", effect);
        saveMain("ringEnabled", true);
        applyBase();
    }

    ccWidgetIcon: "lightbulb"
    ccWidgetPrimaryText: "背部灯环"
    ccWidgetSecondaryText: ringEnabled ? "已开启 · " + effectLabel(ringEffect) : "已关闭"
    ccWidgetIsActive: ringEnabled
    ccWidgetIsToggle: true
    ccWidgetToggleOnTap: true
    ccDetailHeight: 280

    onCcWidgetToggled: root.toggle()

    Timer {
        interval: 1500
        running: true
        repeat: true
        onTriggered: root.loadState()
    }
    Timer {
        interval: 200
        running: true
        repeat: false
        onTriggered: root.loadState()
    }

    ccDetailContent: Component {
        Item {
            readonly property string title: "背部灯环"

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
                            model: root.effectOptions

                            CcListRow {
                                required property var modelData

                                iconName: modelData.icon
                                title: modelData.label
                                active: root.ringEffect === modelData.value
                                clickable: true
                                onClicked: root.setEffect(modelData.value)
                            }
                        }
                    }
                }
            }
        }
    }
}
