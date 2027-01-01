# Monitor Input Switch

[简体中文](README.zh-CN.md) · [MIT License](LICENSE)

A small, dependency-free Windows tool for switching monitor inputs over **DDC/CI**.
It is not tied to one monitor model: it discovers DDC-capable displays, reads the input codes each display reports, and lets you switch inputs from a command line or from global hotkeys.

This is useful when a monitor's OSD greys out an input that is not currently presenting a signal, or when switching inputs with the physical joystick is slow or unreliable.

```text
> .\MonitorSwitch.ps1 list
Detected 1 DDC/CI monitor instance(s):

[0] \\.\DISPLAY1  2560x1440 @ 240 Hz  (Generic PnP Monitor)
    Current input : DisplayPort 1 (0x0F)
    Reported inputs: DisplayPort 1 (0x0F), HDMI 1 (0x11), HDMI 2 (0x12)
```

## Features

- **Automatic monitor discovery** — enumerates every active physical monitor, including multi-monitor setups. Select a monitor by index or by its `DISPLAYn` device name.
- **Capability-driven validation** — reads the monitor's DDC/CI capabilities string and extracts the values it reports for MCCS **VCP 0x60 (Input Select)**. No hard-coded port list for a particular model.
- **Standard names or raw codes** — use MCCS names such as `DisplayPort1` / `HDMI2`, or send a vendor code such as `0x13` directly. Raw codes that a monitor does not advertise are rejected unless you pass `-Force`.
- **Configurable global hotkeys** — bind any supported key combination to a switch, a two-input toggle, or quit. Bindings are JSON, not hard-coded.
- **Cached monitor handle** — the hotkey daemon keeps the original DDC handle, so it can usually switch back after the display is showing another input.
- **No installation** — one PowerShell entry point, one C# interop file, built in `dxva2.dll` / `user32.dll`. No third-party modules or executables.
- **Works with Windows PowerShell 5.1 and PowerShell 7+**.

## Requirements and limits

| Item | Requirement |
|---|---|
| OS | Windows 10 or Windows 11 |
| Display | Monitor must have **DDC/CI enabled** and support **VCP 0x60 Input Select** |
| Connection | DDC/CI must reach the monitor (direct DP/HDMI normally works; some USB-C docks, KVM switches, capture boxes and extenders do not forward DDC) |
| Power | The PC must be awake, because key events and DDC commands are sent by the PC |

DDC/CI input select is an optional MCCS feature. A monitor can support brightness DDC but ignore VCP 0x60. The tool only ever writes VCP 0x60. It does not send other tuning commands.

Some monitors auto-revert to an input with a valid signal, and some OSD menus expose fewer choices than the DDC interface accepts. Behaviour ultimately depends on the monitor firmware. If the display does not respond, enable DDC/CI in its OSD first.

## Quick start

```powershell
git clone https://github.com/one-again1/monitor-input-switch.git
cd monitor-input-switch

# Show every detected monitor, its current input, and the inputs it reports
powershell -NoProfile -ExecutionPolicy Bypass -File .\MonitorSwitch.ps1 list

# Switch monitor 0 to HDMI2 (standard MCCS input code 0x12)
powershell -NoProfile -ExecutionPolicy Bypass -File .\MonitorSwitch.ps1 switch HDMI2 -Monitor 0

# Switch it back to DisplayPort 1 (0x0F)
powershell -NoProfile -ExecutionPolicy Bypass -File .\MonitorSwitch.ps1 switch DisplayPort1 -Monitor 0
```

`pwsh -File .\MonitorSwitch.ps1 ...` works equally well if PowerShell 7 is installed. If your execution policy already allows local scripts, `.\MonitorSwitch.ps1 list` is enough.

## Commands

