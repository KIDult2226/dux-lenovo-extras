# 联想附加功能 (Dux plugin)

Lenovo Y900 (TB522FU / SM8750) 的独立 Dux 插件、设置页与 Control Center 快控。

## 控制项

- **键盘彩灯**: 原装磁吸键盘 UART MCU;颜色(RGB)、原厂灯效(常亮 `always` / 彩色律动 `color_pulse` / 白色呼吸 `breathe`)、速度(慢/中/快)、开关。由 `lenovoKbdLight` 快控瓦片提供单点开关和长按灯效菜单。
- **背部灯环**: Awinic AW22127 (i2c8 0x6a);颜色、常亮/旋转/循环效果、亮度 0-255。由 `lenovoRingLight` 快控瓦片提供总开关和长按灯效菜单。
  - 自动化:`充电时按电量显示颜色`(低于20%红、20-49%橙、50-79%蓝、80%以上绿,慢速呼吸);`通知到达时闪灯提示`(来电红、微信绿、QQ 青蓝、Telegram 蓝、短信绿、其他暖白,6 秒快速旋转);默认在勿扰模式下也闪灯,可在设置页关闭"勿扰模式下也闪灯"以遵循 Dux 勿扰。
- **后置闪光灯**: PM8550 4 通道闪光灯(源 1+4);Control Center 手电筒瓦片,单点开关、长按选择原厂 5 档亮度(`torchStrengthMaxLevel=5`,20%-100%,对应约 100-500 mA)。
- **注视不息屏**: 解锁且亮屏时,由 `tb522fu-face-presence` 用前摄 + OpenCV YuNet 人脸检测周期检查用户在屏前,存在时通过 DMS `org.freedesktop.ScreenSaver` 持有的独立 inhibitor 抑制息屏;离开、锁屏、面板熄灭或相机占用时自动释放。Linux 没有原厂 AON/Tobii 眼动接口,这是前摄人脸近似实现,默认关闭。
- **双击亮屏**：熄屏后由 NT36536 固件识别双击，经 `KEY_WAKEUP` 点亮屏幕，不解锁。开关控制的是亮屏手势，不是桌面双击锁屏。
- **双击熄屏**：在桌面或锁屏空白处双击，等锁屏生效后画面向落点收拢并熄屏。开启“减少动效”后跳过渐隐。需要下方的 Dux 补丁和电源策略。

设置页入口: Dux Settings -> Plugins -> `联想附加功能`(`plugin id: lenovoExtras`)。后续 Lenovo 硬件补充直接在 `LenovoExtrasSettings.qml` 的新增分区与 `lenovo-extras-ctl` 的新子命令中扩展。

## 组成

- `plugin.json`: 主插件清单(设置页 + daemon + 手电筒快控瓦片)。
- `LenovoExtrasDaemon.qml`: 灯环自动化 daemon(充电电量颜色、通知闪灯、与手动总开关协同)。
- `LenovoExtrasSettings.qml`: `PluginSettings` 设置页,使用 Dux 的 `ToggleSetting` / `ColorSetting` / `SelectionSetting` / `SliderSetting`。
- `LenovoExtrasWidget.qml`: 手电筒 Control Center 瓦片。
- `companions/lenovoKbdLight/`: 键盘彩灯 Control Center 瓦片(独立插件 id,设置仍归主插件)。
- `companions/lenovoRingLight/`: 背部灯环 Control Center 瓦片(独立插件 id,设置仍归主插件)。
- `lenovo-extras-ctl`: Python sysfs/systemd 控制脚本,安装到 `/usr/local/bin/lenovo-extras-ctl`。
- `tb522fu-face-presence.cpp`: 前摄片上面部检测 helper(GStreamer libcamera + OpenCV YuNet),安装为 `/usr/local/libexec/tb522fu-face-presence`。
- `tb522fu-gaze-awake`: 注视不息屏 daemon;`tb522fu-gaze-awake.service` 为对应 user unit。
- `data/face_detection_yunet_2023mar.onnx`: YuNet 模型,安装到 `/usr/local/share/tb522fu/`。
- `70-lenovo-extras.rules`: udev 权限规则,把 Lenovo LED/serdev 控制节点交给 `wheel` 组读写,并开放触控 `double_tap` 节点给 `wheel`。
- `dux-core-toggle-on-tap.patch`: 可选 Dux 核心小扩展,使插件瓦片支持"单点整块切换 + 长按展开菜单"(`ccWidgetToggleOnTap`)。
- `dux-core-tap-to-sleep.patch` 和 [power/](power/README.md)：Dux 桌面及锁屏手势、侧键、合盖和登录页显示控制。`install.sh` 只安装插件及其助手，不会替换 Dux、niri 或电源策略。
- `dux-core-portrait-clock.patch`: 锁屏时钟从横屏切到竖屏时保持横向居中；若与状态栏等部件相撞，则只在竖直方向下移让开，不改变用户保存的横屏位置。
- `dux-core-pinyin-sort.patch`: 应用抽屉按中文拼音首字母分组并按拼音排序（新增 `Common/Pinyin.js`，需与 `Modals/DLauncherV2/Scorer.js` 一起部署到 `DMS_SHELL_DIR` 后重启 `dms`）。

