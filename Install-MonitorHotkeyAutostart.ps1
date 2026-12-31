<#
.SYNOPSIS
Starts the monitor hotkey daemon automatically when the current user signs in.
.EXAMPLE
.\Install-MonitorHotkeyAutostart.ps1
.\Install-MonitorHotkeyAutostart.ps1 -Remove
#>
[CmdletBinding(SupportsShouldProcess = $true)]
param(
    [switch]$Remove
)

$ErrorActionPreference = 'Stop'
$launcher = Join-Path $PSScriptRoot 'Start-MonitorHotkey.vbs'
$startup = [Environment]::GetFolderPath('Startup')
$shortcutPath = Join-Path $startup 'Monitor Input Hotkeys.lnk'

if ($Remove) {
    if (Test-Path -LiteralPath $shortcutPath) {
        if ($PSCmdlet.ShouldProcess($shortcutPath, 'Remove autostart shortcut')) {
            Remove-Item -LiteralPath $shortcutPath -Force
            Write-Output "Removed autostart shortcut: $shortcutPath"
        }
    }
    else {
        Write-Output 'No monitor hotkey autostart shortcut is installed.'
    }
    exit 0
}

if (-not (Test-Path -LiteralPath $launcher -PathType Leaf)) {
    throw "Launcher not found: $launcher"
}

if ($PSCmdlet.ShouldProcess($shortcutPath, 'Create autostart shortcut')) {
    $shell = New-Object -ComObject WScript.Shell
    $shortcut = $shell.CreateShortcut($shortcutPath)
    $shortcut.TargetPath = Join-Path $env:WINDIR 'System32\wscript.exe'
    $shortcut.Arguments = '"' + $launcher + '"'
    $shortcut.WorkingDirectory = $PSScriptRoot
    $shortcut.Description = 'Start DDC/CI monitor input hotkeys at sign-in'
    $shortcut.WindowStyle = 7
    $shortcut.Save()
    Write-Output "Installed autostart shortcut: $shortcutPath"
    Write-Output 'It will start the hotkey daemon after the current user signs in. Run this script again without parameters to repair or update it.'
}