| Command | What it does |
|---|---|
| `list` | Enumerate active monitors and show each monitor's current input plus the VCP 0x60 values it reports. This is the default when no command is given. |
| `caps [-Monitor N]` | Print the raw DDC/CI capabilities string for one monitor. |
| `switch <input> [-Monitor N] [-Force]` | Send VCP 0x60 to that monitor. `<input>` is a standard name, a raw hex byte such as `0x12`, or a decimal byte such as `18`. |
| `daemon [-Config path] [-LogPath path]` | Run the global-hotkey daemon from a JSON config. |

`-Force` is only needed when a monitor advertises its VCP 0x60 value list but uses a non-standard value outside that list. If a monitor gives no value list at all, the tool warns and tries the value without requiring `-Force`.

### Standard input names

The standard MCCS 2.x names accepted by `switch` and in config files are:

| Code | Name | Code | Name |
|---|---|---|---|
| `0x01` | Analog1 | `0x02` | Analog2 |
| `0x03` | DVI1 | `0x04` | DVI2 |
| `0x05` | Composite1 | `0x06` | Composite2 |
| `0x07` | SVideo1 | `0x08` | SVideo2 |
| `0x09` | Tuner1 | `0x0A` | Tuner2 |
| `0x0B` | Tuner3 | `0x0C` | Component1 |
| `0x0D` | Component2 | `0x0E` | Component3 |
| `0x0F` | DisplayPort1 (`dp`, `dp1`) | `0x10` | DisplayPort2 (`dp2`) |
| `0x11` | HDMI1 | `0x12` | HDMI2 |

Values at and above `0x13` are reserved by MCCS 2.x, but vendors sometimes use them. Send those as raw codes (for example `0x13`) if your monitor reports them. Always prefer what `list` reports for your exact monitor over assumptions from another model.

## Global hotkeys

1. Copy the example and edit it for the monitor and inputs that `list` shows on your PC:

   ```powershell
   Copy-Item .\config.example.json .\config.json
   notepad .\config.json
   ```

2. Double-click **`Start-MonitorHotkey.vbs`** to start the daemon hidden in the background. `hotkey.log` records registrations and switches. Use `Start-MonitorHotkey.cmd` instead if you want a console visible for troubleshooting.

   From a terminal the equivalent is:

   ```powershell
   powershell -NoProfile -ExecutionPolicy Bypass -File .\MonitorSwitch.ps1 daemon -Config .\config.json -LogPath .\hotkey.log
   ```

3. Press the hotkeys. The example config provides:

   | Keys | Action |
   |---|---|
   | `Ctrl+Alt+F10` | Switch `DISPLAY1` to `HDMI2` |
   | `Ctrl+Alt+F9` | Switch `DISPLAY1` back to `DisplayPort1` |
   | `Ctrl+Alt+F8` | Toggle `DisplayPort1` ↔ `HDMI2` |
   | `Ctrl+Alt+F12` | Quit the daemon |

The demo bindings are only an example. Change `monitor`, `input` and `inputs` to your values from `list`. Use the device name (`DISPLAY1`, or `\\.\DISPLAY1`) rather than a numeric index if you want the config to stay stable when display order changes. An integer index is also accepted.

### Configuration reference

Each entry in `hotkeys` has these fields:

| Field | Meaning |
|---|---|
| `keys` | Required. One or more modifiers plus a key, joined with `+`, case-insensitive: `Ctrl+Alt+F10`. |
| `action` | `switch` (default when `input` is present), `toggle` (default when `inputs` is present), or `quit`. |
| `monitor` | Monitor index from `list`, or device name such as `DISPLAY1` / `\\.\DISPLAY1`. Required for `switch` and `toggle`. |
| `input` | One input name/code for `action: switch`. |
| `inputs` | Exactly two different input names/codes for `action: toggle`: `["DisplayPort1", "HDMI2"]`. The first call with no readable current input switches to the first value. |
| `description` | Optional label for logs. |
| `force` | Optional boolean for `switch`/`toggle`; same meaning as `-Force`. Only use it when you know the monitor accepts an unlisted value. |