## 安装

需要内核已包含:
- `drivers/input/misc/lenovo-yoga-keyboard.c` 的 `rgb`/`mode`/`speed` 属性与完整原厂 RGB 效果帧
- `drivers/leds/rgb/leds-aw22127.c` (`CONFIG_LEDS_AW22127=m`)
- `drivers/leds/flash/leds-qcom-flash.c` 的 PM8550 switch enable 支持及 DTS 节点
- `drivers/input/touchscreen/nt36536` 的 `double_tap` sysfs 开关及 DTS `novatek,double-tap-wake`
- `opencv` 包(供 `tb522fu-face-presence` 编译/运行);模型随插件仓库提供

```bash
sudo ./install.sh --system          # helper + udev rule
./install.sh                         # 主插件 + 两个 Control Center 伴随插件
dms ipc call plugins enable lenovoExtras
dms ipc call plugins enable lenovoKbdLight
dms ipc call plugins enable lenovoRingLight
```

Dux 主插件不重启的情况下修改 Control Center 瓦片需重载 DMS;若要让瓦片整块单点切换而长按才展开菜单,需要应用 `dux-core-toggle-on-tap.patch`(或在运行的 Dux QML 副本上做同等三处修改)。本机已通过 `~/.config/systemd/user/dms.service.d/` 的 `DMS_SHELL_DIR` 指向已打补丁的 QML 副本。

## 命令接口

```text
lenovo-extras-ctl status
lenovo-extras-ctl keyboard apply <RRGGBB> <always|color_pulse|breathe|flash|blink|no> <0|1> [slow|medium|fast]
lenovo-extras-ctl ring apply <RRGGBB> <steady|rotation|cycle> <0-255>
lenovo-extras-ctl ring pattern <steady|rotation|cycle> <ms 100-65535> <0-255> <RRGGBB> [RRGGBB...]
lenovo-extras-ctl torch set <0-255>
lenovo-extras-ctl torch level <1-5>
lenovo-extras-ctl double-tap apply <0|1>
lenovo-extras-ctl attention apply <0|1>
```

## 说明

- 键盘彩灯使用原厂 Zui `KeyboardInfo.setRGBBacklight()` 的完整 11 字节帧:`6a 09 39 07 <mode> RR GG BB <period> 00 <times>`,再补齐到 14 字节发送;原厂 0x34 开关帧先发,随后发最终 RGB/效果帧,避免覆盖颜色。
- 灯环驱动使用 Awinic AW22127 的命令协议,不重写原厂 `aw22xxx_fw.bin`;首次打开需要内核已经成功 probe `aw22127:rgb:indicator`。
- 后置闪光灯 torch 总电流上限 500 mA;5 档亮度按原厂后置主摄 `torchStrengthMaxLevel=5` 线性映射(1 档≈100 mA … 5 档≈500 mA);相机 HAL 的 strobe 后续可继续接入同一 helper/设置框架。
- `注视不息屏` 是 Linux 前摄 YuNet 近似,不是原厂 AON/Tobii 眼动:启用后每约 4–6 秒打开前摄一次,仅在解锁/亮屏时工作;锁屏、背光/面板关闭或相机被其他程序占用时会释放 inhibitor。使用 `org.freedesktop.ScreenSaver.Inhibit` 独立 cookie,不会覆盖 DMS 控制中心的全局 Idle Inhibitor 开关。
- 双击亮屏使用 NVT `0x13` 低功耗手势，不在息屏时用软件统计连续触摸。需要匹配的 NT36536、BOE 面板和双 DSI 驱动，以及设备树中的 `iovdd-gpios`、`vsp-gpios`、`vsn-gpios`。缺少三路使能时，电源策略不让面板进入需要重新上电才能恢复的状态。这里的熄屏不等于整机挂起。
