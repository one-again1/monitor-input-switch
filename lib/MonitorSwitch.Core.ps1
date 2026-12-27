if (-not ('DdcSwitch.Ddc' -as [type])) {
    Add-Type -Path (Join-Path $PSScriptRoot 'DdcInterop.cs')
}

$script:DdcInputNames = @{}
$script:DdcInputNames[0x01] = 'Analog 1'
$script:DdcInputNames[0x02] = 'Analog 2'
$script:DdcInputNames[0x03] = 'DVI 1'
$script:DdcInputNames[0x04] = 'DVI 2'
$script:DdcInputNames[0x05] = 'Composite 1'
$script:DdcInputNames[0x06] = 'Composite 2'
$script:DdcInputNames[0x07] = 'S-Video 1'
$script:DdcInputNames[0x08] = 'S-Video 2'
$script:DdcInputNames[0x09] = 'Tuner 1'
$script:DdcInputNames[0x0A] = 'Tuner 2'
$script:DdcInputNames[0x0B] = 'Tuner 3'
$script:DdcInputNames[0x0C] = 'Component 1'
$script:DdcInputNames[0x0D] = 'Component 2'
$script:DdcInputNames[0x0E] = 'Component 3'
$script:DdcInputNames[0x0F] = 'DisplayPort 1'
$script:DdcInputNames[0x10] = 'DisplayPort 2'
$script:DdcInputNames[0x11] = 'HDMI 1'
$script:DdcInputNames[0x12] = 'HDMI 2'

function Format-DdcInput {
    param([Parameter(Mandatory = $true)][uint32]$Code)

    $key = [int]$Code
    if ($script:DdcInputNames.Contains($key)) {
        return ('{0} (0x{1:X2})' -f $script:DdcInputNames[$key], $Code)
    }
    return ('Vendor input (0x{0:X2})' -f $Code)
}

function ConvertTo-DdcInputCode {
    param([Parameter(Mandatory = $true)][AllowEmptyString()][object]$Value)

    if ($Value -is [byte] -or $Value -is [int16] -or $Value -is [uint16] -or
        $Value -is [int32] -or $Value -is [uint32] -or $Value -is [int64] -or $Value -is [uint64]) {
        $number = [int64]$Value
        if ($number -lt 0 -or $number -gt 255) {
            throw "Input code $number is outside the VCP byte range (0-255)."
        }
        return [uint32]$number
    }

    $text = ([string]$Value).Trim()
    if ($text -match '^0[xX]([0-9a-fA-F]{1,2})$') {
        return [Convert]::ToUInt32($Matches[1], 16)
    }
    if ($text -match '^[0-9]{1,3}$') {
        $number = [int]$text
        if ($number -lt 0 -or $number -gt 255) {
            throw "Input code $number is outside the VCP byte range (0-255)."
        }
        return [uint32]$number
    }

    $normalized = ($text -replace '[\s_\-]', '').ToLowerInvariant()
    $aliases = @{
        'analog1' = 0x01; 'analog2' = 0x02
        'dvi1' = 0x03; 'dvi2' = 0x04
        'composite1' = 0x05; 'composite2' = 0x06
        'svideo1' = 0x07; 'svideo2' = 0x08
        'tuner1' = 0x09; 'tuner2' = 0x0A; 'tuner3' = 0x0B
        'component1' = 0x0C; 'component2' = 0x0D; 'component3' = 0x0E
        'displayport1' = 0x0F; 'dp1' = 0x0F; 'dp' = 0x0F
        'displayport2' = 0x10; 'dp2' = 0x10
        'hdmi1' = 0x11; 'hdmi2' = 0x12
    }
    if ($aliases.ContainsKey($normalized)) {
        return [uint32]$aliases[$normalized]
    }

    throw "Unknown input '$Value'. Use a standard MCCS input name such as HDMI2 or DisplayPort1, or a raw code such as 0x12."
}

