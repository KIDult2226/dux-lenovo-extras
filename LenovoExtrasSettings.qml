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
    property string attentionStatusText: ""
    property string cameraStatusText: ""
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

    function cameraSummary(camera) {
        if (!camera || !camera.available)
            return "系统相机 broker 不可用";
        if (!camera.enabled)
            return "系统前置美颜已关闭";
        return "系统前置美颜已开启 · 磨皮 " + String(camera.smooth !== undefined ? camera.smooth : camera.level || 0)
            + " / 美白 " + String(camera.whiten !== undefined ? camera.whiten : 0)
            + " / 红润 " + String(camera.rosy !== undefined ? camera.rosy : 0)
            + " / 大眼 " + String(camera.eye_size || 0)
            + " / 瘦脸 " + String(camera.face_width || 0)
            + " / 发际线 " + String(camera.hairline || 0)
            + " / 去油光 " + String(camera.matte || 0);
    }

    function attentionSummary(att) {
        if (!att || !att.available)
            return "不可用";
        if (!att.active)
            return "已关闭";
        const st = String(att.state || "");
        if (st === "streaming") {
            if (att.inhibitor_held || att.gaze_detected)
                return "注视中 · 已抑制息屏";
            if (att.powered)
                return "已上电 · 等待注视";
            return "运行中";
        }
        if (st === "waiting")
            return "待机 · 已下电";
        if (st === "starting")
            return "启动中";
        if (st === "error")
            return "异常";
        return "运行中";
    }

    function attentionDetail(att) {
        if (!att || !att.available)
            return "原厂 AON 注视不息屏不可用（未安装服务或内核模块）";
        if (!att.active)
            return "已关闭 · AON 相机未上电";
        const st = String(att.state || "");
        const timeout = Number(att.release_timeout_s || 3);
        const timeoutText = "移开视线 " + timeout + " 秒后释放";
        if (st === "streaming") {
            if (att.inhibitor_held)
                return "原厂 AON 注视中 · 已抑制息屏 · " + timeoutText;
            if (att.powered)
                return "原厂 AON 已上电 · 等待有效注视 · " + timeoutText;
            return "原厂 AON 运行中 · " + timeoutText;
        }
        if (st === "waiting")
            return "已启用 · 待机（锁屏/面板熄灭） · AON 已下电";
        if (st === "error")
            return "服务异常：" + (att.last_error || "未知错误");
        if (st === "starting")
            return "原厂 AON 启动中";
        return "原厂 AON 运行中";
    }

    function refreshStatus() {
        runCtl("status", [], function(out, code) {
            if (code !== 0) {
                root.statusText = "未检测到 Lenovo 控制节点";
                root.attentionStatusText = "原厂 AON 注视不息屏不可用";
                root.cameraStatusText = "系统相机 broker 不可用";
                return;
            }
            try {
                const state = JSON.parse(out);
                const keyboard = state.keyboard && state.keyboard.available ? "已连接" : "未连接";
                const ring = state.ring && state.ring.available ? "已连接" : "未连接";
                const torch = state.torch && state.torch.available ? "已连接" : "未连接";
                const doubleTap = state.double_tap && state.double_tap.available
                    ? (state.double_tap.enabled ? "已开启" : "已关闭") : "不可用";
                const att = state.attention || {};
                root.attentionStatusText = root.attentionDetail(att);
                const cam = state.camera || {};
                root.cameraStatusText = root.cameraSummary(cam);
                root.statusText = "键盘彩灯: " + keyboard + " · 背部灯环: " + ring
                    + " · 后置闪光灯: " + torch + " · 双击亮屏: " + doubleTap
                    + " · 注视不息屏: " + root.attentionSummary(att);
            } catch (e) {
                root.statusText = "状态解析失败";
                root.attentionStatusText = "";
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

    function applyCamera() {
        if (!root.ready)
            return;
        runCtl("camera", ["apply", cameraBeautyEnabled.value ? "1" : "0",
            String(cameraBeautySmooth.value), String(cameraBeautyWhiten.value),
            String(cameraBeautyRosy.value), String(cameraBeautyEyeSize.value),
            String(cameraBeautyFaceWidth.value), String(cameraBeautyHairline.value),
            String(cameraBeautyMatte.value)], function() {
            if (root.ready)
                root.refreshStatus();
        });
    }

    function applyAttention() {
        if (!root.ready)
            return;
        runCtl("attention", ["apply", attentionEnabled.value ? "1" : "0", String(attentionTimeout.value)], function() {
            if (root.ready)
                root.refreshStatus();
        });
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
            root.applyCamera();
        }
    }

    Timer {
        id: statusTimer
        interval: 2000
        repeat: true
        running: root.visible
        onTriggered: root.refreshStatus()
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
        text: "控制 Lenovo Y900 的键盘彩灯、背部灯环、后置闪光灯,以及原厂 AON 注视不息屏与双击亮屏等附加硬件功能。"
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

    // ------------------------- 摄像头系统前摄美颜 -------------------------
    StyledText {
        width: parent.width
        text: "摄像头（系统级）"
        font.pixelSize: Theme.fontSizeMedium
        font.weight: Font.Bold
        color: Theme.surfaceText
    }

    ToggleSetting {
        id: cameraBeautyEnabled
        settingKey: "cameraBeautyEnabled"
        label: "启用系统前置美颜"
        description: "所有应用通过系统相机宿主调用前置摄像头时统一应用固定美颜算法;由 y900-camera-broker 在系统层执行。Dux 相机可在应用内自行覆盖参数。"
        defaultValue: true
    }

    SliderSetting {
        id: cameraBeautySmooth
        settingKey: "cameraBeautySmooth"
        label: "美颜 · 磨皮"
        description: "0-100;默认 45。由 y900-camera-broker 对所有非 Dux 应用的前置摄像头画面执行;Dux 相机可在应用内自行覆盖参数。"
        defaultValue: 45
        minimum: 0
        maximum: 100
    }

    SliderSetting {
        id: cameraBeautyWhiten
        settingKey: "cameraBeautyWhiten"
        label: "美颜 · 美白"
        description: "0-100;默认 30。"
        defaultValue: 30
        minimum: 0
        maximum: 100
    }

    SliderSetting {
        id: cameraBeautyRosy
        settingKey: "cameraBeautyRosy"
        label: "美颜 · 红润"
        description: "0-100;默认 25。"
        defaultValue: 25
        minimum: 0
        maximum: 100
    }
    SliderSetting {
        id: cameraBeautyEyeSize
        settingKey: "cameraBeautyEyeSize"
        label: "美颜 · 大眼"
        description: "0-100;默认关闭。系统前置链路在识别到人脸时放大双眼(原厂 SDK 缺少人脸插件时由内置几何实现);无脸时保持原图。"
        defaultValue: 0
        minimum: 0
        maximum: 100
    }

    SliderSetting {
        id: cameraBeautyFaceWidth
        settingKey: "cameraBeautyFaceWidth"
        label: "美颜 · 瘦脸"
        description: "0-100;默认关闭。瘦脸/收窄颊部，仅在识别到人脸时生效。"
        defaultValue: 0
        minimum: 0
        maximum: 100
    }

    SliderSetting {
        id: cameraBeautyHairline
        settingKey: "cameraBeautyHairline"
        label: "美颜 · 发际线"
        description: "0-100;默认关闭。调整发际线/额头高度，仅在识别到人脸时生效。"
        defaultValue: 0
        minimum: 0
        maximum: 100
    }

    SliderSetting {
        id: cameraBeautyMatte
        settingKey: "cameraBeautyMatte"
        label: "美颜 · 去油光"
        description: "0-100;默认关闭。抑制面部皮肤高光油光，不依赖人脸检测。"
        defaultValue: 0
        minimum: 0
        maximum: 100
    }

    StyledText {
        width: parent.width
        text: root.cameraStatusText
        font.pixelSize: Theme.fontSizeSmall
        color: Theme.surfaceVariantText
        wrapMode: Text.WordWrap
        visible: text !== ""
    }

    // ------------------------- 原厂 AON 注视不息屏 -------------------------
    StyledText {
        width: parent.width
        text: "原厂 AON 注视不息屏"
        font.pixelSize: Theme.fontSizeMedium
        font.weight: Font.Bold
        color: Theme.surfaceText
    }

    ToggleSetting {
        id: attentionEnabled
        settingKey: "attentionEnabled"
        label: "启用原厂 AON 注视不息屏"
        description: "使用平板原厂 OG0VE AON 眼动摄像头与 QSH/Tobii 注视管线,仅在解锁且亮屏时按需上电并抑制息屏;锁屏、面板熄灭、关闭本开关或移开视线后自动释放并下电,不再轮询前摄。"
        defaultValue: false
    }

    SelectionSetting {
        id: attentionTimeout
        settingKey: "attentionTimeout"
        label: "移开视线后释放延迟"
        description: "连续该时长未收到有效注视事件后释放防息屏 inhibitor;默认 3 秒。"
        defaultValue: "3"
        options: [
            { label: "1 秒 · 灵敏", value: "1" },
            { label: "2 秒", value: "2" },
            { label: "3 秒 · 默认", value: "3" },
            { label: "5 秒", value: "5" },
            { label: "10 秒 · 宽松", value: "10" }
        ]
    }

    StyledText {
        width: parent.width
        text: root.attentionStatusText
        font.pixelSize: Theme.fontSizeSmall
        color: Theme.surfaceVariantText
        wrapMode: Text.WordWrap
        visible: text !== ""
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
        description: "锁屏/显示关闭后触摸控制器进入 NVT 手势模式,检测到双击时发送唤醒键;需要带双击手势支持的 loom10 内核。"
        defaultValue: true
    }

    Connections {
        target: cameraBeautyEnabled
        function onValueChanged() { if (root.ready) root.applyCamera(); }
    }
    Connections {
        target: cameraBeautySmooth
        function onValueChanged() { if (root.ready) root.applyCamera(); }
    }
    Connections {
        target: cameraBeautyWhiten
        function onValueChanged() { if (root.ready) root.applyCamera(); }
    }
    Connections {
        target: cameraBeautyRosy
        function onValueChanged() { if (root.ready) root.applyCamera(); }
    }
    Connections {
        target: cameraBeautyEyeSize
        function onValueChanged() { if (root.ready) root.applyCamera(); }
    }
    Connections {
        target: cameraBeautyFaceWidth
        function onValueChanged() { if (root.ready) root.applyCamera(); }
    }
    Connections {
        target: cameraBeautyHairline
        function onValueChanged() { if (root.ready) root.applyCamera(); }
    }
    Connections {
        target: cameraBeautyMatte
        function onValueChanged() { if (root.ready) root.applyCamera(); }
    }
    Connections {
        target: attentionEnabled
        function onValueChanged() { if (root.ready) root.applyAttention(); }
    }
    Connections {
        target: attentionTimeout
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
