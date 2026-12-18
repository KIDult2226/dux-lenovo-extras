# 联想附加功能 (Dux plugin)

Lenovo Y900 (TB522FU / SM8750) 的独立 Dux 插件、设置页与 Control Center 快控。

## 控制项

- **键盘彩灯**: 原装磁吸键盘 UART MCU;颜色(RGB)、原厂灯效(常亮 `always` / 彩色律动 `color_pulse` / 白色呼吸 `breathe`)、速度(慢/中/快)、开关。由 `lenovoKbdLight` 快控瓦片提供单点开关和长按灯效菜单。
- **背部灯环**: Awinic AW22127 (i2c8 0x6a);颜色、常亮/旋转/循环效果、亮度 0-255。由 `lenovoRingLight` 快控瓦片提供总开关和长按灯效菜单。
  - 自动化:`充电时按电量显示颜色`(低于20%红、20-49%橙、50-79%蓝、80%以上绿,慢速呼吸);`通知到达时闪灯提示`(来电红、微信绿、QQ 青蓝、Telegram 蓝、短信绿、其他暖白,6 秒快速旋转);默认在勿扰模式下也闪灯,可在设置页关闭"勿扰模式下也闪灯"以遵循 Dux 勿扰。
- **后置闪光灯**: PM8550 4 通道闪光灯(源 1+4);Control Center 手电筒瓦片,单点开关、长按选择原厂 5 档亮度(`torchStrengthMaxLevel=5`,20%-100%,对应约 100-500 mA)。

设置页入口: Dux Settings -> Plugins -> `联想附加功能`(`plugin id: lenovoExtras`)。后续 Lenovo 硬件补充直接在 `LenovoExtrasSettings.qml` 的新增分区与 `lenovo-extras-ctl` 的新子命令中扩展。

## 组成

- `plugin.json`: 主插件清单(设置页 + daemon + 手电筒快控瓦片)。
- `LenovoExtrasDaemon.qml`: 灯环自动化 daemon(充电电量颜色、通知闪灯、与手动总开关协同)。
- `LenovoExtrasSettings.qml`: `PluginSettings` 设置页,使用 Dux 的 `ToggleSetting` / `ColorSetting` / `SelectionSetting` / `SliderSetting`。
- `LenovoExtrasWidget.qml`: 手电筒 Control Center 瓦片。
- `companions/lenovoKbdLight/`: 键盘彩灯 Control Center 瓦片(独立插件 id,设置仍归主插件)。
- `companions/lenovoRingLight/`: 背部灯环 Control Center 瓦片(独立插件 id,设置仍归主插件)。
- `lenovo-extras-ctl`: 无第三方依赖的 Python sysfs 控制脚本,安装到 `/usr/local/bin/lenovo-extras-ctl`。
- `70-lenovo-extras.rules`: udev 权限规则,把 Lenovo LED/serdev 控制节点交给 `wheel` 组读写。
- `dux-core-toggle-on-tap.patch`: 可选 Dux 核心小扩展,使插件瓦片支持"单点整块切换 + 长按展开菜单"(`ccWidgetToggleOnTap`)。

## 安装

需要内核已包含:
- `drivers/input/misc/lenovo-yoga-keyboard.c` 的 `rgb`/`mode`/`speed` 属性与完整原厂 RGB 效果帧
- `drivers/leds/rgb/leds-aw22127.c` (`CONFIG_LEDS_AW22127=m`)
- `drivers/leds/flash/leds-qcom-flash.c` 的 PM8550 switch enable 支持及 DTS 节点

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
```

## 说明

- 键盘彩灯使用原厂 Zui `KeyboardInfo.setRGBBacklight()` 的完整 11 字节帧:`6a 09 39 07 <mode> RR GG BB <period> 00 <times>`,再补齐到 14 字节发送;原厂 0x34 开关帧先发,随后发最终 RGB/效果帧,避免覆盖颜色。
- 灯环驱动使用 Awinic AW22127 的命令协议,不重写原厂 `aw22xxx_fw.bin`;首次打开需要内核已经成功 probe `aw22127:rgb:indicator`。
- 后置闪光灯 torch 总电流上限 500 mA;5 档亮度按原厂后置主摄 `torchStrengthMaxLevel=5` 线性映射(1 档≈100 mA … 5 档≈500 mA);相机 HAL 的 strobe 后续可继续接入同一 helper/设置框架。
