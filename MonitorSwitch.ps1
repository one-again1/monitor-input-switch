<#
.SYNOPSIS
Switches monitor inputs over DDC/CI on Windows.

.DESCRIPTION
Discovers active DDC-capable monitors, reads each monitor's VCP capabilities,
and sends the MCCS Input Source command (VCP 0x60). No model-specific input
codes or fixed COM port are required.

.EXAMPLE
.\MonitorSwitch.ps1 list
.\MonitorSwitch.ps1 switch HDMI2 -Monitor 0
.\MonitorSwitch.ps1 switch 0x11 -Monitor 0
.\MonitorSwitch.ps1 daemon -Config .\config.json
#>
[CmdletBinding()]
param(
    [Parameter(Position = 0)]
    [ValidateSet('list', 'caps', 'switch', 'daemon')]
    [string]$Command = 'list',

    [Parameter(Position = 1)]
    [string]$Target,

    [int]$Monitor = 0,

    [switch]$Force,

    [string]$Config,

    [string]$LogPath
)

$ErrorActionPreference = 'Stop'
if ([string]::IsNullOrWhiteSpace($Config)) { $Config = Join-Path $PSScriptRoot 'config.json' }
if ([string]::IsNullOrWhiteSpace($LogPath)) { $LogPath = Join-Path $PSScriptRoot 'hotkey.log' }
. (Join-Path $PSScriptRoot 'lib\MonitorSwitch.Core.ps1')

function Write-MonitorList {
    $monitors = [DdcSwitch.Ddc]::Refresh()
    if ($monitors.Length -eq 0) {
        Write-Output 'No active display with a DDC/CI physical monitor was found.'
        return
    }

    Write-Output "Detected $($monitors.Length) DDC/CI monitor instance(s):"
    foreach ($entry in $monitors) {
        Write-Output ''
        $mode = ''
        if ($entry.Width -gt 0 -and $entry.Height -gt 0) {
            $mode = "  $($entry.Width)x$($entry.Height) @ $($entry.RefreshRate) Hz"
        }
        Write-Output ("[{0}] {1}{2}  ({3})" -f $entry.Index, $entry.DeviceName, $mode, $entry.Description)

        $caps = [DdcSwitch.Ddc]::GetCapabilitiesString($entry.Index)
        $capability = Get-DdcInputCapability -Capabilities $caps
        $reading = [DdcSwitch.Ddc]::ReadVcp($entry.Index, 0x60)
        if ($reading.Ok) {
            Write-Output ("    Current input : {0}" -f (Format-DdcInput -Code $reading.Current))
        }
        else {
            Write-Output ("    Current input : unavailable (DDC read failed, Win32 {0})" -f $reading.Error)
        }

        if ($null -eq $capability) {
            Write-Output '    Reported inputs: not listed by this monitor'
        }
        elseif (@($capability.Values).Count -eq 0) {
            Write-Output '    Reported inputs: empty list'
        }
        else {
            $names = @($capability.Values | ForEach-Object { Format-DdcInput -Code $_ }) -join ', '
            Write-Output ("    Reported inputs: {0}" -f $names)
        }
    }
}

switch ($Command) {
    'list' {
        Write-MonitorList
        exit 0
    }

    'caps' {
        $monitors = [DdcSwitch.Ddc]::Refresh()
        if ($Monitor -lt 0 -or $Monitor -ge $monitors.Length) {
            Write-Error "Monitor index $Monitor is out of range. Detected monitors: $($monitors.Length)."
            exit 2
        }
        $caps = [DdcSwitch.Ddc]::GetCapabilitiesString($Monitor)
        if ($null -eq $caps) {
            Write-Error "Monitor $Monitor did not return a DDC/CI capabilities string."
            exit 4
        }
        Write-Output $caps
        exit 0
    }

    'switch' {
        if ([string]::IsNullOrWhiteSpace($Target)) {
            Write-Error 'Usage: MonitorSwitch.ps1 switch <input> [-Monitor N] [-Force]'
            exit 2
        }
        $monitors = [DdcSwitch.Ddc]::Refresh()
        if ($Monitor -lt 0 -or $Monitor -ge $monitors.Length) {
            Write-Error "Monitor index $Monitor is out of range. Detected monitors: $($monitors.Length)."
            exit 2
        }

        try {
            [uint32]$value = ConvertTo-DdcInputCode -Value $Target
        }
        catch {
            Write-Error $_.Exception.Message
            exit 2
        }

        $entry = $monitors[$Monitor]
        $caps = [DdcSwitch.Ddc]::GetCapabilitiesString($Monitor)
        $capability = Get-DdcInputCapability -Capabilities $caps
        if ($null -eq $capability -or @($capability.Values).Count -eq 0) {
            Write-Warning 'This monitor did not report its supported VCP 0x60 values; sending the input without validation.'
        }
        elseif (@($capability.Values) -notcontains $value) {
            $allowed = @($capability.Values | ForEach-Object { Format-DdcInput -Code $_ }) -join ', '
            $message = "Monitor $Monitor reports support for: $allowed. It did not list $(Format-DdcInput -Code $value)."
            if ($Force) {
                Write-Warning "$message`nSending anyway because -Force was specified."
            }
            else {
                Write-Error "$message`nUse a listed value, or add -Force only if you know this monitor accepts it."
                exit 3
            }
        }

        $result = [DdcSwitch.Ddc]::WriteVcp($Monitor, 0x60, $value)
        if (-not $result.Ok) {
            Write-Error "DDC switch failed (Win32 $($result.Error)). Check that DDC/CI is enabled on the monitor and retry. If the display is on another input, use the hotkey daemon so it can reuse the original handle."
            exit 4
        }
        Write-Output ("Requested {0} -> {1}" -f $entry.DeviceName, (Format-DdcInput -Code $value))
        exit 0
    }

    'daemon' {
        try {
            $monitors = @()
            for ($attempt = 0; $attempt -lt 40; $attempt++) {
                $monitors = [DdcSwitch.Ddc]::Refresh()
                if ($monitors.Length -gt 0) { break }
                Start-Sleep -Milliseconds 250
            }
            if ($monitors.Length -eq 0) {
                throw 'No active DDC/CI monitor was found after waiting 10 seconds.'
            }
            $bindings = @(Read-DdcHotkeyConfig -Path $Config -Monitors $monitors)
            if ($bindings.Count -eq 0) { throw "Config '$Config' contains no hotkeys." }
            $typed = [DdcSwitch.HotkeyBinding[]]$bindings
            $exitCode = [DdcSwitch.HotkeyDaemon]::Run($typed, $LogPath)
            exit $exitCode
        }
        catch {
            Write-Error $_.Exception.Message
            exit 2
        }
    }
}
