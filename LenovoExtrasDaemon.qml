pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import qs.Common
import qs.Modules.Plugins
import qs.Services

// Background automation for the AW22127 rear ring and feature-service sync.
// It mirrors the stock Lenovo behavior for charging/notifications, and mirrors
// the "联想附加功能" page settings for original AON attention and double-tap.
PluginComponent {
    id: root

    property var popoutService: null
    readonly property string ctlPath: "/usr/local/bin/lenovo-extras-ctl"

    property bool chargingEnabled: true
    property bool notifyEnabled: true
    property bool notifyIgnoreDnd: false
    property bool baseRingEnabled: false
    property string baseRingColor: "#00ffcc"
    property string baseRingEffect: "steady"
    property int baseRingBrightness: 180
    property bool attentionEnabled: false
    property string attentionTimeout: "3"
    property bool cameraBeautyEnabled: true
    property int cameraBeautySmooth: 45
    property int cameraBeautyWhiten: 30
    property int cameraBeautyRosy: 25
    property int cameraBeautyEyeSize: 0
    property int cameraBeautyFaceWidth: 0
    property int cameraBeautyHairline: 0
    property int cameraBeautyMatte: 0
    property string appliedCameraKey: ""
    property bool doubleTapEnabled: true
    property string appliedFeaturesKey: ""

    property bool notificationsSeeded: false
    property var seenWrappers: []
    property double notifyUntil: 0
    property string notifyColor: "#ff2020"
    property string notifyKind: ""
    property string appliedKey: ""

    function loadSetting(key, fallback) {
        if (!pluginService || !pluginId)
            return fallback;
        try {
            const v = pluginService.loadPluginData(pluginId, key, fallback);
            return (v === undefined || v === null) ? fallback : v;
        } catch (e) {
            return fallback;
        }
    }

    function refreshSettings() {
        chargingEnabled = !!loadSetting("ringChargingEnabled", true);
        notifyEnabled = !!loadSetting("ringNotificationEnabled", true);
        notifyIgnoreDnd = !!loadSetting("ringNotifyIgnoreDnd", true);
        baseRingEnabled = !!loadSetting("ringEnabled", false);
        baseRingColor = String(loadSetting("ringColor", "#00ffcc"));
        baseRingEffect = String(loadSetting("ringEffect", "steady"));
        const rawBrightness = Number(loadSetting("ringBrightness", 180));
        baseRingBrightness = isNaN(rawBrightness) ? 180 : Math.max(0, Math.min(255, Math.round(rawBrightness)));
        attentionEnabled = !!loadSetting("attentionEnabled", false);
        attentionTimeout = String(loadSetting("attentionTimeout", "3"));
        cameraBeautyEnabled = !!loadSetting("cameraBeautyEnabled", true);
        const rawLegacyLevel = Number(loadSetting("cameraBeautyLevel", 45));
        const legacyLevel = isNaN(rawLegacyLevel) ? 45 : Math.max(0, Math.min(100, Math.round(rawLegacyLevel)));
        const readPercent = function(key, fallback) {
            const raw = Number(loadSetting(key, -1));
            return (isNaN(raw) || raw < 0) ? Math.max(0, Math.min(100, Math.round(fallback)))
                : Math.max(0, Math.min(100, Math.round(raw)));
        };
        cameraBeautySmooth = readPercent("cameraBeautySmooth", legacyLevel);
        cameraBeautyWhiten = readPercent("cameraBeautyWhiten", legacyLevel * 2 / 3);
        cameraBeautyRosy = readPercent("cameraBeautyRosy", legacyLevel * 0.55);
        cameraBeautyEyeSize = readPercent("cameraBeautyEyeSize", 0);
        cameraBeautyFaceWidth = readPercent("cameraBeautyFaceWidth", 0);
        cameraBeautyHairline = readPercent("cameraBeautyHairline", 0);
        cameraBeautyMatte = readPercent("cameraBeautyMatte", 0);
        doubleTapEnabled = !!loadSetting("doubleTapEnabled", true);
    }

    function applyFeatureSettings() {
        if (!pluginService || !pluginId)
            return;
        const key = (attentionEnabled ? "1" : "0") + "|" + attentionTimeout + "|" + (doubleTapEnabled ? "1" : "0");
        if (key === appliedFeaturesKey)
            return;
        appliedFeaturesKey = key;
        Quickshell.execDetached([ctlPath, "attention", "apply", attentionEnabled ? "1" : "0", attentionTimeout]);
        Quickshell.execDetached([ctlPath, "double-tap", "apply", doubleTapEnabled ? "1" : "0"]);
        const cameraKey = [cameraBeautyEnabled ? "1" : "0",
            cameraBeautySmooth, cameraBeautyWhiten, cameraBeautyRosy,
            cameraBeautyEyeSize, cameraBeautyFaceWidth, cameraBeautyHairline, cameraBeautyMatte].join("|");
        if (cameraKey !== appliedCameraKey) {
            appliedCameraKey = cameraKey;
            Quickshell.execDetached([
                ctlPath, "camera", "apply", cameraBeautyEnabled ? "1" : "0",
                String(cameraBeautySmooth), String(cameraBeautyWhiten), String(cameraBeautyRosy),
                String(cameraBeautyEyeSize), String(cameraBeautyFaceWidth),
                String(cameraBeautyHairline), String(cameraBeautyMatte)
            ]);
        }
    }

    function runPattern(effect, ms, brightness, colors) {
        const args = ["ring", "pattern", effect, String(ms), String(brightness)];
        for (let i = 0; i < colors.length; i++)
            args.push(colors[i]);
        Quickshell.execDetached([ctlPath].concat(args));
    }

    function setDesired(key, effect, ms, brightness, colors) {
        if (key === appliedKey)
            return;
        appliedKey = key;
        runPattern(effect, ms, brightness, colors);
    }

    function applyBaseRing() {
        const allowed = ["steady", "rotation", "cycle"];
        const effect = allowed.indexOf(baseRingEffect) !== -1 ? baseRingEffect : "steady";
        const brightness = baseRingEnabled ? baseRingBrightness : 0;
        const color = baseRingColor || "#00ffcc";
        const key = "base:" + color + ":" + effect + ":" + brightness;
        if (key === appliedKey)
            return;
        appliedKey = key;
        // Delegate to ring apply so rotation/cycle use the same generated
        // three-colour palette as the settings page.
        Quickshell.execDetached([ctlPath, "ring", "apply", color, effect, String(brightness)]);
    }

    function chargeColor(level) {
        if (level < 20)
            return "#ff2020";
        if (level < 50)
            return "#ff8000";
        if (level < 80)
            return "#00c8ff";
        return "#20ff60";
    }

    function applyCharging() {
        const rawLevel = Number(BatteryService.batteryLevel);
        const level = isNaN(rawLevel) ? 0 : rawLevel;
        const color = chargeColor(level);
        const brightness = level >= 80 ? 150 : 180;
        // Slow colour/dark cycle makes charging visibly alive while keeping the
        // battery-level colour dominant.
        setDesired("charge:" + color + ":" + brightness,
                   "cycle", 320, brightness, [color, "000000"]);
    }

    function notificationColor(w) {
        const text = String((w.appName || "") + " " + (w.desktopEntry || "") + " " + (w.summary || "")).toLowerCase();
        if (Number(w.urgency || 0) >= 2 || /来电|电话|call|dialer|phone/.test(text))
            return "#ff2020";
        if (text.indexOf("wechat") !== -1 || text.indexOf("微信") !== -1)
            return "#20ff60";
        if (text.indexOf("telegram") !== -1)
            return "#4090ff";
        if (text.indexOf("qq") !== -1 || text.indexOf("tim") !== -1)
            return "#30c8ff";
        if (/短信|信息|sms|message/.test(text))
            return "#80ff80";
        return "#ffd080";
    }

    function wasSeen(w) {
        for (let i = 0; i < seenWrappers.length; i++)
            if (seenWrappers[i] === w)
                return true;
        return false;
    }

    function checkNotifications() {
        const list = NotificationService.allWrappers;
        if (!notificationsSeeded) {
            const seed = [];
            if (list) {
                for (let i = 0; i < list.length; i++)
                    if (list[i])
                        seed.push(list[i]);
            }
            seenWrappers = seed;
            notificationsSeeded = true;
            return;
        }
        if (!list || list.length === 0)
            return;
        let newest = null;
        for (let i = 0; i < list.length; i++) {
            const w = list[i];
            if (!w || wasSeen(w))
                continue;
            seenWrappers.push(w);
            newest = w;
        }
        if (seenWrappers.length > 128)
            seenWrappers = seenWrappers.slice(-64);
        if (!newest || !notifyEnabled || !baseRingEnabled)
            return;
        if (!notifyIgnoreDnd && typeof SessionData !== "undefined" && SessionData.doNotDisturb)
            return;
        notifyColor = notificationColor(newest);
        notifyKind = String(newest.appName || "");
        notifyUntil = Date.now() + 6000;
    }

    function tick() {
        refreshSettings();
        applyFeatureSettings();
        const now = Date.now();
        checkNotifications();
        if (!baseRingEnabled) {
            // "背部灯环" is the master switch for both manual and automatic ring output.
            notifyUntil = 0;
            notifyColor = "";
            notifyKind = "";
            applyBaseRing();
            return;
        }
        if (notifyUntil > 0 && now < notifyUntil) {
            // Rapid chase with a dark gap works as a clear "flash" using the
            // AW22127 rotation engine.
            setDesired("notify:" + notifyColor,
                       "rotation", 120, 255, [notifyColor, "000000"]);
            return;
        }
        if (notifyUntil > 0 && now >= notifyUntil) {
            notifyUntil = 0;
            notifyColor = "";
            notifyKind = "";
        }
        if (chargingEnabled && BatteryService.hasBatteryReading && BatteryService.isCharging) {
            applyCharging();
            return;
        }
        // Idle: restore the user's own ring settings. setDesired de-dupes so
        // this is cheap when the settings have not changed.
        applyBaseRing();
    }

    Timer {
        interval: 500
        running: true
        repeat: true
        onTriggered: root.tick()
    }

    Component.onCompleted: {
        // Give Dux's NotificationService and BatteryService a moment to seed.
        seedTimer.start();
    }

    Timer {
        id: seedTimer
        interval: 900
        repeat: false
        onTriggered: root.checkNotifications()
    }
}
