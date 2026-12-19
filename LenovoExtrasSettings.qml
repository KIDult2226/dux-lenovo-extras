pragma ComponentBehavior: Bound

import QtQuick
import qs.Common
import qs.Modules.Plugins
import qs.DCommon.Widgets

PluginSettings {
    id: root
    pluginId: "lenovoExtras"

    property bool ready: false
    property string statusText: ""
    property string lastError: ""
    readonly property string ctlPath: "/usr/local/bin/lenovo-extras-ctl"

    function runCtl(action, args, done) {
        const command = [ctlPath, action].concat(args);
        Proc.runCommand("lenovoExtras." + action + "." + args.join("."), command, function(out, code) {
            if (code !== 0) {
                root.lastError = (out || "").trim() || ("控制命令失败: exit " + code);
            } else {
                root.lastError = "";
            }
            if (done)
                done(out, code);
        }, 0, 5000, root);
    }

    function refreshStatus() {
        runCtl("status", [], function(out, code) {
            if (code !== 0) {
                root.statusText = "未检测到 Lenovo 控制节点";
                return;
            }
            try {
                const state = JSON.parse(out);
                const keyboard = state.keyboard && state.keyboard.available ? "已连接" : "未连接";
                const ring = state.ring && state.ring.available ? "已连接" : "未连接";
                const torch = state.torch && state.torch.available ? "已连接" : "未连接";
                const doubleTap = state.double_tap && state.double_tap.available
                    ? (state.double_tap.enabled ? "已开启" : "已关闭") : "不可用";
                const attention = state.attention && state.attention.available
                    ? (state.attention.active ? "运行中" : "已关闭") : "不可用";
                root.statusText = "键盘彩灯: " + keyboard + " · 背部灯环: " + ring
                    + " · 后置闪光灯: " + torch + " · 双击亮屏: " + doubleTap
                    + " · 注视不息屏: " + attention;
            } catch (e) {
                root.statusText = "状态解析失败";
            }
        });
    }

    function applyKeyboard() {
        if (!root.ready)
            return;
        const allowed = ["always", "color_pulse", "breathe"];
        const mode = allowed.indexOf(kbdMode.value) !== -1 ? kbdMode.value : "color_pulse";
        runCtl("keyboard", ["apply", kbdColor.value.toString(), mode, kbdEnabled.value ? "1" : "0", kbdSpeed.value]);
    }

    function applyRing() {
        if (!root.ready)
            return;
        const brightness = ringEnabled.value ? ringBrightness.value : 0;
        runCtl("ring", ["apply", ringColor.value.toString(), ringEffect.value, String(brightness)]);
    }

    function applyTorch() {
        if (!root.ready)
            return;
        if (torchEnabled.value)
            runCtl("torch", ["level", torchLevel.value]);
        else
            runCtl("torch", ["set", "0"]);
    }

    function applyAttention() {
        if (!root.ready)
            return;
        runCtl("attention", ["apply", attentionEnabled.value ? "1" : "0"]);
    }

    function applyDoubleTap() {
        if (!root.ready)
            return;
        runCtl("double-tap", ["apply", doubleTapEnabled.value ? "1" : "0"]);
    }

    Timer {
        id: initTimer
        interval: 250
        repeat: false
        onTriggered: {
            if (["always", "color_pulse", "breathe"].indexOf(kbdMode.value) === -1)
                kbdMode.value = "color_pulse";
            root.ready = true;
            root.refreshStatus();
            root.applyKeyboard();
            root.applyRing();
            root.applyTorch();
            root.applyAttention();
            root.applyDoubleTap();
        }
    }

    Component.onCompleted: {
        initTimer.start();
    }

    StyledText {
        width: parent.width
        text: "联想附加功能"
        font.pixelSize: Theme.fontSizeLarge
        font.weight: Font.Bold
        color: Theme.surfaceText
    }

    StyledText {
        width: parent.width
        text: "控制 Lenovo Y900 的键盘彩灯、背部灯环、后置闪光灯,以及注视不息屏与双击亮屏等附加硬件功能。"
        font.pixelSize: Theme.fontSizeSmall
        color: Theme.surfaceVariantText
        wrapMode: Text.WordWrap
    }

    StyledText {
        width: parent.width
        text: root.statusText
        font.pixelSize: Theme.fontSizeSmall
        color: Theme.surfaceVariantText
        wrapMode: Text.WordWrap
        visible: text !== ""
    }

    StyledText {
        width: parent.width
        text: root.lastError
        font.pixelSize: Theme.fontSizeSmall
        color: Theme.error
        wrapMode: Text.WordWrap
        visible: text !== ""
    }

    // ------------------------- 键盘彩灯 -------------------------
    StyledText {
        width: parent.width
        text: "键盘彩灯"
        font.pixelSize: Theme.fontSizeMedium
        font.weight: Font.Bold
        color: Theme.surfaceText
    }

    ToggleSetting {
        id: kbdEnabled
        settingKey: "keyboardEnabled"
        label: "启用键盘彩灯"
        description: "关闭时发送键盘背光关闭命令;仅原装磁吸键盘可用。"
        defaultValue: true
    }

    ColorSetting {
        id: kbdColor
        settingKey: "keyboardColor"
        label: "键盘颜色"
        description: "原厂 MCU 支持的颜色;白色为默认。"
        defaultValue: "#ffffff"
    }

    SelectionSetting {
        id: kbdMode
        settingKey: "keyboardMode"
        label: "键盘灯效"
        description: "对应原厂 Zui 键盘服务的 RGB 模式:常亮、彩色律动(color_pulse)或白色呼吸。"
        defaultValue: "always"
        options: [
            { label: "常亮", value: "always" },
            { label: "彩色律动", value: "color_pulse" },
            { label: "白色呼吸", value: "breathe" }
        ]
    }

    SelectionSetting {
        id: kbdSpeed
        settingKey: "keyboardSpeed"
        label: "灯效速度"
        description: "原厂 dynamic effect period:2/4/7。"
        defaultValue: "medium"
        options: [
            { label: "慢", value: "slow" },
            { label: "中", value: "medium" },
            { label: "快", value: "fast" }
        ]
    }

    // ------------------------- 背部灯环 -------------------------
    StyledText {
        width: parent.width
        text: "背部灯环"
        font.pixelSize: Theme.fontSizeMedium
        font.weight: Font.Bold
        color: Theme.surfaceText
    }

    ToggleSetting {
        id: ringEnabled
        settingKey: "ringEnabled"
        label: "启用背部灯环"
        description: "AW22127 灯环总开关;关闭后自定义灯效与充电/通知自动化都会停止。"
        defaultValue: false
    }

    ColorSetting {
        id: ringColor
        settingKey: "ringColor"
        label: "灯环颜色"
        description: "常亮时的颜色;旋转/循环效果以其生成三色序列。"
        defaultValue: "#00ffcc"
    }

    SelectionSetting {
        id: ringEffect
        settingKey: "ringEffect"
        label: "灯环效果"
        description: "常亮、旋转或循环。"
        defaultValue: "steady"
        options: [
            { label: "常亮", value: "steady" },
            { label: "旋转", value: "rotation" },
            { label: "循环", value: "cycle" }
        ]
    }

    SliderSetting {
        id: ringBrightness
        settingKey: "ringBrightness"
        label: "灯环亮度"
        description: "AW22127 亮度 0-255。"
        defaultValue: 180
        minimum: 0
        maximum: 255
    }

    // ------------------------- 灯环自动化 -------------------------
    StyledText {
        width: parent.width
        text: "灯环自动化"
        font.pixelSize: Theme.fontSizeMedium
        font.weight: Font.Bold
        color: Theme.surfaceText
    }

    ToggleSetting {
        id: ringChargingEnabled
        settingKey: "ringChargingEnabled"
        label: "充电时按电量显示颜色"
        description: "插电充电时覆盖自定义灯效:低于20%红、20-49%橙、50-79%蓝、80%以上绿,慢速呼吸。"
        defaultValue: true
    }

    ToggleSetting {
        id: ringNotificationEnabled
        settingKey: "ringNotificationEnabled"
        label: "通知到达时闪灯提示"
        description: "新通知到达时用对应类别颜色快速旋转 6 秒:来电红色、微信绿色、QQ 青蓝、Telegram 蓝色、短信绿色、其他暖白。"
        defaultValue: true
    }

    ToggleSetting {
        id: ringNotifyIgnoreDnd
        settingKey: "ringNotifyIgnoreDnd"
        label: "勿扰模式下也闪灯"
        description: "默认遵循 Dux 勿扰模式;开启后即使勿扰开启,通知到达仍会点亮灯环提示。"
        defaultValue: false
    }

    // ------------------------- 后置闪光灯 -------------------------
    StyledText {
        width: parent.width
        text: "后置闪光灯"
        font.pixelSize: Theme.fontSizeMedium
        font.weight: Font.Bold
        color: Theme.surfaceText
    }

    ToggleSetting {
        id: torchEnabled
        settingKey: "torchEnabled"
        label: "启用手电筒"
        description: "PM8550 后置补光灯(常亮模式);关闭后立即写入亮度 0。"
        defaultValue: false
    }

    SelectionSetting {
        id: torchLevel
        settingKey: "torchLevel"
        label: "手电筒亮度档位"
        description: "原厂后置主摄 torchStrengthMaxLevel=5(默认 5),按 5 档线性映射到 500 mA 总电流。"
        defaultValue: "5"
        options: [
            { label: "1 档 (20%,约 100 mA)", value: "1" },
            { label: "2 档 (40%,约 200 mA)", value: "2" },
            { label: "3 档 (60%,约 300 mA)", value: "3" },
            { label: "4 档 (80%,约 400 mA)", value: "4" },
            { label: "5 档 (100%,约 500 mA)", value: "5" }
        ]
    }

    // ------------------------- 注视不息屏 -------------------------
    StyledText {
        width: parent.width
        text: "注视不息屏"
        font.pixelSize: Theme.fontSizeMedium
        font.weight: Font.Bold
        color: Theme.surfaceText
    }

    ToggleSetting {
        id: attentionEnabled
        settingKey: "attentionEnabled"
        label: "启用注视不息屏"
        description: "解锁且亮屏时周期性用前摄 YuNet 人脸检测判断用户在屏前并抑制息屏;离开、锁屏、面板熄灭或相机被占用时自动释放。Linux 没有原厂 AON 眼动接口,这是前摄人脸近似实现。"
        defaultValue: false
    }

    // ------------------------- 双击亮屏 -------------------------
    StyledText {
        width: parent.width
        text: "双击亮屏"
        font.pixelSize: Theme.fontSizeMedium
        font.weight: Font.Bold
        color: Theme.surfaceText
    }

    ToggleSetting {
        id: doubleTapEnabled
        settingKey: "doubleTapEnabled"
        label: "启用双击亮屏"
        description: "锁屏/面板关闭后驱动保持触控扫描并识别约600ms内两次点击,检测到双击后发送唤醒键唤醒屏幕。软件检测会增加息屏扫描功耗,默认开启。"
        defaultValue: true
    }

    Connections {
        target: attentionEnabled
        function onValueChanged() { if (root.ready) root.applyAttention(); }
    }
    Connections {
        target: doubleTapEnabled
        function onValueChanged() { if (root.ready) root.applyDoubleTap(); }
    }
    Connections {
        target: kbdEnabled
        function onValueChanged() { if (root.ready) root.applyKeyboard(); }
    }
    Connections {
        target: kbdColor
        function onValueChanged() { if (root.ready) root.applyKeyboard(); }
    }
    Connections {
        target: kbdMode
        function onValueChanged() { if (root.ready) root.applyKeyboard(); }
    }
    Connections {
        target: kbdSpeed
        function onValueChanged() { if (root.ready) root.applyKeyboard(); }
    }
    Connections {
        target: ringEnabled
        function onValueChanged() { if (root.ready) root.applyRing(); }
    }
    Connections {
        target: ringColor
        function onValueChanged() { if (root.ready) root.applyRing(); }
    }
    Connections {
        target: ringEffect
        function onValueChanged() { if (root.ready) root.applyRing(); }
    }
    Connections {
        target: ringBrightness
        function onValueChanged() { if (root.ready) root.applyRing(); }
    }
    Connections {
        target: torchEnabled
        function onValueChanged() { if (root.ready) root.applyTorch(); }
    }
    Connections {
        target: torchLevel
        function onValueChanged() { if (root.ready) root.applyTorch(); }
    }

    // 后续 Lenovo 附加功能扩展区:在此继续追加 Setting 组件与 helper 子命令。
}