Modifiers: `Ctrl`/`Control`, `Alt`, `Shift`, `Win`/`Windows`; at least one is required. Keys: `A`–`Z`, `0`–`9`, `F1`–`F24`, `Space`, `Tab`, `Enter`, `Backspace`, `Esc`, `Insert`, `Delete`, `Home`, `End`, `PageUp`, `PageDown`, arrows, `PrintScreen`, `Pause`, and the volume/media keys (`VolumeUp`, `VolumeDown`, `VolumeMute`, `MediaPlayPause`, `MediaStop`, `MediaNextTrack`, `MediaPreviousTrack`).

At startup the daemon checks every binding against the monitor's reported inputs and refuses invalid entries with a clear message. Registration failures (for example, a hotkey already in use by another program) are logged.

The running daemon also tracks each monitor's selected input from its last successful request. A `toggle` uses that tracked state instead of polling VCP 0x60 on every key press: many monitors return a stale value right after an input change, which can make consecutive toggles request the same port and appear stuck. Direct `switch` bindings are absolute. If you change inputs manually through the monitor OSD, press a direct binding once to resynchronise the daemon. DDC writes are logged with their duration, and pressing a direct binding for the already-selected input logs `no change` instead of sending another command. Allow the monitor a few seconds to finish the physical input handshake; briefly losing DDC replies over the inactive PC connection during that time is normal.

To start it automatically when you sign in, run the included helper:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\Install-MonitorHotkeyAutostart.ps1
```

It creates a shortcut named `Monitor Input Hotkeys.lnk` in the current user's Startup folder. To remove it, run the same script with `-Remove`. Alternatively, press `Win+R`, enter `shell:startup`, and put a shortcut to `Start-MonitorHotkey.vbs` there yourself. The launcher waits 2 seconds for the GPU driver and monitor DDC endpoint, and the daemon retries monitor discovery for up to 10 seconds if the display is not ready yet. There is no installer service and no registry change.

## How it works

1. `EnumDisplayMonitors` + `GetMonitorInfo` enumerate active display outputs; `dxva2!GetPhysicalMonitorsFromHMONITOR` gets the physical DDC handle for each.
2. The capabilities string from `GetCapabilitiesStringLength` / `CapabilitiesRequestAndCapabilitiesReply` is searched for `vcp(...)` and the `60(...)` sub-list. That sub-list is the authority for which inputs this model supports.
3. Current input is read with `GetVCPFeatureAndVCPFeatureReply(0x60)`.
4. Switching uses `SetVCPFeature(0x60, value)`.
5. The daemon registers bindings with `RegisterHotKey` and waits for `WM_HOTKEY`. It holds the physical monitor handle obtained at startup.

When the monitor is currently showing a different physical input, a new process may get no DDC reply over the inactive PC connection. A running daemon can still use its original handle, which is why the hotkey method is the reliable way to round-trip. One-shot `switch` from the active PC input normally works; a new process may also be able to switch back on models that keep the inactive DDC channel alive, but the daemon is recommended if you want predictable two-way switching.

The matching rules intentionally do not assume one universal input numbering: standard names are only suggestions until the monitor's own reported VCP 0x60 list confirms them. For example, one display can expose `0x0F, 0x11, 0x12` (DisplayPort 1, HDMI 1, HDMI 2) while another uses vendor values for its ports.

## Tests

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\tests\Unit.Tests.ps1
```

The 34 unit checks cover capability-string parsing, nested VCP sections, input-name/code mapping, monitor selectors, and hotkey parsing. They use no hardware and run under both Windows PowerShell 5.1 and PowerShell 7+. Hardware behaviour was tested on Windows 11 with a Thunderobot JQ24F240L (DDC reports DisplayPort 1 = 0x0F, HDMI 1 = 0x11, HDMI 2 = 0x12); that model is only a test device, not a dependency.

## Contributing

Issues and pull requests are welcome, especially capability-string samples from monitors that do not follow the usual list format. Please remove serial numbers or other personal data from logs before posting. If your monitor uses a non-standard VCP 0x60 code, include the output of `MonitorSwitch.ps1 caps` and which physical port that code selects.

## License

[MIT](LICENSE)
