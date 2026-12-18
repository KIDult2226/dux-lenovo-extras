# 联想附加功能 (Dux plugin)

Lenovo Y900 (TB522FU / SM8750) 的独立 Dux 插件与设置页。

## 控制项

- **键盘彩灯**: 原装磁吸键盘 UART MCU;颜色(RGB)、灯效(常亮/呼吸/脉冲/闪烁/慢闪)、开关。
- **背部灯环**: Awinic AW22127 (i2c8 0x6a);颜色、常亮/旋转/循环效果、亮度 0-255。
- **后置闪光灯**: PM8550 4 通道闪光灯(源 1+4);Control Center 手电筒开关与 5 档亮度(原厂 CameraCharacteristics torchStrengthMaxLevel=5;20%-100%,对应约 100-500 mA)。

设置页入口: Dux Settings -> Plugins -> `联想附加功能`(`plugin id: lenovoExtras`),启用插件后即可打开。后续 Lenovo 硬件补充直接在 `LenovoExtrasSettings.qml` 的新增分区与 `lenovo-extras-ctl` 的新子命令中扩展。

## 组成

- `plugin.json`: Dux 插件清单。
- `LenovoExtrasDaemon.qml`: 独立的 daemon surface(后续可放热插拔/安全计时器事件)。
- `LenovoExtrasSettings.qml`: `PluginSettings` 设置页,使用 Dux 的 `ToggleSetting` / `ColorSetting` / `SelectionSetting` / `SliderSetting`。
- `lenovo-extras-ctl`: 无第三方依赖的 Python sysfs 控制脚本,安装到 `/usr/local/bin/lenovo-extras-ctl`。
- `70-lenovo-extras.rules`: udev 权限规则,把 Lenovo LED 控制节点交给 `wheel` 组读写。

## 安装

需要内核已包含:
- `drivers/input/misc/lenovo-yoga-keyboard.c` 的 `rgb`/`mode` 属性
- `drivers/leds/rgb/leds-aw22127.c` (`CONFIG_LEDS_AW22127=m`)
- `drivers/leds/flash/leds-qcom-flash.c` 的 PM8550 switch enable 支持及 DTS 节点

```bash
install -Dm755 lenovo-extras-ctl /usr/local/bin/lenovo-extras-ctl
install -Dm644 70-lenovo-extras.rules /etc/udev/rules.d/70-lenovo-extras.rules
udevadm control --reload
udevadm trigger --subsystem-match=leds
mkdir -p ~/.config/dms/plugins/lenovoExtras
cp plugin.json LenovoExtrasDaemon.qml LenovoExtrasSettings.qml ~/.config/dms/plugins/lenovoExtras/
dms ipc call plugin enable lenovoExtras
```

## 命令接口

```text
lenovo-extras-ctl status
lenovo-extras-ctl keyboard apply <RRGGBB> <no|always|breathe|pulse|flash|blink> <0|1>
lenovo-extras-ctl ring apply <RRGGBB> <steady|rotation|cycle> <0-255>
lenovo-extras-ctl torch set <0-255>
```

## 说明

- 键盘彩灯只使用原厂 `lenovo_keyboard.ko` 已在主线驱动中验证的 MCU 命令格式(`6a 09 39 07 <mode> RR GG BB` + `6a 03 34 01 00/e4`)。
- 灯环驱动使用 Awinic AW22127 的命令协议,不重写原厂 `aw22xxx_fw.bin`;首次打开需要内核已经成功 probe `aw22127:rgb:indicator`。
- 后置闪光灯设置为 torch 模式,总电流上限 500 mA;5 档亮度按原厂后置主摄 `torchStrengthMaxLevel=5` 线性映射(1 档≈100 mA … 5 档≈500 mA);相机 HAL 的闪光灯(strobe)后续可继续接入同一 helper/设置框架。
