# 显示器输入源切换（DDC/CI）

[English](README.md) · [MIT 许可证](LICENSE)

一个无需安装依赖的 Windows 小工具，通过 **DDC/CI** 切换显示器物理输入源。它不绑定某一台显示器：会自动枚举 DDC/CI 显示器，读取每台显示器自己声明的输入代码，再通过命令行或全局热键切换。

它适合这类场景：显示器 OSD 会把没有信号的输入口置灰、手动切输入很慢，或者想在 Windows 和 PS5 等设备之间快速切换。

```text
> .\MonitorSwitch.ps1 list
Detected 1 DDC/CI monitor instance(s):

[0] \\.\DISPLAY1  2560x1440 @ 240 Hz  (Generic PnP Monitor)
    Current input : DisplayPort 1 (0x0F)
    Reported inputs: DisplayPort 1 (0x0F), HDMI 1 (0x11), HDMI 2 (0x12)
```

## 特性

- **自动发现显示器**：枚举所有活动物理显示器，支持多屏；可按索引或 `DISPLAYn` 设备名选择。
- **按显示器自己的能力校验**：读取 DDC/CI capabilities 字符串，解析 MCCS **VCP 0x60（Input Select）** 允许的输入值，不把某款显示器的端口列表写死。
- **标准名称或原始代码**：既可用 `DisplayPort1`、`HDMI2` 等 MCCS 名称，也可传 `0x13` 这样的厂商代码；显示器没有声明的值默认拒绝，确认安全时才加 `-Force`。
- **JSON 配置热键**：任意受支持的组合键都可绑定为“切到某输入”“在两个输入间切换”或“退出”，不是写死的快捷键。
- **缓存显示器句柄**：热键守护进程保留启动时取得的 DDC 句柄，切换后通常还能把显示器切回来。
- **零安装**：一个 PowerShell 入口 + 一个 C# 互操作文件，只调用系统自带的 `dxva2.dll` / `user32.dll`，不需要第三方模块或安装程序。
- 同时支持 Windows PowerShell 5.1 和 PowerShell 7+。

## 适用范围和限制

| 项目 | 要求 |
|---|---|
| 系统 | Windows 10 / Windows 11 |
| 显示器 | 开启 **DDC/CI**，且支持 **VCP 0x60 Input Select** |
| 连接 | DDC/CI 能到达显示器。直连 DP/HDMI 通常可以；部分 USB-C 扩展坞、KVM、采集盒、延长器不转发 DDC |
| 电源 | 电脑必须处于唤醒状态，热键和 DDC 指令都由电脑发送 |

DDC/CI 输入源切换是可选功能：有的显示器支持亮度 DDC 却忽略 VCP 0x60。本工具只会写 VCP 0x60，不会修改其他参数。

个别显示器的固件会自动切回有信号的输入，或 OSD 菜单比 DDC 接口支持的范围更窄，这些取决于显示器本身。若不响应，请先在显示器 OSD 中确认 DDC/CI 已打开。

## 快速开始

```powershell
git clone https://github.com/one-again1/monitor-input-switch.git
cd monitor-input-switch

# 查看所有显示器、当前输入以及显示器上报的可选输入
powershell -NoProfile -ExecutionPolicy Bypass -File .\MonitorSwitch.ps1 list

# 把 0 号显示器切到 HDMI2（MCCS 标准值 0x12）
powershell -NoProfile -ExecutionPolicy Bypass -File .\MonitorSwitch.ps1 switch HDMI2 -Monitor 0

# 切回 DisplayPort 1（0x0F）
powershell -NoProfile -ExecutionPolicy Bypass -File .\MonitorSwitch.ps1 switch DisplayPort1 -Monitor 0
```

装了 PowerShell 7 也可用 `pwsh -File .\MonitorSwitch.ps1 ...`。如果执行策略已经允许本地脚本，直接 `.\MonitorSwitch.ps1 list` 即可。

## 命令

| 命令 | 作用 |
|---|---|
| `list` | 列出活动显示器、当前输入和每台显示器上报的 VCP 0x60 值；不写命令时默认就是它 |
| `caps [-Monitor N]` | 输出指定显示器原始的 DDC/CI capabilities 字符串 |
| `switch <input> [-Monitor N] [-Force]` | 向指定显示器发送 VCP 0x60。`<input>` 可为标准名称、`0x12` 这样的十六进制字节、或 `18` 这样的十进制字节 |
| `daemon [-Config 路径] [-LogPath 路径]` | 按 JSON 配置运行全局热键守护进程 |

