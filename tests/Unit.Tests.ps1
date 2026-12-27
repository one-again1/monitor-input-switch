$ErrorActionPreference = 'Stop'
$repo = Split-Path -Parent $PSScriptRoot
. (Join-Path $repo 'lib\MonitorSwitch.Core.ps1')

$script:Passed = 0
$script:Failed = 0

function Assert-True {
    param([bool]$Condition, [string]$Name)
    if ($Condition) {
        $script:Passed++
        Write-Host "PASS $Name"
    }
    else {
        $script:Failed++
        Write-Host "FAIL $Name"
    }
}

function Assert-Equal {
    param([object]$Expected, [object]$Actual, [string]$Name)
    $ok = $Expected -eq $Actual
    Assert-True -Condition $ok -Name $Name
    if (-not $ok) { Write-Host "     expected: $Expected; actual: $Actual" }
}

function Assert-Sequence {
    param([object[]]$Expected, [object[]]$Actual, [string]$Name)
    $e = (@($Expected) | ForEach-Object { [string]$_ }) -join ','
    $a = (@($Actual) | ForEach-Object { [string]$_ }) -join ','
    Assert-Equal -Expected $e -Actual $a -Name $Name
}

function Assert-Throws {
    param([scriptblock]$Action, [string]$Name)
    $threw = $false
    try {
        & $Action | Out-Null
    }
    catch {
        $threw = $true
    }
    Assert-True -Condition $threw -Name $Name
}

function Test-Hotkey {
    param([string]$Text)
    [uint32]$mods = 0
    [uint32]$vk = 0
    [string]$err = $null
    $ok = [DdcSwitch.Hotkeys]::TryParse($Text, [ref]$mods, [ref]$vk, [ref]$err)
    return [pscustomobject]@{ Ok = $ok; Modifiers = $mods; VirtualKey = $vk; Error = $err }
}

# Input names and raw values
Assert-Equal 'DisplayPort 1 (0x0F)' (Format-DdcInput -Code 0x0F) 'Formats DisplayPort 1'
Assert-Equal 'HDMI 1 (0x11)' (Format-DdcInput -Code 0x11) 'Formats HDMI 1'
Assert-Equal 'HDMI 2 (0x12)' (Format-DdcInput -Code 0x12) 'Formats HDMI 2'
Assert-Equal 'Vendor input (0x13)' (Format-DdcInput -Code 0x13) 'Keeps unknown vendor codes explicit'

Assert-Equal 15 (ConvertTo-DdcInputCode -Value '0x0f') 'Parses lowercase hex'
Assert-Equal 18 (ConvertTo-DdcInputCode -Value '0x12') 'Parses uppercase hex'
Assert-Equal 15 (ConvertTo-DdcInputCode -Value '15') 'Parses decimal raw value'
Assert-Equal 15 (ConvertTo-DdcInputCode -Value 'DisplayPort 1') 'Parses DisplayPort name'
Assert-Equal 15 (ConvertTo-DdcInputCode -Value 'dp1') 'Parses dp1 alias'
Assert-Equal 18 (ConvertTo-DdcInputCode -Value 'hdmi-2') 'Parses hdmi-2 alias'
Assert-Equal 17 (ConvertTo-DdcInputCode -Value 17) 'Passes through numeric input'
Assert-Throws { ConvertTo-DdcInputCode -Value 'hdmi9' } 'Rejects unknown input name'
Assert-Throws { ConvertTo-DdcInputCode -Value '256' } 'Rejects out-of-range raw value'

# Real capability string from a Thunderobot JQ24F240L (uses non-sorted codes)
$realCaps = '(prot(monitor)type(lcd)MStarcmds(01 02 03 07 0C E3 F3)vcp(02 04 05 08 10 12 14(05 08 06 0B) 16 18 1A 52 60( 11 12 0F) 62 8D CC(02 0D 01 ) AA(01 02) AC AE B2 B6 C6 C8 C9 D6(01 04 05) DC(00 02 03 05 ) DF FD)mccs_ver(2.1)mswhql(1))'
$cap = Get-DdcInputCapability -Capabilities $realCaps
Assert-Sequence @(15, 17, 18) $cap.Values 'Parses real nested VCP capability list'