function Get-DdcVcpSection {
    param([AllowNull()][AllowEmptyString()][string]$Capabilities)

    if ([string]::IsNullOrEmpty($Capabilities)) { return $null }
    $index = $Capabilities.IndexOf('vcp(', [System.StringComparison]::OrdinalIgnoreCase)
    if ($index -lt 0) { return $null }

    $builder = New-Object System.Text.StringBuilder
    $depth = 1
    for ($i = $index + 4; $i -lt $Capabilities.Length; $i++) {
        $ch = $Capabilities[$i]
        if ($ch -eq '(') {
            $depth++
        }
        elseif ($ch -eq ')') {
            $depth--
            if ($depth -eq 0) { break }
        }
        [void]$builder.Append($ch)
    }
    if ($depth -ne 0) { return $null }
    return $builder.ToString()
}

function Get-DdcInputCapability {
    param([AllowNull()][AllowEmptyString()][string]$Capabilities)

    $vcp = Get-DdcVcpSection -Capabilities $Capabilities
    if ($null -eq $vcp) { return $null }

    $match = [regex]::Match($vcp, '(?i)(?:^|\s)(?:0x)?60\s*\(([^()]*)\)')
    if (-not $match.Success) { return $null }

    $values = New-Object 'System.Collections.Generic.HashSet[uint32]'
    foreach ($token in ($match.Groups[1].Value.Trim() -split '[\s,]+')) {
        if ($token -eq '') { continue }
        if ($token -match '^(?:0[xX])?([0-9a-fA-F]{1,2})$') {
            $number = [Convert]::ToUInt32($Matches[1], 16)
            [void]$values.Add($number)
        }
    }

    $sorted = @($values) | Sort-Object
    return [pscustomobject]@{
        Values = [uint32[]]@($sorted)
    }
}

