> [!IMPORTANT]
> **Y900 / 8E (SM8750) project features** — maintained by [KIDult2226](https://github.com/KIDult2226) · part of the [Y900 / TB522FU Linux porting hub](https://github.com/KIDult2226/y900-porting).
>
> **通用 / Universal**
> - Dux plugin/settings/control-center integration. The former core patches (`toggle-on-tap`, `tap-to-sleep`/`panelBlanked`, `portrait-clock`, `pinyin-sort`) are now integrated in [DankMaterialShell `main`](https://github.com/KIDult2226/DankMaterialShell) (`bacd849ab4`); the `.patch` files here are kept only for older DMS 2.1 references and no longer apply to 2.2+.
> - Local helper/udev/service packaging and validation scripts in this repository; useful as a starting template for other Lenovo/Dux plugin work.
>
> **Y900 / 8E (SM8750) 专用 / specific**
> - Lenovo Y900 hardware controls: magnetic keyboard RGB/effects/speed; Awinic AW22127 rear ring colours/effects/brightness with charge-level and notification automations; PM8550 5-step flashlight tile; stock AON camera gaze keep-awake (switch, release delay, live status); double-tap wake/sleep; system-camera front beauty settings.
> - Requires the Y900 kernel/DTS interfaces (`lenovo-yoga-keyboard`, `leds-aw22127`, PM8550 flash, `nt36536` double-tap, `tb522fu_aon_cam`) plus `python3-dbus` / `hexagonrpcd`; helper `lenovo-extras-ctl`, udev rules and `tb522fu-gaze-awake.service`.
>
> **Branch**: `main` (`4d91541`) · **Distribution**: plugin directory + `install.sh`/local helper files; no GitHub release.

---

# 联想附加功能 (Dux plugin)

Lenovo Y900 (TB522FU / SM8750) 的独立 Dux 插件、设置页与 Control Center 快控。

## 控制项

- **键盘彩灯**: 原装磁吸键盘 UART MCU;颜色(RGB)、原厂灯效(常亮 `always` / 彩色律动 `color_pulse` / 白色呼吸 `breathe`)、速度(慢/中/快)、开关。由 `lenovoKbdLight` 快控瓦片提供单点开关和长按灯效菜单。
- **背部灯环**: Awinic AW22127 (i2c8 0x6a);颜色、常亮/旋转/循环效果、亮度 0-255。由 `lenovoRingLight` 快控瓦片提供总开关和长按灯效菜单。
  - 自动化:`充电时按电量显示颜色`(低于20%红、20-49%橙、50-79%蓝、80%以上绿,慢速呼吸);`通知到达时闪灯提示`(来电红、微信绿、QQ 青蓝、Telegram 蓝、短信绿、其他暖白,6 秒快速旋转);默认在勿扰模式下也闪灯,可在设置页关闭"勿扰模式下也闪灯"以遵循 Dux 勿扰。
- **系统前置摄像头美颜**: 在插件设置页独立调节启用、磨皮、美白、红润 0-100（默认 45/30/25）；`LenovoExtrasDaemon.qml` 持久化设置并调用 `lenovo-extras-ctl camera apply <0|1> <smooth> <whiten> <rosy>`，经 D-Bus `org.y900.Camera1.SetBeauty/GetBeauty` 下发给 `y900-camera-broker`。所有非 Dux 应用通过系统相机宿主调用前摄（DroidLoom、WeMeet、v4l2、PipeWire）统一应用原厂 Meishe Beauty；Dux 相机仍可在应用内自行覆盖参数。兼容旧的单级别设置（首次迁移按旧 level 缩放美白/红润）。
- **后置闪光灯**: PM8550 4 通道闪光灯(源 1+4);Control Center 手电筒瓦片,单点开关、长按选择原厂 5 档亮度(`torchStrengthMaxLevel=5`,20%-100%,对应约 100-500 mA)。
- **注视不息屏(原厂 AON)**: 解锁且亮屏时按需打开 `/dev/tb522fu-aon-cam`,由 `tb522fu-gaze-awake` 通过 SSC `camera_handshake`/`camera_gaze` 订阅原厂 OG0VE AON 眼动事件,有效注视时通过 DMS `org.freedesktop.ScreenSaver` 独立 inhibitor 抑制息屏;锁屏、面板熄灭、关闭开关或移开视线超过设定延迟(默认 3 秒,可在设置页选 1/2/3/5/10 秒)后释放 inhibitor 并关闭设备下电。不再探测前摄。设置页显示实时状态,默认关闭。
- **双击亮屏**：熄屏后由 NT36536 固件识别双击，经 `KEY_WAKEUP` 点亮屏幕，不解锁。开关控制的是亮屏手势，不是桌面双击锁屏。
- **双击熄屏**：在桌面或锁屏空白处双击，等锁屏生效后画面向落点收拢并熄屏。开启“减少动效”后跳过渐隐。需要下方的 Dux 补丁和电源策略。

设置页入口: Dux Settings -> Plugins -> `联想附加功能`(`plugin id: lenovoExtras`)。后续 Lenovo 硬件补充直接在 `LenovoExtrasSettings.qml` 的新增分区与 `lenovo-extras-ctl` 的新子命令中扩展。

## 组成

- `plugin.json`: 主插件清单(设置页 + daemon + 手电筒快控瓦片)。
- `LenovoExtrasDaemon.qml`: 灯环自动化与功能开关同步 daemon(充电电量颜色、通知闪灯、注视不息屏/双击亮屏服务启停与超时参数)。
- `LenovoExtrasSettings.qml`: `PluginSettings` 设置页,使用 Dux 的 `ToggleSetting` / `ColorSetting` / `SelectionSetting` / `SliderSetting`;包含原厂 AON 注视不息屏开关、释放延迟选择与实时状态。
- `LenovoExtrasWidget.qml`: 手电筒 Control Center 瓦片。
- `companions/lenovoKbdLight/`: 键盘彩灯 Control Center 瓦片(独立插件 id,设置仍归主插件)。
- `companions/lenovoRingLight/`: 背部灯环 Control Center 瓦片(独立插件 id,设置仍归主插件)。
- `lenovo-extras-ctl`: Python sysfs/systemd 控制脚本,安装到 `/usr/local/bin/lenovo-extras-ctl`;`attention` 子命令管理原厂 AON 注视服务、释放延迟和状态查询。
- `tb522fu-gaze-awake`: 原厂 QSH AON 注视不息屏 daemon;`tb522fu-gaze-awake.service` 为对应 user unit。仅在解锁+亮屏时打开功率设备,停止/锁屏/关屏时关闭并释放 AP 相机时钟与 TITAN GDSC。
- `70-lenovo-extras.rules`: udev 权限规则,把 Lenovo LED/serdev、AW22127 灯环、PM8550 闪光灯和触控 `double_tap` 节点交给 `wheel` 组读写。
- `70-tb522fu-aon-cam.rules`: udev 权限规则,把 `/dev/tb522fu-aon-cam` 设为 `root:video 0660`,供 daemon 按需上电。
- `dux-core-toggle-on-tap.patch`（历史 2.1）：插件瓦片"单点整块切换 + 长按展开菜单"(`ccWidgetToggleOnTap`) 已并入 DMS `main` (`8d51cafa4`)。
- `dux-core-tap-to-sleep.patch` 和 [power/](power/README.md)：Dux 桌面及锁屏手势、侧键、合盖和登录页显示控制。`panelBlanked`/双击熄屏/`IdleService` 电源路由已并入 DMS `main` (`bacd849ab4`)；`power/` 仍由本仓库维护。`install.sh` 只安装插件及其助手，不会替换 Dux、niri 或电源策略。
- `dux-core-portrait-clock.patch`（历史 2.1）：竖屏锁屏时钟避让已并入 DMS `main` (`bacd849ab4`)。
- `dux-core-pinyin-sort.patch`（历史 2.1）：应用抽屉中文拼音排序已并入 DMS `main` (`4919d410c`)。

## 安装

需要内核已包含:
- `drivers/input/misc/lenovo-yoga-keyboard.c` 的 `rgb`/`mode`/`speed` 属性与完整原厂 RGB 效果帧
- `drivers/leds/rgb/leds-aw22127.c` (`CONFIG_LEDS_AW22127=m`)
- `drivers/leds/flash/leds-qcom-flash.c` 的 PM8550 switch enable 支持及 DTS 节点
- `drivers/input/touchscreen/nt36536` 的 `double_tap` sysfs 开关及 DTS `novatek,double-tap-wake`
- 内核 AON 相机模块 `tb522fu_aon_cam`(源码在 Y900 内核树 `y900/aon-cam/`,提供 `/dev/tb522fu-aon-cam` 按需上电设备)及系统服务 `tb522fu-aon-cam.service`;安装后确认 `lsmod | grep tb522fu_aon_cam`、`/dev/tb522fu-aon-cam` 存在
- 原厂 AON 注视需要 `python3-dbus`(ScreenSaver inhibitor)和 SSC `hexagonrpcd` 传感器服务

```bash
sudo ./install.sh --system          # helper + udev rule
./install.sh                         # 主插件 + 两个 Control Center 伴随插件
dms ipc call plugins enable lenovoExtras
dms ipc call plugins enable lenovoKbdLight
dms ipc call plugins enable lenovoRingLight
```

Dux 主插件不重启的情况下修改 Control Center 瓦片需重载 DMS。当前 `DankMaterialShell` `main` 已内置 `ccWidgetToggleOnTap`、`tap-to-sleep`、竖屏锁屏时钟和拼音排序，不需要再打 `.patch`，也不要用旧的 `DMS_SHELL_DIR` 覆盖目录挡住新包；若系统仍留有旧的 `~/.config/systemd/user/dms.service.d/` 覆盖配置，先移除再重启 `dms` 服务。

## 命令接口

```text
lenovo-extras-ctl status
lenovo-extras-ctl keyboard apply <RRGGBB> <always|color_pulse|breathe|flash|blink|no> <0|1> [slow|medium|fast]
lenovo-extras-ctl ring apply <RRGGBB> <steady|rotation|cycle> <0-255>
lenovo-extras-ctl ring pattern <steady|rotation|cycle> <ms 100-65535> <0-255> <RRGGBB> [RRGGBB...]
lenovo-extras-ctl torch set <0-255>
lenovo-extras-ctl torch level <1-5>
lenovo-extras-ctl double-tap apply <0|1>
lenovo-extras-ctl attention apply <0|1> [release-seconds]
lenovo-extras-ctl attention status
```

## 说明

- 键盘彩灯使用原厂 Zui `KeyboardInfo.setRGBBacklight()` 的完整 11 字节帧:`6a 09 39 07 <mode> RR GG BB <period> 00 <times>`,再补齐到 14 字节发送;原厂 0x34 开关帧先发,随后发最终 RGB/效果帧,避免覆盖颜色。
- 灯环驱动使用 Awinic AW22127 的命令协议,不重写原厂 `aw22xxx_fw.bin`;首次打开需要内核已经成功 probe `aw22127:rgb:indicator`。
- 后置闪光灯 torch 总电流上限 500 mA;5 档亮度按原厂后置主摄 `torchStrengthMaxLevel=5` 线性映射(1 档≈100 mA … 5 档≈500 mA);相机 HAL 的 strobe 后续可继续接入同一 helper/设置框架。
- `原厂 AON 注视不息屏`: daemon 通过 SSC `camera_gaze` 读取 OG0VE 原厂眼动事件;仅在解锁且面板亮时打开 `/dev/tb522fu-aon-cam`(模块按需使能 CSIPHY4/CPAS/MCLK4 与 camss runtime PM)并订阅,停止/锁屏/关屏/关闭开关后释放订阅并关闭设备下电。有效注视由 `gaze_info.valid=1` 判定;超过设置延迟(默认 3 秒)无有效注视释放 inhibitor。使用 `org.freedesktop.ScreenSaver.Inhibit` 独立 cookie,不覆盖 DMS 控制中心的全局 Idle Inhibitor。daemon 将实时状态写到 `$XDG_RUNTIME_DIR/tb522fu-gaze-awake/status.json`,设置页每两秒刷新显示"待机(已下电) / 已上电等待注视 / 注视中已抑制息屏 / 异常";释放延迟写入 `~/.config/tb522fu-aon-gaze/settings.json`。不依赖前摄或 OpenCV。
- 双击亮屏使用 NVT `0x13` 低功耗手势，不在息屏时用软件统计连续触摸。需要匹配的 NT36536、BOE 面板和双 DSI 驱动，以及设备树中的 `iovdd-gpios`、`vsp-gpios`、`vsn-gpios`。缺少三路使能时，电源策略不让面板进入需要重新上电才能恢复的状态。这里的熄屏不等于整机挂起。