$cap = Get-DdcInputCapability -Capabilities '(prot(monitor)vcp(10 12 60(0F 11 12) 62 8D))'
Assert-Sequence @(15, 17, 18) $cap.Values 'Parses compact input list'

$cap = Get-DdcInputCapability -Capabilities 'vcp(60(11 12))'
Assert-Sequence @(17, 18) $cap.Values 'Parses HDMI-only display'

Assert-True -Condition ($null -eq (Get-DdcInputCapability -Capabilities '')) -Name 'Empty capability string is unknown'
Assert-True -Condition ($null -eq (Get-DdcInputCapability -Capabilities '(vcp(10 12 60 62))')) -Name 'VCP 60 without value list is unknown'
Assert-True -Condition ($null -eq (Get-DdcInputCapability -Capabilities '(vcp(10 12 62))')) -Name 'Missing VCP 60 is unknown'

$vcp = Get-DdcVcpSection -Capabilities $realCaps
Assert-True -Condition ($vcp.StartsWith('02 04 05') -and $vcp.EndsWith('DF FD')) -Name 'Extracts balanced VCP section'

# Monitor selectors
$mockMonitors = @(
    [pscustomobject]@{ DeviceName = '\\.\DISPLAY1' },
    [pscustomobject]@{ DeviceName = '\\.\DISPLAY2' }
)
Assert-Equal 0 (Resolve-DdcMonitorIndex -Selector 0 -Monitors $mockMonitors) 'Resolves numeric monitor index'
Assert-Equal 1 (Resolve-DdcMonitorIndex -Selector 'DISPLAY2' -Monitors $mockMonitors) 'Resolves short device name'
Assert-Equal 1 (Resolve-DdcMonitorIndex -Selector '\\.\DISPLAY2' -Monitors $mockMonitors) 'Resolves full device name'
Assert-Throws { Resolve-DdcMonitorIndex -Selector 'DISPLAY9' -Monitors $mockMonitors } 'Rejects missing monitor'
Assert-Throws { Resolve-DdcMonitorIndex -Selector 2 -Monitors $mockMonitors } 'Rejects out-of-range monitor index'

# Hotkey parsing
$hk = Test-Hotkey -Text 'Ctrl+Alt+F10'
Assert-True -Condition $hk.Ok -Name 'Parses Ctrl+Alt+F10'
Assert-Equal 0x79 $hk.VirtualKey 'F10 virtual-key code'
Assert-Equal (0x0001 -bor 0x0002 -bor 0x4000) $hk.Modifiers 'Ctrl+Alt+F10 modifiers'

$hk = Test-Hotkey -Text 'Ctrl+Shift+A'
Assert-True -Condition $hk.Ok -Name 'Parses Ctrl+Shift+A'
Assert-Equal 0x41 $hk.VirtualKey 'A virtual-key code'

$hk = Test-Hotkey -Text 'Ctrl+Alt+PageDown'
Assert-True -Condition ($hk.Ok -and $hk.VirtualKey -eq 0x22) -Name 'Parses named key PageDown'
Assert-True -Condition (-not (Test-Hotkey -Text 'F10').Ok) -Name 'Requires a modifier'
Assert-True -Condition (-not (Test-Hotkey -Text 'Ctrl+Alt+Banana').Ok) -Name 'Rejects unknown key name'
Assert-True -Condition (-not (Test-Hotkey -Text 'Hyper+F10').Ok) -Name 'Rejects unknown modifier'

Write-Host ''
Write-Host "Passed: $script:Passed  Failed: $script:Failed"
if ($script:Failed -gt 0) { exit 1 }
exit 0