只有“显示器确实上报了 VCP 0x60 值列表，但目标不在列表里”时才需要 `-Force`。如果显示器完全没返回值列表，工具会警告后直接尝试，不必加 `-Force`。

### 标准输入名称

MCCS 2.x 的标准名如下，`switch` 和配置文件通用：

| 代码 | 名称 | 代码 | 名称 |
|---|---|---|---|
| `0x01` | Analog1 | `0x02` | Analog2 |
| `0x03` | DVI1 | `0x04` | DVI2 |
| `0x05` | Composite1 | `0x06` | Composite2 |
| `0x07` | SVideo1 | `0x08` | SVideo2 |
| `0x09` | Tuner1 | `0x0A` | Tuner2 |
| `0x0B` | Tuner3 | `0x0C` | Component1 |
| `0x0D` | Component2 | `0x0E` | Component3 |
| `0x0F` | DisplayPort1（`dp`、`dp1`） | `0x10` | DisplayPort2（`dp2`） |
| `0x11` | HDMI1 | `0x12` | HDMI2 |

`0x13` 及以上在 MCCS 2.x 中保留，但厂商经常自行使用。如果显示器上报了这些值，直接传原始代码（例如 `0x13`）。**请以自己显示器的 `list` 输出为准，不要照搬另一台显示器的代码。**

## 全局热键

1. 复制示例并改成自己显示器和 `list` 里出现的输入：

   ```powershell
   Copy-Item .\config.example.json .\config.json
   notepad .\config.json
   ```

2. 双击 **`Start-MonitorHotkey.vbs`**，守护进程会在后台无窗口启动，操作记录写入 `hotkey.log`。需要看控制台排错时，改用 `Start-MonitorHotkey.cmd`。

   命令行等价写法：

   ```powershell
   powershell -NoProfile -ExecutionPolicy Bypass -File .\MonitorSwitch.ps1 daemon -Config .\config.json -LogPath .\hotkey.log
   ```

3. 按热键。示例配置提供：

   | 快捷键 | 行为 |
   |---|---|
   | `Ctrl+Alt+F10` | 把 `DISPLAY1` 切到 `HDMI2` |
   | `Ctrl+Alt+F9` | 把 `DISPLAY1` 切到 `DisplayPort1` |
   | `Ctrl+Alt+F8` | 在 `DisplayPort1` 和 `HDMI2` 之间切换 |
   | `Ctrl+Alt+F12` | 退出守护进程 |

这些只是示例绑定。请把 `monitor`、`input`、`inputs` 改成 `list` 显示的实际值。想让配置在多屏顺序变化时保持稳定，建议写设备名（`DISPLAY1` 或 `\\.\DISPLAY1`），也支持整数索引。

### 配置字段

`hotkeys` 数组每一项：

| 字段 | 说明 |
|---|---|
| `keys` | 必填，一个或多个修饰键 `+` 一个按键，不区分大小写，如 `Ctrl+Alt+F10` |
| `action` | `switch`（有 `input` 时默认）、`toggle`（有 `inputs` 时默认）或 `quit` |
| `monitor` | `list` 的显示器索引，或 `DISPLAY1` / `\\.\DISPLAY1` 这样的设备名；`switch`/`toggle` 必填 |
| `input` | `action: switch` 的目标输入名称或代码 |
| `inputs` | `action: toggle` 时恰好两个不同的输入，例如 `["DisplayPort1", "HDMI2"]`；当前输入读不到时默认切到第一个 |
| `description` | 可选的日志标签 |
| `force` | 可选布尔值，含义同 `-Force`；仅确定显示器接受未列出的值才用 |

修饰键支持 `Ctrl`/`Control`、`Alt`、`Shift`、`Win`/`Windows`，至少一个。按键支持 `A`–`Z`、`0`–`9`、`F1`–`F24`、`Space`、`Tab`、`Enter`、`Backspace`、`Esc`、`Insert`、`Delete`、`Home`、`End`、`PageUp`、`PageDown`、方向键、`PrintScreen`、`Pause` 和音量/媒体键（`VolumeUp`、`VolumeDown`、`VolumeMute`、`MediaPlayPause`、`MediaStop`、`MediaNextTrack`、`MediaPreviousTrack`）。