function Resolve-DdcMonitorIndex {
    param(
        [Parameter(Mandatory = $true)][object]$Selector,
        [Parameter(Mandatory = $true)][object[]]$Monitors
    )

    $index = -1
    if ($Selector -is [byte] -or $Selector -is [int16] -or $Selector -is [uint16] -or
        $Selector -is [int32] -or $Selector -is [uint32] -or $Selector -is [int64] -or $Selector -is [uint64]) {
        $index = [int]$Selector
    }
    else {
        $text = ([string]$Selector).Trim()
        if ($text -match '^[0-9]+$') {
            $index = [int]$text
        }
        else {
            $needle = $text
            if (-not $needle.StartsWith('\\.\')) { $needle = '\\.\' + $needle }
            for ($i = 0; $i -lt $Monitors.Count; $i++) {
                if ([string]::Equals($Monitors[$i].DeviceName, $needle, [StringComparison]::OrdinalIgnoreCase)) {
                    return $i
                }
            }
            $available = @($Monitors | ForEach-Object { $_.DeviceName }) -join ', '
            throw "Monitor '$Selector' was not found. Use an index or one of: $available"
        }
    }

    if ($index -lt 0 -or $index -ge $Monitors.Count) {
        throw "Monitor index $index is out of range. Detected monitors: $($Monitors.Count)."
    }
    return $index
}

function Read-DdcHotkeyConfig {
    param(
        [Parameter(Mandatory = $true)][string]$Path,
        [Parameter(Mandatory = $true)][object[]]$Monitors
    )

    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) {
        throw "Config file not found: $Path. Copy config.example.json to config.json and edit it."
    }

    try {
        $document = Get-Content -LiteralPath $Path -Raw -Encoding UTF8 | ConvertFrom-Json
    }
    catch {
        throw "Could not parse JSON config '$Path': $($_.Exception.Message)"
    }
    if ($null -eq $document.hotkeys) { throw "Config '$Path' has no 'hotkeys' array." }

    $list = New-Object 'System.Collections.Generic.List[DdcSwitch.HotkeyBinding]'
    $seenKeys = @{}
    foreach ($item in @($document.hotkeys)) {
        if ([string]::IsNullOrWhiteSpace([string]$item.keys)) { throw 'Every hotkey entry needs a non-empty "keys" value.' }
        $keys = [string]$item.keys
        $keyId = $keys.ToUpperInvariant()
        if ($seenKeys.ContainsKey($keyId)) { throw "Hotkey '$keys' is configured more than once." }
        $seenKeys[$keyId] = $true

        $action = 'switch'
        if ($null -ne $item.action -and [string]$item.action -ne '') { $action = ([string]$item.action).ToLowerInvariant() }
        elseif ($null -ne $item.inputs) { $action = 'toggle' }
        if ($action -notin @('switch', 'toggle', 'quit')) {
            throw "Hotkey '$keys' has unsupported action '$action'. Use switch, toggle, or quit."
        }

        [uint32]$modifiers = 0
        [uint32]$virtualKey = 0
        [string]$parseError = $null
        if (-not [DdcSwitch.Hotkeys]::TryParse($keys, [ref]$modifiers, [ref]$virtualKey, [ref]$parseError)) {
            throw "Invalid hotkey '$keys': $parseError"
        }
        if ($action -eq 'quit') {
            if ($null -ne $item.monitor -or $null -ne $item.input -or $null -ne $item.inputs) {
                throw "Hotkey '$keys': quit entries must not set monitor/input(s)."
            }
        }
        elseif ($null -eq $item.monitor) {
            throw "Hotkey '$keys': action '$action' needs a monitor selector (index or device name)."
        }

        $monitorIndex = 0
        $values = @()
        if ($action -ne 'quit') {
            $monitorIndex = Resolve-DdcMonitorIndex -Selector $item.monitor -Monitors $Monitors
            if ($action -eq 'switch') {
                if ($null -eq $item.input) { throw "Hotkey '$keys': switch entries need an 'input' value." }
                $values = @(ConvertTo-DdcInputCode -Value $item.input)
            }
            else {
                if ($null -eq $item.inputs) { throw "Hotkey '$keys': toggle entries need an 'inputs' array with two entries." }
                $toggleValues = @($item.inputs)
                if ($toggleValues.Count -ne 2) { throw "Hotkey '$keys': toggle 'inputs' must contain exactly two entries." }
                $first = ConvertTo-DdcInputCode -Value $toggleValues[0]
                $second = ConvertTo-DdcInputCode -Value $toggleValues[1]
                if ($first -eq $second) { throw "Hotkey '$keys': the two toggle inputs must be different." }
                $values = @($first, $second)
            }

            $force = $false
            if ($null -ne $item.force) { $force = [bool]$item.force }
            $capabilities = [DdcSwitch.Ddc]::GetCapabilitiesString($monitorIndex)
            $capability = Get-DdcInputCapability -Capabilities $capabilities
            if ($null -eq $capability -or @($capability.Values).Count -eq 0) {
                Write-Warning "Hotkey '$keys': monitor $monitorIndex did not report a VCP 0x60 input list; values will be sent without validation."
            }
            else {
                foreach ($value in $values) {
                    if (@($capability.Values) -notcontains $value -and -not $force) {
                        $allowed = @($capability.Values | ForEach-Object { Format-DdcInput -Code $_ }) -join ', '
                        throw "Hotkey '$keys': monitor $monitorIndex does not list $(Format-DdcInput -Code $value). Reported inputs: $allowed. Set `"force`": true only if the monitor uses a non-standard list."
                    }
                }
            }
        }

        $binding = New-Object DdcSwitch.HotkeyBinding
        $binding.Keys = $keys
        $binding.Action = $action
        $binding.Monitor = $monitorIndex
        $binding.Inputs = [uint32[]]$values
        if ($null -ne $item.description -and [string]$item.description -ne '') { $binding.Description = [string]$item.description }
        else { $binding.Description = $keys }
        $binding.Modifiers = $modifiers
        $binding.VirtualKey = $virtualKey
        $list.Add($binding)
    }
    return $list.ToArray()
}