守护进程启动时会逐个对照显示器上报的值校验绑定，配置错误会给出明确提示；被其他程序占用的热键会在日志中标记注册失败。

守护进程运行时还会根据上一次成功请求维护每台显示器的当前输入。`toggle` 使用这个状态，而不是每次按键都重新读取 VCP 0x60：很多显示器刚切换后会返回旧的输入值，导致连续切换反复请求同一个端口，看起来像卡住。直接 `switch` 绑定是绝对目标。如果你通过显示器 OSD 手动换过输入，按一次直接绑定即可让守护进程重新同步。日志会记录 DDC 写入耗时；对已处于目标输入的显示器再按直接绑定会记录 `no change`，不再重复发送命令。切换后请给显示器几秒钟完成物理输入握手，这期间 PC 非活动通道的 DDC 查询暂时失败是正常现象。

想随 Windows 登录自启，可运行仓库里附带的脚本：

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\Install-MonitorHotkeyAutostart.ps1
```

它会在当前用户的 Startup 文件夹创建名为 `Monitor Input Hotkeys.lnk` 的快捷方式；加 `-Remove` 再运行一次即可移除。也可以按 `Win+R` 输入 `shell:startup`，手动把 `Start-MonitorHotkey.vbs` 的快捷方式放进去。启动器会先等待 2 秒，让显卡驱动和显示器 DDC 端就绪；守护进程在显示器未就绪时还会最多重试发现 10 秒。无需安装系统服务，也不改注册表。

## 工作原理

1. `EnumDisplayMonitors` + `GetMonitorInfo` 查找活动显示输出，`dxva2!GetPhysicalMonitorsFromHMONITOR` 取得每台物理显示器的 DDC 句柄。
2. 从 `GetCapabilitiesStringLength` / `CapabilitiesRequestAndCapabilitiesReply` 获取 capabilities 字符串，找到 `vcp(...)` 内的 `60(...)` 子列表，作为该型号支持哪些输入的权威依据。
3. 用 `GetVCPFeatureAndVCPFeatureReply(0x60)` 读取当前输入。
4. 用 `SetVCPFeature(0x60, value)` 切换。
5. 守护进程用 `RegisterHotKey` 注册配置中的热键并等待 `WM_HOTKEY`，同时保留启动时取得的物理显示器句柄。

当显示器正在显示另一路物理输入时，**新启动的进程**可能无法通过已失效的 PC 输入通道读 DDC；守护进程仍可使用原先缓存的句柄发送切换，因此需要可靠地来回切换时建议用热键守护进程。如果 PC 当前输入处于活动状态，一次性的 `switch` 通常可用；有些显示器会保持非活动 DDC 通道响应，因此个别型号也能直接从新进程切回。

工具刻意不假设所有显示器的输入编号一致：标准名称只是候选，最终用显示器自己上报的 VCP 0x60 列表验证。例如一台显示器可能上报 `0x0F, 0x11, 0x12`（DisplayPort 1、HDMI 1、HDMI 2），另一台则用厂商定义的代码表示端口。

## 测试

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\tests\Unit.Tests.ps1
```

34 项单元测试覆盖 capabilities 字符串解析、嵌套 VCP 段、输入名称与代码映射、显示器选择器和热键解析，不需要硬件，Windows PowerShell 5.1 和 PowerShell 7+ 均通过。硬件实测环境：Windows 11、雷神 JQ24F240L（上报 DisplayPort 1 = 0x0F、HDMI 1 = 0x11、HDMI 2 = 0x12）；该型号只是测试设备，不是依赖。

## 参与贡献

欢迎提交 Issue 或 PR，尤其是格式不常见的显示器 capabilities 字符串样本。公开粘贴日志前请删除序列号等个人信息。如果显示器用了非标准 VCP 0x60 代码，请附上 `MonitorSwitch.ps1 caps` 输出以及该代码对应的物理端口。

## 许可证

[MIT](LICENSE)
